part of 'nodes.dart';

/// Shared by target selection, deck searches, formulae and passive effects.
/// A missing filter matches everything. All specified criteria must match.
enum Family { unit, air, land, nonCounter, collectible }

final class CardFilter {
  const CardFilter({
    this.family,
    this.kind,
    this.trait,
    this.without,
    this.lane,
    this.minAttack,
    this.minHealth,
    this.minPrintedHealth,
    this.maxHealth,
    this.maxOperation,
    this.minTraits,
    this.external = false,
    this.maxAttack,
    this.minCost,
    this.maxCost,
    this.minOperation,
    this.maxTraits,
    this.nation,
    this.rarity,
    this.skill,
    this.id,
    this.other = false,
    this.sameName = false,
  });

  final Family? family;
  final CardKind? kind;
  final Trait? trait, without;
  final Lane? lane;
  final int? minAttack, maxAttack, minCost, maxCost, minOperation, maxTraits;
  final String? nation, skill, id;
  final Rarity? rarity;
  final bool other, sameName, external;
  final int? minHealth, minPrintedHealth, maxHealth, maxOperation, minTraits;

  factory CardFilter.fromJson(Json j) => CardFilter(
    family: enumOrNull(Family.values, j['family']),
    kind: enumOrNull(CardKind.values, j['kind']),
    trait: enumOrNull(Trait.values, j['trait']),
    without: enumOrNull(Trait.values, j['without']),
    lane: enumOrNull(Lane.values, j['lane']),
    minAttack: j['minAttack'] as int?,
    minHealth: j['minHealth'] as int?,
    minPrintedHealth: j['minPrintedHealth'] as int?,
    maxHealth: j['maxHealth'] as int?,
    maxOperation: j['maxOperation'] as int?,
    minTraits: j['minTraits'] as int?,
    external: j['external'] as bool? ?? false,
    maxAttack: j['maxAttack'] as int?,
    minCost: j['minCost'] as int?,
    maxCost: j['maxCost'] as int?,
    minOperation: j['minOperation'] as int?,
    maxTraits: j['maxTraits'] as int?,
    nation: j['nation'] as String?,
    rarity: enumOrNull(Rarity.values, j['rarity']),
    skill: j['skill'] as String?,
    id: j['id'] as String?,
    other: j['other'] as bool? ?? false,
    sameName: j['sameName'] as bool? ?? false,
  );

  Json toJson() => {
    'family': ?family?.name,
    'kind': ?kind?.name,
    'trait': ?trait?.name,
    'without': ?without?.name,
    'lane': ?lane?.name,
    'minAttack': ?minAttack,
    'minHealth': ?minHealth,
    'minPrintedHealth': ?minPrintedHealth,
    'maxHealth': ?maxHealth,
    'maxOperation': ?maxOperation,
    'minTraits': ?minTraits,
    if (external) 'external': true,
    'maxAttack': ?maxAttack,
    'minCost': ?minCost,
    'maxCost': ?maxCost,
    'minOperation': ?minOperation,
    'maxTraits': ?maxTraits,
    'nation': ?nation,
    'rarity': ?rarity?.name,
    'skill': ?skill,
    'id': ?id,
    if (other) 'other': true,
    if (sameName) 'sameName': true,
  };
}

/// Public statistics plus values available during resolution. These numbers
/// are never sent by the acting client.
enum Metric {
  units,
  attackSum,
  attackLead,
  healthSum,
  kinds,
  pieces,
  hqHealth,
  capacity,
  credits,
  handSize,
  deckSize,
  discardSize,
  marks,
  casualties,
  lostSlots,
  sharedCapacity,
  turn,
  selfAttack,
  selfHealth,
  printedHealth,
  selfResistance,
  selfMark,
  sourceAttack,
  sourceHealth,
  sourceOperation,
  sourceCost,
  targetAttack,
  targetHealth,
  targetTotal,
  targetOperation,
  eventAmount,
  previousCount;

  bool get field =>
      this == units ||
      this == attackSum ||
      this == healthSum ||
      this == kinds ||
      this == pieces;
  bool get usesSide =>
      field ||
      const {
        hqHealth,
        capacity,
        credits,
        handSize,
        deckSize,
        discardSize,
        marks,
        casualties,
        lostSlots,
      }.contains(this);
  bool get usesKey => this == marks || this == selfMark;
  bool get filterable => field || this == deckSize || this == discardSize;
  bool get target =>
      this == targetAttack ||
      this == targetHealth ||
      this == targetTotal ||
      this == targetOperation;
  bool get self =>
      this == selfAttack ||
      this == selfHealth ||
      this == printedHealth ||
      this == selfResistance ||
      this == selfMark;
}

