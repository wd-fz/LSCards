import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { randomBytes, createHash } from 'node:crypto';
import { once } from 'node:events';
import { Miniflare, convertV4MiniflareOptions } from 'miniflare';

const mf = new Miniflare(
  convertV4MiniflareOptions({
    unsafeInspectDurableObjects: true,
    name: 'test',
    modules: true,
    scriptPath: '.wrangler/compiled/index.js',
    compatibilityDate: '2026-01-15',
    durableObjects: { ROOMS: { className: 'GameRoom', useSQLite: true } },
    host: '127.0.0.1',
    port: 0,
  }),
);
let base;
before(async () => {
  base = (await mf.ready).origin;
});
after(() => mf.dispose());
const key = () => randomBytes(32).toString('hex');
const code = () =>
  Array.from(randomBytes(10), (b) => '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'[b % 32]).join('');
const nameOf = (value) => createHash('sha256').update(value).digest('hex');
const path = (name) => '/v1/rooms/' + nameOf(name);
const content = { protocol: 2, rulesRevision: 5, rulesHash: key(), cosmeticHash: key() };
const deck = { name: '联机测试', faction: 'harbor', cards: Array(39).fill('foot') };
const session = (name, op, secret = key()) => ({
  t: 'open',
  v: 1,
  op,
  code: name,
  key: secret,
  ...content,
});

async function connect(t, login) {
  const ws = new WebSocket(base.replace('http:', 'ws:') + path(login.code));
  const inbox = [];
  let poll;
  ws.addEventListener('message', ({ data }) => {
    inbox.push(data === 'pong' ? { t: data } : JSON.parse(data));
    poll?.();
  });
  await once(ws, 'open');
  t.after(() => ws.close());
  const send = (msg) => ws.send(typeof msg === 'string' ? msg : JSON.stringify(msg));
  function read(type, predicate = () => true) {
    return new Promise((resolve, reject) => {
      const timeout = setTimeout(() => {
        reject(
          new Error(
            'Expected ' + type + ' received ' + inbox.map((m) => m.t + (m.code ?? '')).join(','),
          ),
        );
      }, 3500);
      poll = () => {
        const i = inbox.findIndex((m) => m.t === type && predicate(m));
        if (i < 0) return;
        clearTimeout(timeout);
        poll = undefined;
        resolve(inbox.splice(i, 1)[0]);
      };
      poll();
    });
  }
  send(login);
  return { ws, send, read, login };
}

async function start(t) {
  const name = code();
  const a = await connect(t, session(name, 'create'));
  assert.equal((await a.read('welcome')).seat, 'a');
  const b = await connect(t, { ...session(name, 'join'), cosmeticHash: key() });
  assert.equal((await b.read('welcome')).seat, 'b');
  assert.equal((await b.read('lobby')).different, true);
  const pair = { a, b };
  b.send({ t: 'start', round: 0 });
  assert.equal((await b.read('error')).code, 'host');
  a.send({ t: 'start', round: 0 });
  assert.equal((await a.read('error')).code, 'ready');
  for (const peer of [a, b]) peer.send({ t: 'ready', round: 0, deck });
  await a.read('lobby', (m) => m.ready.a && m.ready.b);
  a.send({ t: 'start', round: 0 });
  const frame = await a.read('sync');
  assert.deepEqual(frame, await b.read('sync'));
  assert.equal(frame.head, null);
  assert.equal(frame.setup.mode, 'online');
  const first = frame.setup.first;
  const next = first === 'a' ? 'b' : 'a';
  const matchId = key().slice(0, 24);
  const position = { hash: key(), active: first, winner: null };
  const hello = (p, pos = position, sequence = 0) => ({
    t: 'hello',
    round: 1,
    sequence,
    active: pos.active,
    winner: pos.winner,
    hello: { ...content, matchId, cosmeticHash: p.login.cosmeticHash, stateHash: pos.hash },
  });
  for (const p of [a, b]) p.send(hello(p));
  for (const p of [a, b]) assert.equal((await p.read('live')).head.hash, position.hash);
  const envelope = {
    protocol: 2,
    sequence: 1,
    matchId,
    playerId: first,
    beforeHash: position.hash,
    action: { type: 'mulligan', indices: [] },
  };
  const after = { hash: key(), active: next, winner: null };
  const msg = { t: 'offer', round: 1, envelope, after };
  return { name, actor: pair[first], peer: pair[next], msg, hello, first, next };
}

