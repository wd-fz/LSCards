import 'dart:math' show max, min;

import '../engine/codec.dart';
import '../events/game_event.dart' show GameEvent;
import 'cards.dart';
import '../script/board.dart' show entryDefense;
import 'types.dart';

const laneSize = 5;
// Natural growth looks only at the slots actually owned, including card effects.
const naturalCreditLimit = 12;
const creditLimit = 24;

int nextTurnCapacity(int slots) =>
    slots < naturalCreditLimit ? slots + 1 : min(slots, creditLimit);
const handLimit = 9;
const secretLimit = 3;

/// A permanent identity, independent of the current slot and of the card ID.
final class Piece {
  Piece({
    required this.uid,
    required this.owner,
    Side? origin,
    required this.cardId,
    required this.slot,
    required int attack,
    required this.health,
    required this.maxHealth,
    this.lane = Lane.support,
    this.armor = 0,
    this.resistance = 0,
    Iterable<Trait> traits = const [],
    this.fresh = false,
    this.moved = false,
    this.attacks = 0,
    this.suppressed = false,
    this.pinnedUntil = 0,
    this.immune = false,
    Map<int, int> links = const {},
    this.ambushUsed = false,
    Map<String, int> marks = const {},
  }) : marks = marks.isEmpty ? const {} : Map.unmodifiable(marks),
       origin = origin ?? owner,
       _attack = attack,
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
    Side? origin,
  }) => Piece(
    uid: uid,
    owner: owner,
    origin: origin,
    cardId: card.id,
    slot: slot,
    attack: card.attack,
    health: card.health,
    maxHealth: card.health,
    armor: card.armor,
    resistance: card.resistance,
    marks: {for (final e in card.keywords.entries) 'kw:${e.key}': e.value},
    traits: card.traits.where(
      (t) =>
          t != Trait.cooperation &&
          (t != Trait.smoke ||
              legacy ||
              (card.kind.isUnit &&
                  card.kind != CardKind.fighter &&
                  !card.traits.contains(Trait.guard) &&
                  !card.traits.contains(Trait.covert))),
    ),
    fresh: fresh,
  );

  final int uid;
  final Map<String, int> marks;
  int mark(String key) => marks[key] ?? 0;
  late final Map<String, int> keywordLevels = (marks.isEmpty && resistance == 0)
      ? const {}
      : Map.unmodifiable({
          if (resistance > 0) 'resistance': resistance,
          for (final e in marks.entries)
            if (e.key.startsWith('kw:') && e.value > 0)
              e.key.substring(3): e.value,
        });
  int stacks(String id) {
    if (id == 'armor') return armor;
    if (keywordLevels.containsKey(id)) return keywordLevels[id]!;
    return traits.any((t) => t.name == id) ? 1 : 0;
  }

  Piece marked(String key, int value) =>
      copyWith(marks: {...marks, key: value}..removeWhere((k, v) => v == 0));
  // owner 是目前能指挥这支部队的一方，origin 决定离场时回到谁的牌区。
  final Side owner, origin;
  final String cardId;
  static const hiddenId = '#covert';
  bool get masked => cardId == hiddenId;

  /// Only position and identity on this board are public while face down.
  Piece forViewer(Side viewer) {
    if (viewer == owner || !has(Trait.covert)) return this;
    return Piece.hidden(uid, owner, slot, lane: lane);
  }

  factory Piece.hidden(
    int uid,
    Side owner,
    int slot, {
    Lane lane = Lane.support,
  }) => Piece(
    uid: uid,
    owner: owner,
    cardId: hiddenId,
    slot: slot,
    lane: lane,
    attack: 0,
    health: 0,
    maxHealth: 0,
    traits: const [Trait.covert],
  );

  final Lane lane;

  /// Zero-based order within the line. A piece has no fixed screen position.
  final int slot;
  final int attack, health, maxHealth, armor, resistance;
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
      !has(Trait.covert) &&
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

  /// 抑制只移除超过基础防御的增益，决不补回已经失去的防御。
  /// 引擎结算和逐步动画使用同一规则，避免显示短暂的满防。
  Piece suppress(CardDef base) => copyWith(
    links: const {},
    immune: false,
    traits: const [],
    armor: 0,
    resistance: 0,
    suppressed: true,
    marks: const {},
    attack: base.attack,
    maxHealth: base.health,
    health: min(base.health, health),
  );

  Piece copyWith({
    String? cardId,
    int? slot,
    Side? owner,
    Lane? lane,
    int? attack,
    int? health,
    int? maxHealth,
    int? armor,
    int? resistance,
    Iterable<Trait>? traits,
    bool? fresh,
    bool? moved,
    int? attacks,
    bool? suppressed,
    int? pinnedUntil,
    bool? immune,
    Map<int, int>? links,
    bool? ambushUsed,
    Map<String, int>? marks,
  }) => Piece(
    uid: uid,
    owner: owner ?? this.owner,
    origin: origin,
    cardId: cardId ?? this.cardId,
    slot: slot ?? this.slot,
    lane: lane ?? this.lane,
    attack: attack ?? _attack,
    immune: immune ?? this.immune,
    links: links ?? this.links,
    health: health ?? this.health,
    maxHealth: maxHealth ?? this.maxHealth,
    armor: armor ?? this.armor,
    resistance: resistance ?? this.resistance,
    traits: traits ?? this.traits,
    fresh: fresh ?? this.fresh,
    moved: moved ?? this.moved,
    attacks: attacks ?? this.attacks,
    suppressed: suppressed ?? this.suppressed,
    pinnedUntil: pinnedUntil ?? this.pinnedUntil,
    ambushUsed: ambushUsed ?? this.ambushUsed,
    marks: marks ?? this.marks,
  );

  factory Piece.fromJson(Json j) => Piece(
    uid: j['uid'] as int,
    marks: asJson(j['marks'] ?? <String, Object?>{}).cast<String, int>(),
    owner: Side.values.byName(j['owner'] as String),
    origin: enumOrNull(Side.values, j['origin']),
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
    resistance: j['resistance'] as int? ?? 0,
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
    if (marks.isNotEmpty) 'marks': marks,
    'owner': owner.name,
    if (origin != owner) 'origin': origin.name,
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
    if (resistance != 0) 'resistance': resistance,
    'traits': traits.map((t) => t.name).toList()..sort(),
    'fresh': fresh,
    'moved': moved,
    'attacks': attacks,
    'suppressed': suppressed,
    if (pinned) 'pinnedUntil': pinnedUntil,
    if (ambushUsed) 'ambushUsed': true,
  };
}

