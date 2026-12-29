import '../engine/codec.dart';
import '../models/types.dart';

part 'parameters.dart';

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
  capture,
  allyDeploy,
  enemyDeploy,
  allyDeath,
  enemyDeath,
  allyMarch,
  enemyMarch,
  resistance,
  smokeLifted,
  recalled,
  afterAttack,
  enemyGrowth,
  hqHurt,
  allyOrder,
  enemyOrder,
  passive,
  refill,
  enemyHqHurt,
  beforeHqHurt;

  bool respondsTo(Trigger event) =>
      this == event || this == enterFront && event == capture;

  bool get isReaction => this == enemyPlay || this == enemyAttack;
  bool get counterEvent =>
      isReaction ||
      this == beforeHqHurt ||
      this == enemyMarch ||
      this == enemyGrowth ||
      this == hqHurt;
  bool get observer => index >= allyDeploy.index && this != passive;
  bool get schedulable => const {
    refill,
    turnStart,
    turnEnd,
    allyDeploy,
    enemyDeploy,
    allyDeath,
    enemyDeath,
    allyMarch,
    enemyMarch,
    resistance,
    enemyGrowth,
    hqHurt,
    enemyHqHurt,
    enemyOrder,
  }.contains(this);
  bool get variable => index > capture.index;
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
  namedUnits,
  marks,
  handSize,
  capacity,
  measure,
  nation,
  selfTrait,
  cardTrait,
  targetNation,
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
    this.measure,
    this.side = Allegiance.ally,
    this.compare = Compare.atLeast,
    this.value = 1,
    this.key = '',
    this.kind,
    this.trait,
  });
  final Predicate test;
  final Formula? measure;
  final Allegiance side;
  final Compare compare;
  final int value;
  final String key;
  final CardKind? kind;
  final Trait? trait;

  factory Check.fromJson(Json json) => Check(
    Predicate.values.byName(json['test'] as String),
    measure: _read(json['measure'], Formula.fromJson),
    side: enumOrNull(Allegiance.values, json['side']) ?? Allegiance.ally,
    compare: enumOrNull(Compare.values, json['compare']) ?? Compare.atLeast,
    key: json['key'] as String? ?? '',
    value: json['value'] as int? ?? 1,
    kind: enumOrNull(CardKind.values, json['kind']),
    trait: enumOrNull(Trait.values, json['trait']),
  );

  @override
  Json toJson() => {
    'test': test.name,
    'measure': ?measure?.toJson(),
    'side': side.name,
    'compare': compare.name,
    'value': value,
    if (key.isNotEmpty) 'key': key,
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
  all,
  previous,
  matching;

  bool get supportsRange => const {
    all,
    allAllies,
    allEnemies,
    adjacent,
    previous,
    matching,
  }.contains(this);
}

final class Selector {
  const Selector(
    this.target, {
    this.where,
    this.radius = 0,
    this.skip = 0,
    this.take = 0,
    this.shuffled = false,
    this.union = false,
    this.takeFrom,
    this.allowEmpty = false,
    this.side = Allegiance.any,
    this.kind,
    this.trait,
    this.includeHq = false,
    this.lane,
    this.maxAttack,
  });
  final Target target;
  final CardFilter? where;
  final int radius, skip, take;
  final bool shuffled, union;
  final Formula? takeFrom;
  final bool allowEmpty;
  bool get hasRange =>
      skip != 0 || take != 0 || shuffled || union || takeFrom != null;
  bool get extended =>
      where != null ||
      radius != 0 ||
      hasRange ||
      allowEmpty ||
      target.index > Target.adjacent.index;
  final Allegiance side;
  final CardKind? kind;
  final Trait? trait;
  final bool includeHq;
  final Lane? lane;
  final int? maxAttack;

  factory Selector.fromJson(Json json) => Selector(
    Target.values.byName(json['target'] as String),
    where: _read(json['where'], CardFilter.fromJson),
    radius: json['radius'] as int? ?? 0,
    skip: json['skip'] as int? ?? 0,
    take: json['take'] as int? ?? 0,
    shuffled: json['shuffled'] as bool? ?? false,
    union: json['union'] as bool? ?? false,
    takeFrom: _read(json['takeFrom'], Formula.fromJson),
    allowEmpty: json['allowEmpty'] as bool? ?? false,
    side: enumOrNull(Allegiance.values, json['side']) ?? Allegiance.any,
    kind: enumOrNull(CardKind.values, json['kind']),
    trait: enumOrNull(Trait.values, json['trait']),
    includeHq: json['includeHq'] as bool? ?? false,
    lane: enumOrNull(Lane.values, json['lane']),
    maxAttack: json['maxAttack'] as int?,
  );

