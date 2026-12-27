import { DurableObject } from 'cloudflare:workers';
import {
  Bucket,
  check,
  compatible,
  Deck,
  deck,
  digest,
  Fault,
  Head,
  hello,
  invitation,
  Json,
  maxFrame,
  Move,
  obj,
  offer,
  other,
  protocol,
  rulesRevision,
  result,
  same,
  Seat,
  sha256,
  str,
  take,
  wire,
} from './protocol';

interface Env {
  ROOMS: DurableObjectNamespace<GameRoom>;
}
const path = /^\/v1\/rooms\/([0-9a-f]{64})$/;
const clients = new Set(['https://cards.wd-fz.org', 'https://wd-fz.github.io']);
const upgrades = new Map<string, Bucket>();
const localHost = (name: string) => ['localhost', '127.0.0.1', '[::1]'].includes(name);

export default {
  async fetch(request: Request, env: Env) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/health') {
      return Response.json(
        { service: 'LSCards', wire, protocol, rulesRevision },
        { headers: { 'Cache-Control': 'no-store' } },
      );
    }
    const address = path.exec(url.pathname)?.[1];
    if (!address || url.search) return new Response(null, { status: 404 });
    if (request.method !== 'GET' || request.headers.get('Upgrade')?.toLowerCase() !== 'websocket') {
      return new Response(null, { status: 426 });
    }
    const origin = request.headers.get('Origin');
    const local = localHost(url.hostname);
    if (
      (!local && url.protocol !== 'https:') ||
      (origin !== null &&
        !clients.has(origin) &&
        !(local && /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin)))
    ) {
      return new Response(null, { status: 403 });
    }
    // Best-effort edge burst control. No persistent visitor IDs or IP logs.
    const ip = request.headers.get('CF-Connecting-IP');
    if (ip) {
      const b = upgrades.get(ip) ?? { at: Date.now(), credit: 40 };
      if (upgrades.size >= 1024) upgrades.delete(upgrades.keys().next().value!);
      upgrades.set(ip, b);
      if (!take(b, 40, 2)) return new Response(null, { status: 429 });
    }
    return env.ROOMS.get(env.ROOMS.idFromName(address)).fetch(request);
  },
} satisfies ExportedHandler<Env>;

interface Player {
  key: string;
  art: string;
  deck: Deck | null;
  // Staged for the next round only. Never alter a committed lineup on sync.
  nextDeck?: Deck;
}
interface Room {
  rulesRevision: number;
  rules: string;
  a: Player;
  b: Player | null;
  round: number;
  seed: number | null;
  first: Seat;
  initial: Head | null;
  votes: Seat[];
}
interface Link extends Bucket {
  address?: string;
  deadline?: number;
  seat?: Seat;
  verified?: Head;
  pending?: { id: string; move: Move };
}
interface Client {
  ws: WebSocket;
  link: Link;
}

const loginLimit = 12_000;
const idleLimit = 2 * 60 * 60 * 1000;
function send(ws: WebSocket, data: Json) {
  if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(data));
}
function bind(c: Client) {
  c.ws.serializeAttachment(c.link);
}
function discard(ws: WebSocket, code: number, reason: string) {
  ws.serializeAttachment(null);
  if (ws.readyState === WebSocket.OPEN) ws.close(code, reason);
}