/// 协力只看本回合开始时已在场的同国单位，不计算总部。
int cooperationCost(CardDef card, Set<String> formation, int morale) =>
    card.traits.contains(Trait.cooperation) && !formation.contains(card.faction)
    ? morale + 1
    : 0;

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

/// 只查看入场前的己方队形。按召唤顺序结算，自己的抵抗不算援军。
typedef ResistanceEntry = ({int damage, int defense});

extension ResistancePreview on ResistanceEntry {
  int healthAfter(int base) => max(0, base + defense - damage);
}

ResistanceEntry resistanceEntry(
  Iterable<Piece> field,
  Side side,
  CardDef card, {
  RuleBook? rules,
}) {
  final amount = entryDefense(field, side, card, rules: rules);
  return (damage: max(0, -amount), defense: max(0, amount));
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

// Display positions for the combined hand + reserved cards. Rebuilt by
// replay, never used for targeting, random choices or the position hash.
typedef _Slot = ({int position, bool known});

/// A local draw event is an identity, even for adjacent copies of the
/// same card. Only the owner sees the mapping. It is reconstructed during
/// replay, never serialized, hashed, or used by a rule.
final class DrawOrigins {
  const DrawOrigins._(this._slots);
  final Map<GameEvent, int> _slots;
  int? operator [](GameEvent event) => _slots[event];

  DrawOrigins _without(int index) => DrawOrigins._({
    for (final e in _slots.entries)
      if (e.value != index) e.key: e.value > index ? e.value - 1 : e.value,
  });
}

final class Commander {
  Commander({
    required this.faction,
    this.credits = 0,
    this.capacity = 0,
    this.coveredCost = 0,
    this.fatigue = 0,
    this.morale = 0,
    this.lastLoss,
    Map<String, int> campaign = const {},
    Iterable<int> revealed = const [],
    Iterable<String> formation = const [],
    this.reserve = false,
    Iterable<String> deck = const [],
    Iterable<String> hand = const [],
    Iterable<String> secrets = const [],
    Iterable<String> discard = const [],
    this.drawOrigins,
    List<({int position, bool known})>? displaySlots,
  }) : campaign = campaign.isEmpty ? const {} : Map.unmodifiable(campaign),
       _displaySlots = displaySlots == null
           ? null
           : List.unmodifiable(displaySlots),
       revealed = revealed.isEmpty ? const {} : Set.unmodifiable(revealed),
       formation = formation.isEmpty ? const {} : Set.unmodifiable(formation),
       deck = List.unmodifiable(deck),
       hand = List.unmodifiable(hand),
       secrets = List.unmodifiable(secrets),
       discard = List.unmodifiable(discard);

  final String faction;
  final String? lastLoss;
  final Map<String, int> campaign;
  int count(String key) => campaign[key] ?? 0;
  int marks(String key) => count('mod:$key');
  Map<String, int> get customMarks => {
    for (final entry in campaign.entries)
      if (entry.key.startsWith('mod:')) entry.key.substring(4): entry.value,
  };
  final int credits, capacity, fatigue, morale;
  // Part of the concealed payment already absorbed by a balance hitting 0 or 24.
  final int coveredCost;
  // 情报按手牌位置记录。同名的两张牌可有不同的可见性。
  final Set<int> revealed;
  final Set<String> formation;
  final bool reserve;
  final List<String> deck, hand, secrets, discard;
  final DrawOrigins? drawOrigins;

  Commander withDraw(String id, GameEvent event, {Iterable<String>? deck}) =>
      copyWith(
        deck: deck,
        hand: [...hand, id],
        drawOrigins: DrawOrigins._({
          ...?drawOrigins?._slots,
          event: hand.length,
        }),
      );
  // Activated counters stay reserved against the same nine-card limit.
  int get handSize => hand.length + secrets.length;

  final List<_Slot>? _displaySlots;
  _Slot _slot(int i) {
    final old = _displaySlots?[i];
    return (
      position: old?.position ?? i,
      known: old?.known == true || revealed.contains(i),
    );
  }

  /// The hand and reserved counters share one row. Actions still address
  /// their respective lists, even for duplicate copies of the same card.
  List<int> get handOrder {
    final order = List<int>.filled(handSize, 0);
    for (var i = 0; i < handSize; i++) {
      order[_slot(i).position] = i;
    }
    return List.unmodifiable(order);
  }

  // If intel had exposed a card, arming it must not cause that face or
  // any other exposed card to disappear or move in the opponent's view.
  Map<int, String> get publicIntel {
    if (_displaySlots == null && revealed.isEmpty) return const {};
    final result = <int, String>{};
    for (var i = 0; i < handSize; i++) {
      final slot = _slot(i);
      if (slot.known) {
        result[slot.position] = i < hand.length
            ? hand[i]
            : secrets[i - hand.length];
      }
    }
    return Map.unmodifiable(result);
  }

  List<_Slot>? _removeSlot(int i) {
    if (_displaySlots == null) return null;
    final pos = _slot(i).position;
    return [
      for (var j = 0; j < handSize; j++)
        if (j != i) _shift(_slot(j), pos, -1),
    ];
  }

  static _Slot _shift(_Slot slot, int from, int delta) => slot.position < from
      ? slot
      : (position: slot.position + delta, known: slot.known);

  Commander armFrom(Commander before, int index) {
    final held = before._slot(index);
    return copyWith(
      secrets: [...secrets, before.hand[index]],
      displaySlots: [
        for (var j = 0; j < handSize; j++) _shift(_slot(j), held.position, 1),
        held,
      ],
    );
  }

  Commander disarm(int index, int balance) {
    final slots = List.generate(handSize, _slot);
    slots.insert(hand.length, slots.removeAt(hand.length + index));
    return copyWith(
      hand: [...hand, secrets[index]],
      secrets: secrets.toList()..removeAt(index),
      credits: balance,
      displaySlots: slots,
    );
  }

  Commander revealCounter(int index) => copyWith(
    secrets: secrets.toList()..removeAt(index),
    displaySlots: _removeSlot(hand.length + index),
  );

  Commander withoutCard(int index) => copyWith(
    drawOrigins: drawOrigins?._without(index),
    displaySlots: _removeSlot(index),
    hand: hand.toList()..removeAt(index),
    revealed: revealed.isEmpty
        ? const []
        : [
            for (final i in revealed)
              if (i != index) i < index ? i : i - 1,
          ],
  );

  Commander copyWith({
    int? credits,
    int? capacity,
    int? coveredCost,
    int? fatigue,
    int? morale,
    String? lastLoss,
    Map<String, int>? campaign,
    Iterable<int>? revealed,
    Iterable<String>? formation,
    bool? reserve,
    Iterable<String>? deck,
    Iterable<String>? hand,
    Iterable<String>? secrets,
    Iterable<String>? discard,
    DrawOrigins? drawOrigins,
    List<({int position, bool known})>? displaySlots,
  }) => Commander(
    drawOrigins: drawOrigins ?? this.drawOrigins,
    displaySlots: displaySlots ?? _extendSlots(hand, secrets),
    faction: faction,
    credits: credits ?? this.credits,
    capacity: capacity ?? this.capacity,
    coveredCost: coveredCost ?? this.coveredCost,
    fatigue: fatigue ?? this.fatigue,
    morale: morale ?? this.morale,
    lastLoss: lastLoss ?? this.lastLoss,
    campaign: campaign ?? this.campaign,
    revealed: revealed ?? this.revealed,
    formation: formation ?? this.formation,
    reserve: reserve ?? this.reserve,
    deck: deck ?? this.deck,
    hand: hand ?? this.hand,
    secrets: secrets ?? this.secrets,
    discard: discard ?? this.discard,
  );

  List<_Slot>? _extendSlots(
    Iterable<String>? nextHand,
    Iterable<String>? nextSecrets,
  ) {
    if (_displaySlots == null) return null;
    final n =
        (nextHand?.length ?? hand.length) +
        (nextSecrets?.length ?? secrets.length);
    if (n == handSize) return _displaySlots;
    if (n < handSize) return null;
    // Draw and recall append to the hand, before the private reserve.
    return [
      ..._displaySlots.take(hand.length),
      for (var i = handSize; i < n; i++) (position: i, known: false),
      ..._displaySlots.skip(hand.length),
    ];
  }

  factory Commander.fromJson(Json j) => Commander(
    faction: j['faction'] as String,
    lastLoss: j['lastLoss'] as String?,
    campaign: asJson(j['campaign'] ?? <String, Object?>{}).cast<String, int>(),
    credits: j['credits'] as int,
    capacity: j['capacity'] as int,
    coveredCost: j['coveredCost'] as int? ?? 0,
    fatigue: j['fatigue'] as int,
    morale: j['morale'] as int? ?? 0,
    revealed: (j['revealed'] as List<Object?>?)?.cast<int>() ?? const [],
    formation: strings(j['formation'] ?? const <String>[]),
    reserve: j['reserve'] as bool? ?? false,
    deck: strings(j['deck']),
    hand: strings(j['hand']),
    secrets: strings(j['secrets']),
    discard: strings(j['discard']),
  );

  Json toJson() => {
    'faction': faction,
    'lastLoss': ?lastLoss,
    if (campaign.isNotEmpty) 'campaign': campaign,
    'credits': credits,
    'capacity': capacity,
    if (coveredCost != 0) 'coveredCost': coveredCost,
    'fatigue': fatigue,
    if (morale > 0) 'morale': morale,
    if (revealed.isNotEmpty) 'revealed': revealed.toList()..sort(),
    if (formation.isNotEmpty) 'formation': formation.toList()..sort(),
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

  /// 只记录可能打出协力的国家。没有此类牌的旧对局不增加任何存档字段。
  Set<String> startingFormation(RuleBook rules, Side side) {
    final p = player(side);
    final present = <String>{};
    for (final piece in pieces) {
      if (piece.owner != side) continue;
      final card = rules[piece.cardId];
      if (card.kind.isUnit) present.add(card.faction);
    }
    if (present.isEmpty) return const {};
    bool needed(String id) {
      final card = rules[id];
      return rules.salvageSources.contains(RuleBook.printId(id)) ||
          card.traits.contains(Trait.cooperation) &&
              present.contains(card.faction);
    }

    // 在场单位可能退回原持有者手中。起始阵容在抽牌和回合开始触发前固定。
    if (p.hand.any(needed) ||
        p.deck.any(needed) ||
        pieces.any(
          (u) =>
              u.origin == side && needed(u.cardId) ||
              u.owner == side &&
                  (u.has(Trait.salvage) ||
                      rules.salvageSources.contains(
                        RuleBook.printId(u.cardId),
                      )),
        )) {
      return present;
    }
    return const {};
  }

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
