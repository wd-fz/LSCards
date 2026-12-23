import 'dart:math' show max;

import '../engine/codec.dart';
import 'cards.dart';
import 'types.dart';

const laneSize = 5;
const creditLimit = 12;
const handLimit = 9;
const secretLimit = 3;

/// A permanent identity, independent of the current slot and of the card ID.
final class Piece {
  Piece({
    required this.uid,
    required this.owner,
    required this.cardId,
    required this.slot,
    required int attack,
    required this.health,
    required this.maxHealth,
    this.lane = Lane.support,
    this.armor = 0,
    Iterable<Trait> traits = const [],
    this.fresh = false,
    this.moved = false,
    this.attacks = 0,
    this.suppressed = false,
    this.pinnedUntil = 0,
    this.immune = false,
    Map<int, int> links = const {},
    this.ambushUsed = false,
  }) : _attack = attack,
       attack = links.isEmpty
           ? attack
           : links.values.fold<int>(attack, (sum, n) => sum + n),
       links = links.isEmpty ? const {} : Map.unmodifiable(links),
       traits = Set.unmodifiable(
         lane == Lane.front ? traits.where((t) => t != Trait.smoke) : traits,
       );

  factory Piece.deploy(
    int uid,
    Side owner,
    CardDef card,
    int slot, {
    bool fresh = true,
    bool legacy = false,
  }) => Piece(
    uid: uid,
    owner: owner,
    cardId: card.id,
    slot: slot,
    attack: card.attack,
    health: card.health,
    maxHealth: card.health,
    armor: card.armor,
    traits:
        legacy ||
            (card.kind.isUnit &&
                card.kind != CardKind.fighter &&
                !card.traits.contains(Trait.guard))
        ? card.traits
        : card.traits.difference({Trait.smoke}),
    fresh: fresh,
  );

  final int uid;
  final Side owner;
  final String cardId;
  final Lane lane;

  /// Zero-based order within the line. A piece has no fixed screen position.
  final int slot;
  final int attack, health, maxHealth, armor;
  final Set<Trait> traits;
  final bool fresh, moved, suppressed, ambushUsed, immune;
  // 每个钳击伙伴单独记账。加减攻击只作用于自身属性，断开连接不抹掉后来获得的加成。
  final Map<int, int> links;
  final int _attack;
  int get linkedAttack => attack - _attack;
  Piece withLink(int uid, int bonus) => copyWith(
    links: bonus > 0 ? {...links, uid: bonus} : (Map.of(links)..remove(uid)),
  );
  final int attacks;
  final int pinnedUntil;
  bool get pinned => pinnedUntil != 0;
  bool canReceiveSmoke(CardKind kind) =>
      lane == Lane.support &&
      kind.isUnit &&
      kind != CardKind.fighter &&
      !has(Trait.guard);

  bool has(Trait t) => traits.contains(t);
  bool adjacent(Piece other) =>
      owner == other.owner &&
      lane == other.lane &&
      (slot - other.slot).abs() == 1;

  // 防御没有硬上限。maxHealth 只记录当前增益下的最高防御，供受伤标识使用。
  Piece gainDefense(int amount) => copyWith(
    health: health + amount,
    maxHealth: max(maxHealth, health + amount),
  );

  Piece boost(int power, int defense) => copyWith(
    attack: max(0, _attack + power),
    health: max(0, health + defense),
    maxHealth: max(1, maxHealth + defense),
  );

  Piece copyWith({
    int? slot,
    Lane? lane,
    int? attack,
    int? health,
    int? maxHealth,
    int? armor,
    Iterable<Trait>? traits,
    bool? fresh,
    bool? moved,
    int? attacks,
    bool? suppressed,
    int? pinnedUntil,
    bool? immune,
    Map<int, int>? links,
    bool? ambushUsed,
  }) => Piece(
    uid: uid,
    owner: owner,
    cardId: cardId,
    slot: slot ?? this.slot,
    lane: lane ?? this.lane,
    attack: attack ?? _attack,
    immune: immune ?? this.immune,
    links: links ?? this.links,
    health: health ?? this.health,
    maxHealth: maxHealth ?? this.maxHealth,
    armor: armor ?? this.armor,
    traits: traits ?? this.traits,
    fresh: fresh ?? this.fresh,
    moved: moved ?? this.moved,
    attacks: attacks ?? this.attacks,
    suppressed: suppressed ?? this.suppressed,
    pinnedUntil: pinnedUntil ?? this.pinnedUntil,
    ambushUsed: ambushUsed ?? this.ambushUsed,
  );