  Json toJson() => {
    'target': target.name,
    'where': ?where?.toJson(),
    if (radius != 0) 'radius': radius,
    if (skip != 0) 'skip': skip,
    if (take != 0) 'take': take,
    if (shuffled) 'shuffled': true,
    if (union) 'union': true,
    'takeFrom': ?takeFrom?.toJson(),
    if (allowEmpty) 'allowEmpty': true,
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
  destroyCapacity,
  create,
  mark,
  shuffleIn,
  seek,
  discard,
  reinforce,
  modifyCards,
  setCapacity,
  nextCredits,
  income,
  skipDraw,
  skipTurn,
  erase,
  setDefense,
  setAttack,
  setOperation,
  triggerResistance,
  fight,
  distribute,
  split,
  volley,
  duplicate,
  pieceMark,
  protect,
  remember,
  eraseRemembered,
  passive,
  redirect,
  victory,
  orderDiscount,
  select,
  topDeck,
  adjustUnit,
  quickAction,
  scaleOperation,
  redeploy,
  discover,
  randomReward;

  bool get extended => index > mark.index;
  bool get hasFormula => const {
    damage,
    heal,
    buff,
    draw,
    credits,
    summon,
    link,
    barrage,
    capacity,
    filledCapacity,
    destroyCapacity,
    create,
    mark,
    shuffleIn,
    seek,
    discard,
    reinforce,
    setCapacity,
    nextCredits,
    income,
    skipTurn,
    setDefense,
    setAttack,
    setOperation,
    distribute,
    split,
    volley,
    duplicate,
    pieceMark,
    orderDiscount,
    scaleOperation,
  }.contains(this);
  bool get adjustable =>
      this == create ||
      this == shuffleIn ||
      this == reinforce ||
      this == modifyCards ||
      this == adjustUnit ||
      this == discover ||
      this == duplicate;
  bool get copyOrigin =>
      this == create || this == shuffleIn || this == reinforce;
  bool get matchesCards =>
      this == seek ||
      this == discard ||
      this == modifyCards ||
      this == discover;
  bool get deploys => this == reinforce || this == duplicate;
  bool get singleTarget => this == fight || this == remember;
  bool get usesKey =>
      this == mark ||
      this == pieceMark ||
      this == remember ||
      this == eraseRemembered;
  bool get boardEffect =>
      !playerEffect &&
      this != passive &&
      this != intel &&
      this != cancel &&
      this != redirect &&
      this != eraseRemembered;
  bool get numeric => hasFormula || this == promote;

  bool get addsSlots => this == capacity || this == filledCapacity;
  bool get changesSlots => addsSlots || this == destroyCapacity;
  bool get playerEffect =>
      const {
        shuffleIn,
        orderDiscount,
        victory,
        discover,
        seek,
        discard,
        reinforce,
        modifyCards,
        setCapacity,
        nextCredits,
        income,
        skipDraw,
        skipTurn,
      }.contains(this) ||
      this == create ||
      this == mark ||
      changesSlots ||
      this == draw ||
      this == credits ||
      this == summon;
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
    this.key = '',
    this.scope = ConvertScope.unit,
    this.amountFrom,
    this.defenseFrom,
    this.repeat,
    this.match,
    this.adjust,
    this.passive,
    this.destination = Destination.support,
    this.origin = CopySource.specified,
    this.zone = Zone.hand,
    this.farewell = Farewell.none,
    this.extra = const [],
    this.traits = const [],
  });
  final EffectType type;
  final Selector selector;
  final int amount;
  final int defense;
  final Trait? trait;
  final String? token;
  final String key;
  final ConvertScope scope;
  final Formula? amountFrom, defenseFrom, repeat;
  final CardFilter? match;
  final Adjustment? adjust;
  final Passive? passive;
  final Destination destination;
  final CopySource origin;
  final Zone zone;
  final Farewell farewell;
  final List<String> extra;
  final List<Trait> traits;

  bool get extended =>
      type.extended ||
      selector.extended ||
      amountFrom != null ||
      defenseFrom != null ||
      repeat != null ||
      match != null ||
      adjust != null ||
      passive != null ||
      destination != Destination.support ||
      origin != CopySource.specified ||
      zone != Zone.hand ||
      farewell != Farewell.none ||
      extra.isNotEmpty ||
      traits.isNotEmpty;

  Iterable<Formula> get expressions sync* {
    if (amountFrom != null) yield amountFrom!;
    if (defenseFrom != null) yield defenseFrom!;
    if (repeat != null) yield repeat!;
    if (selector.takeFrom != null) yield selector.takeFrom!;
  }

  Iterable<CardFilter> get filters sync* {
    if (selector.where != null) yield selector.where!;
    if (match != null) yield match!;
    for (final f in expressions) {
      if (f.where != null) yield f.where!;
    }
  }

  Effect resolved(int value, int health) => Effect(
    type,
    selector: selector,
    amount: value,
    defense: health,
    trait: trait,
    token: token,
    key: key,
    scope: scope,
    match: match,
    adjust: adjust,
    destination: destination,
    origin: origin,
    zone: zone,
    passive: passive,
    farewell: farewell,
    extra: extra,
    traits: traits,
  );
  bool get referencesCard =>
      type == EffectType.summon ||
      type == EffectType.redeploy ||
      type.copyOrigin && origin == CopySource.specified ||
      type == EffectType.convert;
  bool get choosesHand =>
      type == EffectType.convert && scope == ConvertScope.chosenHand;

  factory Effect.fromJson(Json json) => Effect(
    EffectType.values.byName(json['type'] as String),
    selector: Selector.fromJson(asJson(json['selector'])),
    amount: json['amount'] as int? ?? 1,
    defense: json['defense'] as int? ?? 0,
    trait: enumOrNull(Trait.values, json['trait']),
    key: json['key'] as String? ?? '',
    token: json['token'] as String?,
    scope: enumOrNull(ConvertScope.values, json['scope']) ?? ConvertScope.unit,
    amountFrom: _read(json['amountFrom'], Formula.fromJson),
    defenseFrom: _read(json['defenseFrom'], Formula.fromJson),
    repeat: _read(json['repeat'], Formula.fromJson),
    match: _read(json['match'], CardFilter.fromJson),
    adjust: _read(json['adjust'], Adjustment.fromJson),
    passive: enumOrNull(Passive.values, json['passive']),
    destination:
        enumOrNull(Destination.values, json['destination']) ??
        Destination.support,
    origin:
        enumOrNull(CopySource.values, json['origin']) ?? CopySource.specified,
    farewell: enumOrNull(Farewell.values, json['farewell']) ?? Farewell.none,
    zone: enumOrNull(Zone.values, json['zone']) ?? Zone.hand,
    extra: List.unmodifiable(
      (json['extra'] as List? ?? const []).cast<String>(),
    ),
    traits: List.unmodifiable(
      (json['traits'] as List? ?? const []).cast<String>().map(
        Trait.values.byName,
      ),
    ),
  );

  Json toJson() => {
    'type': type.name,
    'selector': selector.toJson(),
    'amount': amount,
    'defense': defense,
    'trait': ?trait?.name,
    'token': ?token,
    if (key.isNotEmpty) 'key': key,
    if (scope != ConvertScope.unit) 'scope': scope.name,
    'amountFrom': ?amountFrom?.toJson(),
    'defenseFrom': ?defenseFrom?.toJson(),
    'repeat': ?repeat?.toJson(),
    'match': ?match?.toJson(),
    'adjust': ?adjust?.toJson(),
    'passive': ?passive?.name,
    if (destination != Destination.support) 'destination': destination.name,
    if (origin != CopySource.specified) 'origin': origin.name,
    if (zone != Zone.hand) 'zone': zone.name,
    if (farewell != Farewell.none) 'farewell': farewell.name,
    if (extra.isNotEmpty) 'extra': extra,
    if (traits.isNotEmpty) 'traits': traits.map((t) => t.name).toList(),
  };
}