test('health and upgrade guard', async () => {
  const res = await fetch(base + '/health');
  assert.deepEqual(await res.json(), {
    service: 'LSCards',
    wire: 1,
    protocol: 2,
    rulesRevision: 5,
  });
  assert.equal((await fetch(base + path(code()))).status, 426);
  assert.equal((await fetch(base + path(code()) + '?key=x')).status, 404);
  const blocked = await mf.dispatchFetch('https://lscards-api.wd-fz.org' + path(code()), {
    headers: { Upgrade: 'websocket', Origin: 'https://unexpected.example' },
  });
  assert.equal(blocked.status, 403);
});
test('invitation, version, pack, identity, rate and frame bounds', async (t) => {
  const name = code();
  const error = async (login, reason) => {
    const p = await connect(t, login);
    const m = await p.read('error');
    assert.equal(m.code, reason);
    assert.ok(m.fatal);
  };
  await error(session(name, 'join'), 'missing');
  const a = await connect(t, session(name, 'create'));
  await a.read('welcome');
  await error({ ...session(name, 'join'), v: 0 }, 'protocol');
  await error({ ...session(name, 'join'), protocol: 9 }, 'protocol');
  await error({ ...session(name, 'join'), rulesRevision: 4 }, 'rules');
  await error({ ...session(name, 'join'), rulesHash: key() }, 'pack');
  await error(session(name, 'resume'), 'auth');
  const b = await connect(t, session(name, 'join'));
  await b.read('welcome');
  await error(session(name, 'join'), 'full');
  const copy = await connect(t, { ...a.login, op: 'resume' });
  assert.equal((await copy.read('welcome')).seat, 'a');
  assert.equal((await a.read('error')).code, 'replaced');
  b.send('a'.repeat(8193));
  assert.equal((await b.read('error')).code, 'size');
  for (let i = 0; i < 48; i++) copy.send({ t: 'ready', deck: null, round: 0 });
  assert.equal((await copy.read('error', (m) => m.fatal)).code, 'rate');
});

test('a sleeping room cannot mix rule revisions with the same mod hash', async (t) => {
  const { name, actor, msg } = await start(t);
  const options = { name: nameOf(name) };
  const sql = await mf.unsafeGetDurableObjectStorage('test', 'GameRoom', options);
  await sql.exec("UPDATE lobby SET body=json_remove(body, '$.rulesRevision')");
  await mf.unsafeEvictDurableObject('test', 'GameRoom', { ...options, webSockets: 'hibernate' });
  actor.send(msg);
  const error = await actor.read('error');
  assert.equal(error.code, 'rules');
  assert.ok(error.fatal);
  assert.deepEqual(await sql.exec('SELECT seq FROM moves'), []);
});

test('commit once across hibernation, rejoin, then concede and rematch', async (t) => {
  const { actor, peer, msg, name, hello, next, first } = await start(t);
  const options = { name: nameOf(name) };
  const sql = await mf.unsafeGetDurableObjectStorage('test', 'GameRoom', options);
  const lobby = await sql.exec('SELECT body FROM lobby');
  assert.equal(lobby.length, 1);
  for (const p of [actor, peer]) assert.ok(!lobby[0].body.includes(p.login.key));
  assert.ok(!lobby[0].body.includes(name));
  const rows = () => sql.exec('SELECT seq FROM moves ORDER BY seq');
  actor.send(msg);
  const proposal = await peer.read('offer');
  assert.deepEqual(await rows(), []);
  await mf.unsafeEvictDurableObject('test', 'GameRoom', { ...options, webSockets: 'hibernate' });
  actor.send('ping');
  await actor.read('pong');
  const ack = { t: 'ack', round: 1, id: proposal.id, after: msg.after };
  peer.send(ack);
  assert.deepEqual((await actor.read('commit')).envelope, msg.envelope);
  assert.deepEqual((await peer.read('commit')).after, msg.after);
  actor.send(msg);
  assert.equal((await actor.read('error')).code, 'duplicate');
  peer.send(ack);
  assert.equal((await peer.read('error')).code, 'stale');
  assert.deepEqual(await rows(), [{ seq: 1 }]);
  await mf.unsafeEvictDurableObject('test', 'GameRoom', { ...options, webSockets: 'hibernate' });
  actor.ws.close();
  await peer.read('pause', (m) => m.connected.length === 1);
  const a = await connect(t, { ...actor.login, op: 'resume' });
  const recovered = await a.read('sync');
  assert.deepEqual(recovered.actions, [msg.envelope]);
  assert.equal(recovered.head.hash, msg.after.hash);
  a.send(hello(a, msg.after, 1));
  await peer.read('live');
  await a.read('live');
  const final = { hash: key(), winner: next, active: next };
  a.send({
    ...msg,
    envelope: {
      ...msg.envelope,
      sequence: 2,
      beforeHash: msg.after.hash,
      action: { type: 'resign' },
    },
    after: final,
  });
  const resign = await peer.read('offer');
  peer.send({ ...ack, id: resign.id, after: final });
  await peer.read('commit');
  await a.read('commit');
  assert.deepEqual(await rows(), [{ seq: 1 }, { seq: 2 }]);
  a.send({ t: 'again', round: 1, yes: true, deck: { ...deck, cards: [] } });
  assert.equal((await a.read('error')).code, 'deck');
  const changed = { ...deck, faction: 'alps', name: '换防' };
  a.send({ t: 'again', round: 1, yes: true, deck: changed });
  const vote = await peer.read('votes');
  assert.deepEqual(vote.votes, [first]);
  assert.equal(vote.next.ready[first], changed.faction);
  assert.equal(vote.next.deck, null);
  assert.deepEqual((await a.read('votes')).next.deck, changed);
  a.send({ t: 'again', round: 1, yes: true, deck });
  await mf.unsafeEvictDurableObject('test', 'GameRoom', { ...options, webSockets: 'hibernate' });
  peer.send({ t: 'again', round: 1, yes: true });
  const rematch = await a.read('sync');
  assert.equal(rematch.setup.first, next);
  assert.deepEqual(rematch.setup[first], changed);
  assert.deepEqual(rematch.setup[next], deck);
  assert.deepEqual(rematch.votes, []);
  assert.equal(rematch.next.deck, null);
  assert.equal(rematch.round, 2);
  assert.deepEqual(await rows(), []);
});