  factory Piece.fromJson(Json j) => Piece(
    uid: j['uid'] as int,
    owner: Side.values.byName(j['owner'] as String),
    cardId: j['cardId'] as String,
    slot: j['slot'] as int,
    lane: Lane.values.byName(j['lane'] as String),
    attack: j['attack'] as int,
    immune: j['immune'] as bool? ?? false,
    links: j['links'] == null
        ? const {}
        : {
            for (final e in asJson(j['links']).entries)
              int.parse(e.key): e.value as int,
          },
    health: j['health'] as int,
    maxHealth: j['maxHealth'] as int,
    armor: j['armor'] as int,
    fresh: j['fresh'] as bool,
    moved: j['moved'] as bool,
    suppressed: j['suppressed'] as bool,
    pinnedUntil: j['pinnedUntil'] as int? ?? 0,
    ambushUsed: j['ambushUsed'] as bool? ?? false,
    attacks: j['attacks'] as int,
    traits: strings(j['traits']).map(Trait.values.byName),
  );

  Json toJson() => {
    'uid': uid,
    'owner': owner.name,
    'cardId': cardId,
    'lane': lane.name,
    'slot': slot,
    'attack': _attack,
    if (immune) 'immune': true,
    if (links.isNotEmpty)
      'links': {for (final e in links.entries) e.key.toString(): e.value},
    'health': health,
    'maxHealth': maxHealth,
    'armor': armor,
    'traits': traits.map((t) => t.name).toList()..sort(),
    'fresh': fresh,
    'moved': moved,
    'attacks': attacks,
    'suppressed': suppressed,
    if (pinned) 'pinnedUntil': pinnedUntil,
    if (ambushUsed) 'ambushUsed': true,
  };
}

/// 山地只在新单位进场时计数。手牌预览、AI 和结算读取同一份公开队形。
int mountainBonus(
  RuleBook rules,
  Iterable<Piece> field,
  Side side,
  CardDef card,
) {
  if (!card.kind.isUnit || !card.traits.contains(Trait.mountain)) return 0;
  return field
      .where(
        (u) =>
            u.owner == side &&
            u.has(Trait.mountain) &&
            rules[u.cardId].kind.isUnit,
      )
      .length;
}

/// Compact gaps without reordering the underlying list. Trigger resolution
/// and seeded random selection continue to follow creation order.
List<Piece> compactLines(Iterable<Piece> input) {
  final pieces = input.toList(growable: false);
  final occupied = [0, 0, 0];
  int line(Piece p) => p.lane == Lane.front ? 2 : p.owner.index;
  for (final p in pieces) {
    if (p.slot < 0 || p.slot >= laneSize) {
      throw const FormatException('Invalid position');
    }
    final bit = 1 << p.slot;
    final row = line(p);
    if (occupied[row] & bit != 0) {
      throw const FormatException('Duplicate position');
    }
    occupied[row] |= bit;
  }
  if (occupied.any((row) => row & (row + 1) != 0)) {
    for (final (i, p) in pieces.indexed) {
      final mask = occupied[line(p)];
      var rank = 0;
      for (var gap = 0; gap < p.slot; gap++) {
        rank += (mask >> gap) & 1;
      }
      if (p.slot != rank) pieces[i] = p.copyWith(slot: rank);
    }
  }
  return List.unmodifiable(pieces);
}

/// Insert at the requested gap, shifting neighbours to its right. Also used
/// by the presentation layer to reconstruct intermediate event positions.
List<Piece> insertInLine(List<Piece> pieces, Piece unit) {
  bool shift(Piece p) =>
      p.lane == unit.lane && p.owner == unit.owner && p.slot >= unit.slot;
  return compactLines([
    for (final p in pieces)
      p.uid == unit.uid
          ? unit
          : shift(p)
          ? p.copyWith(slot: p.slot + 1)
          : p,
    if (!pieces.any((p) => p.uid == unit.uid)) unit,
  ]);
}