// One object per invitation. Game state lives in a small lobby row and an
// append-only commit log. No per-event timers or continuously running server.
export class GameRoom extends DurableObject<Env> {
  private sql: SqlStorage;
  private room: Room | null = null;
  private head: Head | null = null;
  private activity = 0;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'));
    // Reading sqlite_schema avoids creating tables on unknown invitations.
    if (!this.sql.exec("SELECT 1 FROM sqlite_schema WHERE name='lobby'").toArray().length) return;
    const data = this.sql
      .exec<{ body: string; at: number }>('SELECT body, at FROM lobby WHERE id=1')
      .toArray()[0];
    if (!data) return;
    this.room = JSON.parse(data.body);
    this.activity = data.at;
    this.head = this.room!.initial;
    const last = this.sql
      .exec<{ body: string; at: number }>('SELECT body, at FROM moves ORDER BY seq DESC LIMIT 1')
      .toArray()[0];
    if (last) {
      this.advance(JSON.parse(last.body));
      this.activity = Math.max(this.activity, last.at);
    }
  }

  private init() {
    this.sql.exec(
      'CREATE TABLE IF NOT EXISTS lobby (id INTEGER PRIMARY KEY, body TEXT NOT NULL, at INTEGER NOT NULL)',
    );
    this.sql.exec(
      'CREATE TABLE IF NOT EXISTS moves (seq INTEGER PRIMARY KEY, body TEXT NOT NULL, at INTEGER NOT NULL)',
    );
  }
  private save() {
    this.activity = Date.now();
    this.sql.exec(
      'INSERT INTO lobby VALUES (1, ?, ?) ON CONFLICT(id) DO UPDATE SET body=excluded.body, at=excluded.at',
      JSON.stringify(this.room),
      this.activity,
    );
  }
  private advance(move: Move) {
    this.head = { matchId: move.envelope.matchId, sequence: move.envelope.sequence, ...move.after };
  }
  private peers(): Client[] {
    const peers: Client[] = [];
    for (const ws of this.ctx.getWebSockets()) {
      const link: Link | null = ws.deserializeAttachment();
      if (link?.seat && ws.readyState === WebSocket.OPEN) peers.push({ ws, link });
    }
    return peers;
  }
  private broadcast(data: Json) {
    for (const { ws } of this.peers()) send(ws, data);
  }
  private clearOffers() {
    for (const peer of this.peers()) {
      if (!peer.link.pending) continue;
      delete peer.link.pending;
      bind(peer);
    }
  }
  private lobby() {
    const r = this.room!;
    const peers = this.peers();
    for (const p of peers) {
      send(p.ws, {
        t: 'lobby',
        round: r.round,
        connected: peers.map((p) => p.link.seat),
        different: !!r.b && r.a.art !== r.b.art,
        ready: { a: r.a.deck?.faction ?? null, b: r.b?.deck?.faction ?? null },
        deck: r[p.link.seat!]!.deck,
      });
    }
  }
  private pause() {
    this.clearOffers();
    this.broadcast({ t: 'pause', connected: this.peers().map((p) => p.link.seat) });
  }
  private choices(seat: Seat) {
    const r = this.room!;
    const picked = (s: Seat) => r.votes.includes(s) ? r[s]?.nextDeck ?? r[s]?.deck : null;
    return {
      votes: r.votes,
      next: {
        ready: { a: picked('a')?.faction ?? null, b: picked('b')?.faction ?? null },
        deck: picked(seat) ?? null,
      },
    };
  }
  private sync(c: Client) {
    const r = this.room!;
    delete c.link.verified;
    delete c.link.pending;
    bind(c);
    const actions = this.sql
      .exec<{ body: string }>('SELECT body FROM moves ORDER BY seq')
      .toArray()
      .map((row) => (JSON.parse(row.body) as Move).envelope);
    send(c.ws, {
      t: 'sync',
      round: r.round,
      setup: {
        a: r.a.deck,
        b: r.b!.deck,
        seed: r.seed,
        first: r.first,
        mode: 'online',
        difficulty: 'officer',
      },
      different: r.a.art !== r.b!.art,
      actions,
      head: this.head,
      ...this.choices(c.link.seat!),
    });
  }
  private reset() {
    const r = this.room!;
    r.seed = null;
    r.votes = [];
    r.initial = this.head = null;
    r.a.deck = null;
    delete r.a.nextDeck;
    if (r.b) {
      r.b.deck = null;
      delete r.b.nextDeck;
    }
    this.sql.exec('DELETE FROM moves');
    this.save();
    this.lobby();
  }
  private start() {
    const r = this.room!;
    check(this.peers().length === 2 && r.a.deck && r.b?.deck, 'ready');
    for (const player of [r.a, r.b]) {
      if (player.nextDeck) player.deck = player.nextDeck;
      delete player.nextDeck;
    }
    r.round++;
    const random = crypto.getRandomValues(new Uint32Array(2));
    r.first = r.round === 1 ? (random[1]! % 2 ? 'a' : 'b') : other(r.first);
    r.seed = random[0]! || 1;
    r.initial = this.head = null;
    r.votes = [];
    this.sql.exec('DELETE FROM moves');
    this.save();
    for (const c of this.peers()) this.sync(c);
  }
  private confirm(c: Client, data: Json) {
    const r = this.room!;
    const value = hello(data, r.rules, r[c.link.seat!]!.art);
    if (this.head) {
      check(
        value.matchId === this.head.matchId &&
          same(value, this.head) &&
          value.sequence === this.head.sequence,
        'desync',
        true,
      );
    } else {
      check(value.active === r.first && value.sequence === 0 && !value.winner, 'desync', true);
    }
    c.link.verified = value;
    bind(c);
    const peers = this.peers();
    if (peers.length !== 2 || !peers.every((p) => p.link.verified)) {
      send(c.ws, { t: 'pause', connected: peers.map((p) => p.link.seat) });
      return;
    }
    if (!this.head) {
      if (
        peers.some((p) => {
          const h = p.link.verified!;
          return h.matchId !== value.matchId || !same(value, h);
        })
      ) {
        this.broadcast({ t: 'error', code: 'desync' });
        this.reset();
        return;
      }
      this.head = r.initial = value;
      this.save();
    }
    for (const peer of peers) {
      send(peer.ws, {
        t: 'live',
        round: r.round,
        head: this.head,
        ...this.choices(peer.link.seat!),
        peer: {
          protocol,
          rulesRevision,
          matchId: this.head.matchId,
          stateHash: this.head.hash,
          rulesHash: r.rules,
          cosmeticHash: r[other(peer.link.seat!)]!.art,
        },
      });
    }
  }

  private async open(c: Client, data: Json) {
    check(data.t === 'open' && data.v === wire, 'protocol', true);
    check(
      str(data.code, invitation) &&
        str(data.key, digest) &&
        ['create', 'join', 'resume'].some((op) => data.op === op),
      'auth',
      true,
    );
    const [address, key] = await Promise.all([sha256(data.code), sha256(data.key)]);
    check(address === c.link.address && c.link.deadline! >= Date.now(), 'auth', true);
    check(c.ws.readyState === WebSocket.OPEN && !c.ws.deserializeAttachment()?.seat, 'auth', true);
    compatible(data, this.room?.rules);
    const player: Player = { key, art: data.cosmeticHash as string, deck: null };
    let seat: Seat;
    let changed = false;
    if (!this.room) {
      check(data.op === 'create', 'missing', true);
      this.init();
      this.room = {
        rulesRevision,
        rules: data.rulesHash as string,
        a: player,
        b: null,
        round: 0,
        seed: null,
        first: 'a',
        initial: null,
        votes: [],
      };
      seat = 'a';
      changed = true;
    } else if (this.room.a.key === key || this.room.b?.key === key) {
      seat = this.room.a.key === key ? 'a' : 'b';
      const bound = this.room[seat]!;
      if (bound.art !== player.art) {
        bound.art = player.art;
        changed = true;
      }
      for (const p of this.peers()) {
        if (p.link.seat !== seat) continue;
        send(p.ws, { t: 'error', code: 'replaced', fatal: true });
        discard(p.ws, 4001, 'replaced');
      }
    } else {
      check(data.op !== 'resume', 'auth', true);
      check(data.op === 'join' && !this.room.b, 'full', true);
      this.room.b = player;
      seat = 'b';
      changed = true;
    }
    if (changed) this.save();
    c.link = { seat, at: Date.now(), credit: 32 };
    bind(c);
    send(c.ws, { t: 'welcome', seat, v: wire });
    if (this.room.seed === null) this.lobby();
    else {
      this.pause();
      this.sync(c);
    }
  }

  private receive(c: Client, data: Json) {
    const r = this.room!;
    const seat = c.link.seat!;
    if (data.t === 'sync') {
      if (r.seed === null) this.lobby();
      else {
        this.pause();
        this.sync(c);
      }
      return;
    }
    check(data.round === r.round, 'round');
    if (data.t === 'leave') {
      check(r.seed === null || this.head?.winner, 'playing');
      if (seat === 'a' || this.head?.winner) return this.expire('closed');
      discard(c.ws, 1000, 'left');
      r.b = null;
      this.reset();
      return;
    }
    if (r.seed === null) {
      if (data.t === 'ready') {
        const next = data.deck === null ? null : deck(data.deck);
        if (JSON.stringify(r[seat]!.deck) !== JSON.stringify(next)) {
          r[seat]!.deck = next;
          this.save();
        }
        this.lobby();
      } else {
        check(data.t === 'start' && seat === 'a', 'host');
        this.start();
      }
      return;
    }
    if (data.t === 'refuse' && !this.head) {
      this.broadcast({ t: 'error', code: 'deck' });
      this.reset();
      return;
    }
    if (data.t === 'hello') {
      check(!c.link.verified, 'duplicate');
      this.confirm(c, data);
      return;
    }
    const peer = this.peers().find((p) => p.link.seat !== seat);
    check(this.head && c.link.verified && peer?.link.verified, 'paused');
    if (data.t === 'again') {
      check(this.head.winner && typeof data.yes === 'boolean', 'playing');
      if (data.yes === r.votes.includes(seat)) return;
      const player = r[seat]!;
      if (data.yes && data.deck !== undefined) player.nextDeck = deck(data.deck);
      else delete player.nextDeck;
      r.votes = data.yes ? [...r.votes, seat] : r.votes.filter((s) => s !== seat);
      if (r.votes.length === 2) this.start();
      else {
        this.save();
        for (const p of this.peers()) {
          send(p.ws, { t: 'votes', round: r.round, ...this.choices(p.link.seat!) });
        }
      }
      return;
    }
    if (data.t === 'offer') {
      const move = offer(data, this.head, seat);
      check(!peer.link.pending && !c.link.pending, 'busy');
      const id = crypto.randomUUID();
      c.link.pending = { id, move };
      bind(c);
      send(peer.ws, { t: 'offer', id, round: r.round, ...move });
      return;
    }
    check(data.t === 'ack' || data.t === 'reject');
    const pending = peer.link.pending;
    check(pending && pending.id === data.id, 'stale');
    const move = pending.move;
    const matched = data.t !== 'reject' && same(move.after, result(data.after));
    delete peer.link.pending;
    bind(peer);
    if (!matched) {
      this.broadcast({ t: 'error', code: 'desync' });
      return;
    }
    check(
      move.envelope.sequence === this.head.sequence + 1 &&
        move.envelope.beforeHash === this.head.hash,
      'stale',
    );
    this.activity = Date.now();
    this.sql.exec(
      'INSERT INTO moves VALUES (?, ?, ?)',
      move.envelope.sequence,
      JSON.stringify(move),
      this.activity,
    );
    this.advance(move);
    this.broadcast({ t: 'commit', round: r.round, ...move });
  }

  private depart(ws: WebSocket) {
    const link: Link | null = ws.deserializeAttachment();
    ws.serializeAttachment(null);
    if (!link?.seat || !this.room) return;
    if (this.room.seed === null) this.lobby();
    else this.pause();
  }
  private expire(reason: string) {
    for (const ws of this.ctx.getWebSockets()) {
      send(ws, { t: 'error', code: reason, fatal: true });
      discard(ws, 4000, reason);
    }
    this.room = null;
    this.head = null;
    this.activity = 0;
    this.ctx.waitUntil(this.ctx.storage.deleteAll());
  }
  async fetch(request: Request) {
    const address = path.exec(new URL(request.url).pathname)?.[1];
    if (!address) return new Response(null, { status: 404 });
    if (this.ctx.getWebSockets().length >= 8) return new Response(null, { status: 429 });
    const { 0: client, 1: server } = new WebSocketPair();
    const at = Date.now();
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({
      address,
      at,
      credit: 32,
      deadline: at + loginLimit,
    } satisfies Link);
    const alarm = await this.ctx.storage.getAlarm();
    if (!alarm || alarm > at + loginLimit) await this.ctx.storage.setAlarm(at + loginLimit);
    return new Response(null, { status: 101, webSocket: client });
  }
  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer) {
    const link: Link | null = ws.deserializeAttachment();
    if (!link) return;
    const c = { ws, link };
    try {
      check(take(link), 'rate', true);
      // Do not resume a pre-upgrade room, even for an unchanged custom mod.
      check(!this.room || this.room.rulesRevision === rulesRevision, 'rules', true);
      bind(c);
      check(
        typeof message === 'string' &&
          message.length <= maxFrame &&
          new TextEncoder().encode(message).length <= maxFrame,
        'size',
        true,
      );
      const data = obj(JSON.parse(message));
      if (!link.seat) await this.open(c, data);
      else this.receive(c, data);
    } catch (e) {
      const code = e instanceof Fault ? e.code : 'invalid';
      const fatal = !link.seat || (e instanceof Fault && e.fatal);
      send(ws, { t: 'error', code, fatal });
      if (fatal) {
        this.depart(ws);
        discard(ws, 4002, code);
      }
    }
  }
  webSocketClose(ws: WebSocket, code: number) {
    this.depart(ws);
    if (ws.readyState === WebSocket.CLOSING) ws.close(code === 1000 ? 1000 : 1001, 'closed');
  }
  webSocketError(ws: WebSocket) {
    this.depart(ws);
  }
  async alarm() {
    const now = Date.now();
    let next = this.room ? this.activity + idleLimit : Infinity;
    if (next <= now) {
      this.expire('expired');
      return;
    }
    for (const ws of this.ctx.getWebSockets()) {
      const link: Link | null = ws.deserializeAttachment();
      if (!link?.deadline) continue;
      if (link.deadline <= now) discard(ws, 4003, 'timeout');
      else next = Math.min(next, link.deadline);
    }
    if (Number.isFinite(next)) await this.ctx.storage.setAlarm(next);
  }
}