final class Formula {
  const Formula(
    this.metric, {
    this.side = Allegiance.ally,
    this.where,
    this.key = '',
    this.factor = 1,
    this.divisor = 1,
    this.offset = 0,
    this.cap = 999,
  });
  final Metric metric;
  final Allegiance side;
  final CardFilter? where;
  final String key;
  final int factor, divisor, offset, cap;

  /// Prescribed integer arithmetic is the same on native, JS and Wasm.
  int evaluate(int input) {
    final n = input.clamp(-999999, 999999) * factor;
    return (n ~/ divisor + offset).clamp(-cap, cap);
  }

  factory Formula.fromJson(Json j) => Formula(
    Metric.values.byName(j['metric'] as String),
    side: enumOrNull(Allegiance.values, j['side']) ?? Allegiance.ally,
    where: j['where'] == null ? null : CardFilter.fromJson(asJson(j['where'])),
    key: j['key'] as String? ?? '',
    factor: j['factor'] as int? ?? 1,
    divisor: j['divisor'] as int? ?? 1,
    offset: j['offset'] as int? ?? 0,
    cap: j['cap'] as int? ?? 999,
  );
  Json toJson() => {
    'metric': metric.name,
    if (side != Allegiance.ally) 'side': side.name,
    'where': ?where?.toJson(),
    if (key.isNotEmpty) 'key': key,
    if (factor != 1) 'factor': factor,
    if (divisor != 1) 'divisor': divisor,
    if (offset != 0) 'offset': offset,
    if (cap != 999) 'cap': cap,
  };
}

/// Changes to a copy are local to that card, never the global definition.
final class Adjustment {
  const Adjustment({
    this.cost,
    this.operation,
    this.attack,
    this.health,
    this.resistance,
    this.grant,
    this.second,
    this.absolute = false,
  });
  final int? cost, operation, attack, health, resistance;
  final Trait? grant, second;
  final bool absolute;

  factory Adjustment.fromJson(Json j) => Adjustment(
    cost: j['cost'] as int?,
    operation: j['operation'] as int?,
    attack: j['attack'] as int?,
    health: j['health'] as int?,
    resistance: j['resistance'] as int?,
    grant: enumOrNull(Trait.values, j['grant']),
    second: enumOrNull(Trait.values, j['second']),
    absolute: j['absolute'] as bool? ?? false,
  );
  Json toJson() => {
    'cost': ?cost,
    'operation': ?operation,
    'attack': ?attack,
    'health': ?health,
    'resistance': ?resistance,
    'grant': ?grant?.name,
    'second': ?second?.name,
    if (absolute) 'absolute': true,
  };
}

enum Destination { support, front, supportFirst, frontFirst }

enum CopySource { specified, self, lastLoss, chosen }

enum Zone { hand, deck, both }

enum Farewell { none, front, support, all }

enum Passive {
  incomingLimit,
  combatLimit,
  combatMultiplier,
  combatBonus,
  extraAttack,
  priorityTarget,
  untargetable,
  alsoTank,
  cannotAttack,
  fixedAttack,
  cannotDiscard,
  visible,
  deployOnDraw,
  autoDeploy,
  autoDraw,
  discount,
  suppressProof,
  holdUntil,
  research;

  bool get hand => const {
    cannotDiscard,
    holdUntil,
    research,
    visible,
    deployOnDraw,
    autoDeploy,
    autoDraw,
    discount,
  }.contains(this);
  bool get hasAmount => const {
    incomingLimit,
    combatLimit,
    combatMultiplier,
    combatBonus,
    autoDeploy,
    autoDraw,
    holdUntil,
    discount,
  }.contains(this);
  bool get filtered =>
      this == combatMultiplier ||
      this == combatBonus ||
      this == autoDeploy ||
      this == discount;
}

/// Orders can leave an effect waiting for an event, or grant a death
/// ability to a unit without inserting any executable code into the save.
enum Lifetime { instant, next, turn, ongoing, granted }

enum RepeatLimit { none, perUnit, perCard, shared }

T? _read<T>(Object? value, T Function(Json) parse) =>
    value == null ? null : parse(asJson(value));