/// A fallback belongs to the immediately preceding conditional ability.
/// A play can carry one decision. Its alternatives are keyed by list index.
enum Branch { sequence, fallback, choice, random }

final class Ability {
  Ability(
    this.trigger,
    Iterable<Effect> effects, {
    this.condition,
    this.branch = Branch.sequence,
    this.skill = '',
    this.limit = RepeatLimit.none,
    this.uses = 1,
    this.stackLimit = 24,
    this.lifetime = Lifetime.instant,
    this.bearer,
  }) : effects = List.unmodifiable(effects);

  final Trigger trigger;
  final Condition? condition;
  final List<Effect> effects;
  final Branch branch;
  final String skill;
  final RepeatLimit limit;
  final int uses, stackLimit;
  final Lifetime lifetime;
  final Selector? bearer;
  bool get bound => lifetime != Lifetime.instant;
  bool get granted => lifetime == Lifetime.granted;

  late final bool extended =
      bound ||
      bearer != null ||
      trigger.variable ||
      limit != RepeatLimit.none ||
      uses != 1 ||
      stackLimit != 24 ||
      effects.any((e) => e.extended) ||
      checks.any(
        (c) => c.test.index > Predicate.capacity.index || c.measure != null,
      );
  bool get advanced =>
      extended || branch != Branch.sequence || skill.isNotEmpty;

