import '../engine/codec.dart';
import '../models/types.dart';

enum Trigger {
  deploy,
  beforeAttack,
  hurt,
  death,
  turnStart,
  turnEnd,
  enterFront,
  enemyPlay,
  enemyAttack,
  kill,

  // Serialized by pre-1.7.1 packs. A capture is also a front entry, while
  // joining a friendly front does not satisfy this historical trigger.
  capture;

  bool respondsTo(Trigger event) =>
      this == event || this == enterFront && event == capture;

  bool get isReaction => this == enemyPlay || this == enemyAttack;
}

enum Junction { all, any, not }

enum Predicate {
  frontline,
  unitCount,
  kind,
  trait,
  hqHealth,
  health,
  inFront,
  knownCards,
}

enum Compare {
  atLeast,
  atMost,
  equal;

  bool test(int a, int b) => switch (this) {
    atLeast => a >= b,
    atMost => a <= b,
    equal => a == b,
  };
}

sealed class Condition {
  const Condition();

  factory Condition.fromJson(Json json) =>
      json.containsKey('join') ? Group.fromJson(json) : Check.fromJson(json);

  Json toJson();
}

final class Group extends Condition {
  Group(this.join, Iterable<Condition> children)
    : children = List.unmodifiable(children);
  final Junction join;
  final List<Condition> children;

  factory Group.fromJson(Json json) => Group(
    Junction.values.byName(json['join'] as String),
    readList(json['children'], Condition.fromJson),
  );

  @override
  Json toJson() => {
    'join': join.name,
    'children': children.map((c) => c.toJson()).toList(),
  };
}

/// Card/trait tests refer to the chosen target, or the triggering piece if no
/// manual target was provided. For frontline, "any" means unoccupied.
final class Check extends Condition {
  const Check(
    this.test, {
    this.side = Allegiance.ally,
    this.compare = Compare.atLeast,
    this.value = 1,
    this.kind,
    this.trait,
  });
  final Predicate test;
  final Allegiance side;
  final Compare compare;
  final int value;
  final CardKind? kind;
  final Trait? trait;

  factory Check.fromJson(Json json) => Check(
    Predicate.values.byName(json['test'] as String),
    side: enumOrNull(Allegiance.values, json['side']) ?? Allegiance.ally,
    compare: enumOrNull(Compare.values, json['compare']) ?? Compare.atLeast,
    value: json['value'] as int? ?? 1,
    kind: enumOrNull(CardKind.values, json['kind']),
    trait: enumOrNull(Trait.values, json['trait']),
  );

  @override
  Json toJson() => {
    'test': test.name,
    'side': side.name,
    'compare': compare.name,
    'value': value,
    'kind': ?kind?.name,
    'trait': ?trait?.name,
  };
}

enum Target {
  manual,
  self,
  source,
  ownHq,
  enemyHq,
  allAllies,
  allEnemies,
  randomAlly,
  randomEnemy,
  adjacent,
}

final class Selector {
  const Selector(
    this.target, {
    this.side = Allegiance.any,
    this.kind,
    this.trait,
    this.includeHq = false,
    this.lane,
    this.maxAttack,
  });
  final Target target;
  final Allegiance side;
  final CardKind? kind;
  final Trait? trait;
  final bool includeHq;
  final Lane? lane;
  final int? maxAttack;

  factory Selector.fromJson(Json json) => Selector(
    Target.values.byName(json['target'] as String),
    side: enumOrNull(Allegiance.values, json['side']) ?? Allegiance.any,
    kind: enumOrNull(CardKind.values, json['kind']),
    trait: enumOrNull(Trait.values, json['trait']),
    includeHq: json['includeHq'] as bool? ?? false,
    lane: enumOrNull(Lane.values, json['lane']),
    maxAttack: json['maxAttack'] as int?,
  );

  Json toJson() => {
    'target': target.name,
    'side': side.name,
    'includeHq': includeHq,
    'lane': ?lane?.name,
    'maxAttack': ?maxAttack,
    'kind': ?kind?.name,
    'trait': ?trait?.name,
  };
}

enum EffectType {
  damage,
  heal,
  buff,
  grant,
  remove,
  draw,
  credits,
  summon,
  recall,
  suppress,
  pin,
  immunity,
  link,
  retreat,
  cancel,
  intel,
  control,
  convert,
  promote,
  barrage,
  destroy,
  capacity,
  filledCapacity,
  destroyCapacity;

  bool get addsSlots => this == capacity || this == filledCapacity;
  bool get changesSlots => addsSlots || this == destroyCapacity;
  bool get playerEffect =>
      changesSlots || this == draw || this == credits || this == summon;
}

/// Board conversions use normal selectors. Hidden zones never use a piece id:
/// only a player explicitly choosing their own card supplies a hand index.
enum ConvertScope {
  unit,
  formation,
  chosenHand,
  randomHand,
  allHand,
  topDeck,
  randomDeck,
  allDeck;

  bool get board => this == unit || this == formation;
  bool get hand => this == chosenHand || this == randomHand || this == allHand;
  bool get random => this == randomHand || this == randomDeck;
  bool get counted => random || this == topDeck;
}

final class Effect {
  const Effect(
    this.type, {
    this.selector = const Selector(Target.self),
    this.amount = 1,
    this.defense = 0,
    this.trait,
    this.token,
    this.scope = ConvertScope.unit,
  });
  final EffectType type;
  final Selector selector;
  final int amount;
  final int defense;
  final Trait? trait;
  final String? token;
  final ConvertScope scope;
  bool get referencesCard =>
      type == EffectType.summon || type == EffectType.convert;
  bool get choosesHand =>
      type == EffectType.convert && scope == ConvertScope.chosenHand;

  factory Effect.fromJson(Json json) => Effect(
    EffectType.values.byName(json['type'] as String),
    selector: Selector.fromJson(asJson(json['selector'])),
    amount: json['amount'] as int? ?? 1,
    defense: json['defense'] as int? ?? 0,
    trait: enumOrNull(Trait.values, json['trait']),
    token: json['token'] as String?,
    scope: enumOrNull(ConvertScope.values, json['scope']) ?? ConvertScope.unit,
  );

  Json toJson() => {
    'type': type.name,
    'selector': selector.toJson(),
    'amount': amount,
    'defense': defense,
    'trait': ?trait?.name,
    'token': ?token,
    if (scope != ConvertScope.unit) 'scope': scope.name,
  };
}

final class Ability {
  Ability(this.trigger, Iterable<Effect> effects, {this.condition})
    : effects = List.unmodifiable(effects);
  final Trigger trigger;
  final Condition? condition;
  final List<Effect> effects;

  factory Ability.fromJson(Json json) => Ability(
    Trigger.values.byName(json['trigger'] as String),
    readList(json['effects'], Effect.fromJson),
    condition: json['condition'] == null
        ? null
        : Condition.fromJson(asJson(json['condition'])),
  );

  Json toJson() => {
    'trigger': trigger.name,
    'condition': ?condition?.toJson(),
    'effects': effects.map((e) => e.toJson()).toList(),
  };
}