test('wrong sender, wrong hashes and rejected proposals never advance the head', async (t) => {
  const { actor, peer, msg, next } = await start(t);
  const reject = async (change, code) => {
    actor.send({ ...msg, envelope: { ...msg.envelope, ...change } });
    assert.equal((await actor.read('error')).code, code);
  };
  await reject({ playerId: next }, 'actor');
  await reject({ matchId: 'x' }, 'match');
  await reject({ sequence: 3 }, 'sequence');
  await reject({ beforeHash: key() }, 'hash');
  await reject({ action: { type: 'debug' } }, 'illegal');
  await reject({ action: { type: 'disarm', index: 0 } }, 'illegal');
  for (const option of [null, '', {}, 2, 'x'.repeat(128), 'not a card']) {
    await reject({ action: { type: 'play', index: 0, option } }, 'invalid');
  }
  await reject({ action: { type: 'play', index: 1, option: 'armor', handTarget: 2 } }, 'invalid');
  for (const handTarget of [-1, 1, 1.5, 9, '2']) {
    await reject({ action: { type: 'play', index: 1, handTarget } }, 'invalid');
  }
  peer.send({ ...msg, envelope: { ...msg.envelope, playerId: next } });
  assert.equal((await peer.read('error')).code, 'actor');
  for (const kind of ['reject', 'ack']) {
    actor.send(msg);
    const prop = await peer.read('offer');
    peer.send({ t: kind, round: 1, id: prop.id, after: { ...msg.after, hash: key() } });
    assert.equal((await peer.read('error')).code, 'desync');
    assert.equal((await actor.read('error')).code, 'desync');
  }
  actor.send({ t: 'sync' });
  const fresh = await actor.read('sync');
  assert.equal(fresh.head.sequence, 0);
  assert.deepEqual(fresh.actions, []);
});

test('idle alarm deletes room storage and frees both seats', { timeout: 25000 }, async (t) => {
  const name = code();
  const c = await connect(t, session(name, 'create'));
  await c.read('welcome');
  const opts = { name: nameOf(name) };
  const sql = await mf.unsafeGetDurableObjectStorage('test', 'GameRoom', opts);
  // Age a disposable fixture and hibernate. The real alarm scheduled at the
  // upgrade should clear it, without changing the production idle interval.
  await sql.exec('UPDATE lobby SET at=0');
  await mf.unsafeEvictDurableObject('test', 'GameRoom', { ...opts, webSockets: 'hibernate' });
  const [event] = await once(c.ws, 'close', { signal: AbortSignal.timeout(20000) });
  assert.equal(event.reason, 'expired');
  const reconnect = await connect(t, { ...c.login, op: 'resume' });
  assert.equal((await reconnect.read('error')).code, 'missing');
  const created = await connect(t, session(name, 'create'));
  assert.equal((await created.read('welcome')).seat, 'a');
  created.send({ t: 'leave', round: 0 });
  assert.equal((await created.read('error')).code, 'closed');
});