  Iterable<Check> get checks sync* {
    Iterable<Check> walk(Condition? c) sync* {
      if (c is Check) yield c;
      if (c is Group) {
        for (final item in c.children) {
          yield* walk(item);
        }
      }
    }

    yield* walk(condition);
  }

  Iterable<CardFilter> get filters sync* {
    if (bearer?.where case final f?) yield f;
    for (final e in effects) {
      yield* e.filters;
    }
    for (final c in checks) {
      if (c.measure?.where case final f?) yield f;
    }
  }

  Iterable<String> get dependencies sync* {
    for (final e in effects) {
      if (e.referencesCard && e.token != null) yield e.token!;
      yield* e.extra;
    }
    for (final f in filters) {
      if (f.id != null && !f.external) yield f.id!;
    }
  }

  Ability copyWith({
    Trigger? trigger,
    Iterable<Effect>? effects,
    Condition? condition,
    bool clearCondition = false,
    Branch? branch,
    String? skill,
    RepeatLimit? limit,
    int? uses,
    int? stackLimit,
    Lifetime? lifetime,
    Selector? bearer,
    bool clearBearer = false,
  }) => Ability(
    trigger ?? this.trigger,
    effects ?? this.effects,
    condition: clearCondition ? null : condition ?? this.condition,
    branch: branch ?? this.branch,
    skill: skill ?? this.skill,
    limit: limit ?? this.limit,
    uses: uses ?? this.uses,
    stackLimit: stackLimit ?? this.stackLimit,
    lifetime: lifetime ?? this.lifetime,
    bearer: clearBearer ? null : bearer ?? this.bearer,
  );

  factory Ability.fromJson(Json json) {
    // Older clients must reject an unfamiliar choice rather than silently
    // firing every alternative. Legacy abilities retain their exact bytes.
    final advanced = json['program'] ?? json['advanced'];
    final data = advanced == null ? json : asJson(advanced);
    if (['program', 'advanced', 'trigger'].where(json.containsKey).length !=
            1 ||
        json.containsKey('branch') ||
        json.containsKey('skill') ||
        json.containsKey('limit') ||
        json.containsKey('uses') ||
        json.containsKey('stackLimit') ||
        json.containsKey('lifetime') ||
        json.containsKey('bearer')) {
      throw const FormatException('Ambiguous ability');
    }
    final parsed = Ability(
      Trigger.values.byName(data['trigger'] as String),
      readList(json['effects'], Effect.fromJson),
      branch: enumOrNull(Branch.values, data['branch']) ?? Branch.sequence,
      skill: data['skill'] as String? ?? '',
      limit: enumOrNull(RepeatLimit.values, data['limit']) ?? RepeatLimit.none,
      uses: data['uses'] as int? ?? 1,
      stackLimit: data['stackLimit'] as int? ?? 24,
      lifetime:
          enumOrNull(Lifetime.values, data['lifetime']) ?? Lifetime.instant,
      bearer: _read(data['bearer'], Selector.fromJson),
      condition: json['condition'] == null
          ? null
          : Condition.fromJson(asJson(json['condition'])),
    );
    if (parsed.extended && !json.containsKey('program')) {
      throw const FormatException('Missing program header');
    }
    return parsed;
  }

  Json toJson() => {
    if (advanced)
      (extended ? 'program' : 'advanced'): {
        'trigger': trigger.name,
        'branch': branch.name,
        if (skill.isNotEmpty) 'skill': skill,
        if (limit != RepeatLimit.none) 'limit': limit.name,
        if (uses != 1) 'uses': uses,
        if (stackLimit != 24) 'stackLimit': stackLimit,
        if (bound) 'lifetime': lifetime.name,
        'bearer': ?bearer?.toJson(),
      }
    else
      'trigger': trigger.name,
    'condition': ?condition?.toJson(),
    'effects': effects.map((e) => e.toJson()).toList(),
  };
}
