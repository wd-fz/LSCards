// The relay checks protocol shape and sequencing. Only the two Dart engines
// know whether a deck or a play is legal under the selected content pack.
export const wire = 1;
export const protocol = 2;
export const rulesRevision = 5;
export const maxMoves = 4096;
export const maxFrame = 8192;
export const digest = /^[a-f0-9]{64}$/;
export const invitation = /^[23456789A-HJ-NP-Z]{10}$/;
const identifier = /^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$/;
export type Seat = 'a' | 'b';
export const other = (seat: Seat): Seat => (seat === 'a' ? 'b' : 'a');
export type Json = Record<string, unknown>;
export interface Deck {
  name: string;
  faction: string;
  ally?: string;
  cards: string[];
}
export interface Result {
  hash: string;
  active: Seat;
  winner: Seat | null;
}
export interface Head extends Result {
  matchId: string;
  sequence: number;
}
export interface Envelope {
  protocol: number;
  matchId: string;
  sequence: number;
  playerId: Seat;
  beforeHash: string;
  action: Json;
}
export interface Move {
  envelope: Envelope;
  after: Result;
}
export class Fault extends Error {
  constructor(
    readonly code: string,
    readonly fatal = false,
  ) {
    super(code);
  }
}
export function check(ok: unknown, code = 'invalid', fatal = false): asserts ok {
  if (!ok) throw new Fault(code, fatal);
}
export const isSeat = (v: unknown): v is Seat => v === 'a' || v === 'b';
export function str(v: unknown, re: RegExp): v is string {
  return typeof v === 'string' && re.test(v);
}
function integer(v: unknown): v is number {
  return typeof v === 'number' && Number.isSafeInteger(v) && v >= 0 && v <= 0x7fffffff;
}
export function obj(v: unknown): Json {
  check(v && typeof v === 'object' && !Array.isArray(v));
  return v as Json;
}
function keys(v: Json, allowed: string[]) {
  check(Object.keys(v).every((k) => allowed.includes(k)));
}
export function deck(value: unknown): Deck {
  const v = obj(value);
  keys(v, ['name', 'faction', 'ally', 'cards']);
  check(
    typeof v.name === 'string' &&
      v.name.trim() &&
      v.name.length <= 36 &&
      str(v.faction, identifier) &&
      (v.ally === undefined || str(v.ally, identifier)) &&
      Array.isArray(v.cards) &&
      v.cards.length === 39 &&
      v.cards.every((id) => str(id, identifier)),
    'deck',
  );
  return { name: v.name, faction: v.faction, ally: v.ally, cards: v.cards };
}
function action(value: unknown): Json {
  const v = obj(value);
  switch (v.type) {
    case 'mulligan':
      keys(v, ['type', 'indices']);
      check(
        Array.isArray(v.indices) &&
          v.indices.length <= 5 &&
          v.indices.every(integer) &&
          new Set(v.indices).size === v.indices.length,
      );
      break;
    case 'play':
      keys(v, ['type', 'index', 'slot', 'target', 'handTarget', 'option']);
      check(
        integer(v.index) &&
          (v.slot === undefined || integer(v.slot)) &&
          (v.target === undefined || integer(v.target)) &&
          (v.option === undefined || (v.handTarget === undefined && str(v.option, identifier))) &&
          (v.handTarget === undefined ||
            (integer(v.handTarget) && v.handTarget < 9 && v.handTarget !== v.index)),
      );
      break;
    case 'advance':
      keys(v, ['type', 'unit', 'slot']);
      check(integer(v.unit) && integer(v.slot));
      break;
    case 'attack':
      keys(v, ['type', 'unit', 'target']);
      check(integer(v.unit) && integer(v.target));
      break;
    case 'end':
    case 'reserve':
    case 'resign':
      keys(v, ['type']);
      break;
    default:
      throw new Fault('illegal');
  }
  return v;
}
export function result(value: unknown): Result {
  const v = obj(value);
  check(str(v.hash, digest) && isSeat(v.active) && (v.winner === null || isSeat(v.winner)));
  return { hash: v.hash, active: v.active, winner: v.winner };
}
export function same(a: Result, b: Result) {
  return a.hash === b.hash && a.active === b.active && a.winner === b.winner;
}
export function offer(value: Json, head: Head, seat: Seat): Move {
  const v = obj(value.envelope);
  keys(v, ['protocol', 'matchId', 'playerId', 'beforeHash', 'sequence', 'action']);
  check(v.protocol === protocol, 'protocol');
  check(v.playerId === seat, 'actor');
  check(v.matchId === head.matchId, 'match');
  check(integer(v.sequence), 'sequence');
  check(v.sequence > head.sequence, 'duplicate');
  check(v.sequence === head.sequence + 1, 'sequence');
  check(v.beforeHash === head.hash, 'hash');
  const move = action(v.action);
  const concede = move.type === 'resign';
  check(!head.winner, 'finished');
  check(head.active === seat || concede, 'actor');
  check(v.sequence < maxMoves || (v.sequence === maxMoves && concede), 'limit');
  const after = result(value.after);
  check(!concede || after.winner === other(seat), 'illegal');
  return {
    envelope: {
      protocol,
      playerId: seat,
      matchId: head.matchId,
      sequence: v.sequence,
      beforeHash: head.hash,
      action: move,
    },
    after,
  };
}

export function compatible(data: Json, rulesHash?: string) {
  check(data.protocol === protocol, 'protocol', true);
  check(data.rulesRevision === rulesRevision, 'rules', true);
  check(str(data.rulesHash, digest) && (!rulesHash || data.rulesHash === rulesHash), 'pack', true);
  check(str(data.cosmeticHash, digest), 'pack', true);
}
export function hello(data: Json, rulesHash: string, art: string): Head {
  const h = obj(data.hello);
  compatible(h, rulesHash);
  check(h.cosmeticHash === art && str(h.matchId, /^[a-f0-9]{24}$/) && integer(data.sequence));
  return {
    matchId: h.matchId,
    sequence: data.sequence,
    ...result({ hash: h.stateHash, active: data.active, winner: data.winner }),
  };
}

export async function sha256(s: string) {
  const bytes = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

export interface Bucket {
  at: number;
  credit: number;
}
export function take(b: Bucket, capacity = 32, rate = 8) {
  const now = Date.now();
  b.credit = Math.min(capacity, b.credit + ((now - b.at) * rate) / 1000);
  b.at = now;
  if (b.credit < 1) return false;
  b.credit--;
  return true;
}