final class Commander {
  Commander({
    required this.faction,
    this.credits = 0,
    this.capacity = 0,
    this.fatigue = 0,
    this.reserve = false,
    Iterable<String> deck = const [],
    Iterable<String> hand = const [],
    Iterable<String> secrets = const [],
    Iterable<String> discard = const [],
  }) : deck = List.unmodifiable(deck),
       hand = List.unmodifiable(hand),
       secrets = List.unmodifiable(secrets),
       discard = List.unmodifiable(discard);

  final String faction;
  final int credits, capacity, fatigue;
  final bool reserve;
  final List<String> deck, hand, secrets, discard;
  // Activated counters stay reserved against the same nine-card limit.
  int get handSize => hand.length + secrets.length;

  Commander copyWith({
    int? credits,
    int? capacity,
    int? fatigue,
    bool? reserve,
    Iterable<String>? deck,
    Iterable<String>? hand,
    Iterable<String>? secrets,
    Iterable<String>? discard,
  }) => Commander(
    faction: faction,
    credits: credits ?? this.credits,
    capacity: capacity ?? this.capacity,
    fatigue: fatigue ?? this.fatigue,
    reserve: reserve ?? this.reserve,
    deck: deck ?? this.deck,
    hand: hand ?? this.hand,
    secrets: secrets ?? this.secrets,
    discard: discard ?? this.discard,
  );

  factory Commander.fromJson(Json j) => Commander(
    faction: j['faction'] as String,
    credits: j['credits'] as int,
    capacity: j['capacity'] as int,
    fatigue: j['fatigue'] as int,
    reserve: j['reserve'] as bool? ?? false,
    deck: strings(j['deck']),
    hand: strings(j['hand']),
    secrets: strings(j['secrets']),
    discard: strings(j['discard']),
  );

  Json toJson() => {
    'faction': faction,
    'credits': credits,
    'capacity': capacity,
    'fatigue': fatigue,
    'reserve': reserve,
    'deck': deck,
    'hand': hand,
    'secrets': secrets,
    'discard': discard,
  };
}

/// Only the engine, persistence and synchronization layer handle this snapshot.
/// UI and AI receive a PlayerView, never a MatchState.
final class MatchState {
  MatchState({
    required this.a,
    required this.b,
    required this.rng,
    required Iterable<Piece> pieces,
    this.phase = Phase.mulligan,
    this.turn = 0,
    this.active = Side.a,
    this.nextUid = 3,
    this.revision = 0,
    this.winner,
  }) : pieces = compactLines(pieces);

  final Commander a, b;
  final List<Piece> pieces;
  final Phase phase;
  final int turn, nextUid, revision, rng;
  final Side active;
  final Side? winner;
  late final String hash = hashJson(toJson());
  Commander player(Side side) => side == Side.a ? a : b;
  Piece? piece(int uid) => pieces.where((u) => u.uid == uid).firstOrNull;
  Side? get front =>
      pieces.where((u) => u.lane == Lane.front).firstOrNull?.owner;

  MatchState copyWith({
    Commander? a,
    Commander? b,
    int? rng,
    Iterable<Piece>? pieces,
    Phase? phase,
    int? turn,
    Side? active,
    int? nextUid,
    int? revision,
    Side? winner,
  }) => MatchState(
    a: a ?? this.a,
    b: b ?? this.b,
    rng: rng ?? this.rng,
    pieces: pieces ?? this.pieces,
    phase: phase ?? this.phase,
    turn: turn ?? this.turn,
    active: active ?? this.active,
    nextUid: nextUid ?? this.nextUid,
    revision: revision ?? this.revision,
    winner: winner ?? this.winner,
  );

  factory MatchState.fromJson(Json j) => MatchState(
    a: Commander.fromJson(asJson(j['a'])),
    b: Commander.fromJson(asJson(j['b'])),
    rng: j['rng'] as int,
    pieces: readList(j['pieces'], Piece.fromJson),
    phase: Phase.values.byName(j['phase'] as String),
    turn: j['turn'] as int,
    active: Side.values.byName(j['active'] as String),
    nextUid: j['nextUid'] as int,
    revision: j['revision'] as int,
    winner: enumOrNull(Side.values, j['winner']),
  );

  Json toJson() => {
    'a': a.toJson(),
    'b': b.toJson(),
    'rng': rng,
    'pieces': pieces.map((u) => u.toJson()).toList(),
    'phase': phase.name,
    'turn': turn,
    'active': active.name,
    'nextUid': nextUid,
    'revision': revision,
    'winner': winner?.name,
  };
}
