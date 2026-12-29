import '../engine/codec.dart';
import '../tcte/nodes.dart';
import '../script/language.dart';
import 'types.dart';
import 'maneuver.dart';

/// There is deliberately no display name, artwork, or text in this model.
final class CardDef {
  CardDef({
    required this.id,
    required this.faction,
    required this.kind,
    this.exile = '',
    this.rarity = Rarity.standard,
    this.cost = 0,
    this.operation = 0,
    int attack = 0,
    this.health = 0,
    this.armor = 0,
    this.resistance = 0,
    this.script = '',
    Map<String, int> keywords = const {},
    this.token = false,
    this.maneuver,
    Iterable<Trait> traits = const [],
    Iterable<Ability> abilities = const [],
  }) : attack = kind == CardKind.headquarters ? 0 : attack,
       keywords = keywords.isEmpty ? const {} : Map.unmodifiable(keywords),
       traits = Set.unmodifiable(traits),
       abilities = List.unmodifiable(abilities);

  final String id, faction, exile;
  bool belongsTo(String nation) =>
      faction == nation || exile.isNotEmpty && exile == nation;
  Iterable<String> get nations => [faction, if (exile.isNotEmpty) exile];
  Iterable<Effect> get effects => abilities.expand((a) => a.effects);
  int get intel => effects
      .where((e) => e.type == EffectType.intel)
      .fold(0, (n, e) => n + e.amount);
  bool get promotes =>
      maneuver == Maneuver.yunnan ||
      effects.any((e) => e.type == EffectType.promote);
  bool get addsSlots =>
      const {
        Maneuver.incident,
        Maneuver.hurrah,
        Maneuver.production,
        Maneuver.distance,
      }.contains(maneuver) ||
      effects.any((e) => e.type.addsSlots);
  bool get destroysSlots =>
      const {
        Maneuver.feint,
        Maneuver.mines,
        Maneuver.martyr,
        Maneuver.solidarity,
      }.contains(maneuver) ||
      effects.any((e) => e.type == EffectType.destroyCapacity);
  bool get clearsBoard =>
      const {
        Maneuver.wuhan,
        Maneuver.martyr,
        Maneuver.bayonet,
        Maneuver.rail,
        Maneuver.azure,
        Maneuver.people,
        Maneuver.yellowRiver,
        Maneuver.wolf,
        Maneuver.wang,
        Maneuver.purge,
        Maneuver.flood,
        Maneuver.fireOnMe,
        Maneuver.inch,
        Maneuver.rise,
        Maneuver.untilEnd,
        Maneuver.blue,
        Maneuver.alliance,
        Maneuver.mines,
      }.contains(maneuver) ||
      effects.any(
        (e) =>
            e.selector.target == Target.allEnemies &&
            const {
              EffectType.damage,
              EffectType.barrage,
              EffectType.destroy,
              EffectType.recall,
              EffectType.retreat,
              EffectType.convert,
            }.contains(e.type),
      );
  final CardKind kind;
  final Rarity rarity;
  int get copyLimit => collectible ? rarity.copies : 0;
  // 主国可以担任别国的盟国，但只有自己的主国可以提供精英。
  bool eliteOutside(String main) =>
      collectible && rarity == Rarity.elite && faction != main;
  final int cost, operation, attack, health, armor, resistance;
  final String script;
  late final CardScript program = CardScript.compile(script);
  final Map<String, int> keywords;
  late final Map<String, int> keywordLevels = resistance == 0
      ? keywords
      : Map.unmodifiable({...keywords, ScriptKeyword.resistanceId: resistance});
  bool get programmable => script.isNotEmpty || keywords.isNotEmpty;
  CardDef withKeyword(String id, int level) {
    if (id == ScriptKeyword.resistanceId) {
      return copyWith(
        resistance: level,
        traits: {
          ...traits.where((t) => t != Trait.resistance),
          if (level > 0) Trait.resistance,
        },
      );
    }
    return copyWith(
      keywords: {...keywords, id: level}..removeWhere((k, v) => v == 0),
    );
  }

  bool get usesResistance =>
      resistance > 0 ||
      (maneuver?.usesResistance ?? false) ||
      traits.contains(Trait.resistance) ||
      program.keywords.contains(ScriptKeyword.resistanceId) ||
      abilities.any(
        (a) =>
            a.trigger == Trigger.resistance ||
            a.checks.any((c) => c.trait == Trait.resistance) ||
            a.filters.any(
              (f) =>
                  f.trait == Trait.resistance || f.without == Trait.resistance,
            ) ||
            a.effects.any(
              (e) =>
                  e.type == EffectType.triggerResistance ||
                  e.trait == Trait.resistance ||
                  e.selector.trait == Trait.resistance ||
                  e.adjust?.resistance != null ||
                  e.adjust?.grant == Trait.resistance ||
                  e.expressions.any((f) => f.metric == Metric.selfResistance),
            ),
      );
  final bool token;
  final Maneuver? maneuver;
  final Set<Trait> traits;
  final List<Ability> abilities;

  bool get neutral => token && faction == neutralFaction;
  static const neutralFaction = 'neutral';
  // Generated locally on both peers from the same immutable rule list.
  late final Map<String, Ability> options = Map.unmodifiable({
    for (final (i, a) in abilities.indexed)
      if (a.branch == Branch.choice) 'plan.$i': a,
  });

  late final Map<Passive, Effect> passives = Map.unmodifiable({
    for (final a in abilities)
      if (a.trigger == Trigger.passive)
        for (final e in a.effects)
          if (e.passive != null) e.passive!: e,
  });
  bool hasPassive(Passive effect) => passives.containsKey(effect);
  bool listens(Trigger event) =>
      abilities.any((a) => a.trigger == event) || program.handles(event.name);
  Iterable<String> get dependencies sync* {
    yield* program.cards;
    if (maneuver case final m?) yield* m.dependencies;
    for (final a in abilities) {
      yield* a.dependencies;
    }
  }

  Iterable<String> get referencedFactions sync* {
    for (final a in abilities) {
      for (final f in a.filters) {
        if (f.nation != null && f.nation != neutralFaction) yield f.nation!;
      }
    }
  }

  late final Effect? discovery = effects
      .where((e) => e.type == EffectType.discover)
      .firstOrNull;
  bool get choosesHand => abilities.any(
    (a) => a.trigger == Trigger.deploy && a.effects.any((e) => e.choosesHand),
  );

  bool get collectible => kind != CardKind.headquarters && !token;
  Iterable<Selector> get choices sync* {
    if (program.target case final selected?) yield selected;
    if (maneuver?.selector case final pick?) yield pick;
    for (final a in abilities) {
      if (a.bearer?.target == Target.manual) yield a.bearer!;
    }
    yield* abilities
        .where((a) => a.trigger == Trigger.deploy)
        .expand((a) => a.effects)
        .map((e) => e.selector)
        .where((s) => s.target == Target.manual);
  }

  CardDef copyWith({
    String? id,
    String? faction,
    String? exile,
    CardKind? kind,
    Rarity? rarity,
    int? cost,
    int? operation,
    int? attack,
    int? health,
    int? armor,
    int? resistance,
    String? script,
    Map<String, int>? keywords,
    bool? token,
    bool removeManeuver = false,
    Iterable<Trait>? traits,
    Iterable<Ability>? abilities,
  }) => CardDef(
    id: id ?? this.id,
    faction: faction ?? this.faction,
    exile: exile ?? this.exile,
    kind: kind ?? this.kind,
    rarity: rarity ?? this.rarity,
    cost: cost ?? this.cost,
    operation: operation ?? this.operation,
    attack: attack ?? this.attack,
    health: health ?? this.health,
    armor: armor ?? this.armor,
    resistance: resistance ?? this.resistance,
    script: script ?? this.script,
    keywords: keywords ?? this.keywords,
    token: token ?? this.token,
    maneuver: removeManeuver ? null : maneuver,
    traits: traits ?? this.traits,
    abilities: abilities ?? this.abilities,
  );

  factory CardDef.fromJson(Json j) => CardDef(
    id: j['id'] as String,
    faction: j['faction'] as String,
    exile: j['exile'] as String? ?? '',
    kind: CardKind.values.byName(j['kind'] as String),
    rarity: Rarity.values.byName(j['rarity'] as String? ?? 'standard'),
    cost: j['cost'] as int? ?? 0,
    operation: j['operation'] as int? ?? 0,
    attack: j['attack'] as int? ?? 0,
    health: j['health'] as int? ?? 0,
    armor: j['armor'] as int? ?? 0,
    resistance: j['resistance'] as int? ?? 0,
    script: j['script'] as String? ?? '',
    keywords: j.containsKey('keywords')
        ? asJson(j['keywords']).cast<String, int>()
        : const {},
    token: j['token'] as bool? ?? false,
    maneuver: enumOrNull(Maneuver.values, j['maneuver']),
    traits: strings(j['traits'] ?? []).map(Trait.values.byName),
    abilities: readList(j['abilities'] ?? [], Ability.fromJson),
  );

  Json toJson() => {
    'id': id,
    'faction': faction,
    if (exile.isNotEmpty) 'exile': exile,
    'kind': kind.name,
    if (collectible) 'rarity': rarity.name,
    'cost': cost,
    'operation': operation,
    'attack': attack,
    'health': health,
    'armor': armor,
    if (resistance != 0) 'resistance': resistance,
    if (script.isNotEmpty) 'script': script,
    if (keywords.isNotEmpty) 'keywords': keywords,
    'token': token,
    'maneuver': ?maneuver?.name,
    'traits': traits.map((t) => t.name).toList()..sort(),
    'abilities': abilities.map((a) => a.toJson()).toList(),
  };
}

final class Faction {
  const Faction(this.id, this.hq);
  const Faction.ally(this.id) : hq = '';
  final String id, hq;
  bool get allyOnly => hq.isEmpty;

  factory Faction.fromJson(Json j) {
    final id = j['id'] as String;
    if (j['allyOnly'] == true && j['hq'] == null) return Faction.ally(id);
    final hq = j['hq'] as String;
    if (hq.isEmpty || j['allyOnly'] == true) {
      throw const FormatException('Invalid nation role');
    }
    return Faction(id, hq);
  }
  Json toJson() => {'id': id, if (allyOnly) 'allyOnly': true else 'hq': hq};
}

typedef BoundScript = ({String keyword, int level, CardScript code});

final class RuleBook {
  RuleBook({
    required Iterable<CardDef> cards,
    required Iterable<Faction> factions,
    Iterable<ScriptKeyword> keywords = const [],
  }) : definitions = _byId(keywords, (k) => k.id),
       cards = _byId(cards, (card) => card.id),
       factions = _byId(factions, (faction) => faction.id);

  final Map<String, CardDef> cards;

  /// Legacy packs have no keyword table. Resolve their old numeric slot
  /// through the same definition API without changing their archive hashes.
  final Map<String, ScriptKeyword> definitions;
  late final Map<String, ScriptKeyword> keywords = Map.unmodifiable({
    if (!definitions.containsKey(ScriptKeyword.resistanceId) &&
        (cards.values.any((c) => c.usesResistance) ||
            definitions.values.any(
              (k) => k.program.keywords.contains(ScriptKeyword.resistanceId),
            )))
      ScriptKeyword.resistanceId: ScriptKeyword.resistance,
    ...definitions,
  });
  late final bool programmable =
      definitions.isNotEmpty || cards.values.any((c) => c.programmable);
  bool knownKeyword(String id) =>
      keywords.containsKey(id) || Trait.values.any((t) => t.name == id);
  Iterable<BoundScript> programs(
    CardDef card, {
    Map<String, int>? levels,
  }) sync* {
    final stacks = levels ?? card.keywordLevels;
    if (stacks.isNotEmpty) {
      for (final id in stacks.keys.toList()..sort()) {
        final keyword = keywords[id];
        if (keyword == null || keyword.source.isEmpty || stacks[id]! <= 0) {
          continue;
        }
        yield (keyword: id, level: stacks[id]!, code: keyword.program);
      }
    }
    if (card.script.isNotEmpty) {
      yield (keyword: '', level: 1, code: card.program);
    }
  }

  late final List<CardScript> _scripts = [
    for (final c in cards.values)
      if (c.script.isNotEmpty) c.program,
    for (final k in keywords.values) k.program,
  ];
  late final Set<String> scriptedEvents = {
    for (final code in _scripts)
      for (final h in code.handlers) h.event,
  };
  bool scripted(Trigger event) => scriptedEvents.contains(event.name);
  bool listens(CardDef card, Trigger event, Map<String, int> levels) =>
      card.listens(event) ||
      scripted(event) &&
          levels.keys.any(
            (id) => keywords[id]?.program.handles(event.name) ?? false,
          );
  final Map<String, Faction> factions;
  late final Set<Trigger> customEvents = {
    for (final t in Trigger.values)
      if (t.observer && scripted(t)) t,
    for (final c in cards.values)
      for (final a in c.abilities)
        if (a.trigger.observer) a.trigger,
  };
  late final Set<Passive> passiveKinds = {
    for (final c in cards.values) ...c.passives.keys,
  };
  late final bool needsHistory =
      _scripts.any(
        (s) => s.calls.contains('.losses') || s.calls.contains('.lostSlots'),
      ) ||
      cards.values.any(
        (card) => card.abilities.any(
          (a) =>
              a.effects.any(
                (e) =>
                    e.origin == CopySource.lastLoss ||
                    e.expressions.any(_historical),
              ) ||
              a.checks.any((c) => _historical(c.measure)),
        ),
      );
  static bool _historical(Formula? f) =>
      f?.metric == Metric.casualties || f?.metric == Metric.lostSlots;
  late final Map<String, (CardDef, Ability)> schedules = Map.unmodifiable({
    for (final c in cards.values)
      for (final (index, a) in c.abilities.indexed)
        if (a.bound) 'rule:${c.id}:$index': (c, a),
  });
  late final bool quickActions = cards.values.any(
    (c) => c.effects.any((e) => e.type == EffectType.quickAction),
  );
  late final bool limits = cards.values.any(
    (c) => c.abilities.any((a) => a.limit != RepeatLimit.none),
  );

  // A captured card with cooperation changes nation mid-turn. Track the
  // snapshot only if a card in play can actually enable salvage. Scanning
  // the entire catalogue at turn start would alter unrelated replay hashes.
  late final Set<String> salvageSources = _salvageSources();
  Set<String> _salvageSources() {
    final ids = <String>{};
    for (final c in cards.values) {
      if (c.traits.contains(Trait.salvage) ||
          c.effects.any(
            (e) =>
                e.type == EffectType.grant && e.trait == Trait.salvage ||
                e.adjust?.grant == Trait.salvage ||
                e.adjust?.second == Trait.salvage,
          )) {
        ids.add(c.id);
      }
    }
    if (ids.isEmpty) return const {};
    // Include chains of summons and conversions, even cyclic mod definitions.
    var previous = 0;
    do {
      previous = ids.length;
      for (final c in cards.values) {
        if (c.effects.any((e) => e.referencesCard && ids.contains(e.token))) {
          ids.add(c.id);
        }
      }
    } while (ids.length != previous);
    return Set.unmodifiable(ids);
  }

  Iterable<Faction> get mainFactions =>
      factions.values.where((f) => !f.allyOnly);

  Faction primary(String id) {
    final f = factions[id];
    if (f == null || f.allyOnly) {
      throw FormatException('Invalid main nation: $id');
    }
    return f;
  }

  // Runtime copies never enter the collectible catalogue or the rules hash.
  // ':' is excluded from mod identifiers. A second capture replaces the nation
  // on the original identity, so recapture never builds nested identifiers.
  final _copies = <String, CardDef>{};
  static String printId(String id) =>
      id.startsWith(':') ? id.substring(id.lastIndexOf(':') + 1) : id;

  CardDef salvage(String nation, String victim) =>
      this[':$nation:${printId(victim)}'];

  CardDef? resolve(String id) {
    if (!id.startsWith(':')) return cards[id];
    if (_copies[id] case final known?) return known;
    if (id.startsWith(':v:')) return _resolveVariant(id);
    final fields = id.split(':');
    if (fields.length != 3 ||
        !(factions.containsKey(fields[1]) ||
            fields[1] == CardDef.neutralFaction)) {
      return null;
    }
    final original = cards[fields[2]];
    if (original == null || !original.kind.isUnit) return null;
    return _copies[id] = original.copyWith(
      id: id,
      faction: fields[1],
      exile: '',
      token: true,
      cost: original.cost.clamp(0, 3),
      attack: 1,
      health: 1,
      traits: {...original.traits, Trait.captured},
    );
  }

  // Hand and deck modifiers travel with that single copy, even after a save
  // or a transfer. Encode absolute values so repeated changes stay bounded.
  CardDef variant(
    CardDef c, {
    int? cost,
    int? operation,
    int? attack,
    int? health,
    int? resistance,
    Set<Trait> grant = const {},
  }) {
    final values = [
      (cost ?? c.cost).clamp(0, 999),
      (operation ?? c.operation).clamp(0, 999),
      (attack ?? c.attack).clamp(0, 999),
      (health ?? c.health).clamp(c.kind.isUnit ? 1 : 0, 999),
      (resistance ?? c.resistance).clamp(0, 999),
      {...c.traits, ...grant}.fold<int>(0, (n, t) => n | (1 << t.index)),
    ];
    final id = ':v:${c.faction}:${values.join(".")}:${printId(c.id)}';
    return this[id];
  }

  CardDef? _resolveVariant(String id) {
    final f = id.split(':');
    if (f.length != 5 ||
        !factions.containsKey(f[2]) && f[2] != CardDef.neutralFaction) {
      return null;
    }
    final c = cards[f.last];
    if (c == null || c.kind == CardKind.headquarters) return null;
    final numbers = f[3].split('.').map((v) => int.tryParse(v) ?? -1).toList();
    if (numbers.length != 6 ||
        numbers.take(5).any((n) => n < 0 || n > 999) ||
        numbers.last < 0 ||
        numbers.last >= 1 << Trait.values.length ||
        c.kind.isUnit && numbers[3] < 1) {
      return null;
    }
    final traits = {
      for (final t in Trait.values)
        if (t != Trait.resistance && numbers.last & (1 << t.index) != 0) t,
      if (numbers[4] > 0) Trait.resistance,
    };
    final copy = c.copyWith(
      id: id,
      faction: f[2],
      token: c.token || traits.contains(Trait.captured),
      cost: numbers[0],
      operation: numbers[1],
      attack: numbers[2],
      health: numbers[3],
      resistance: numbers[4],
      armor: traits.contains(Trait.armor) && c.armor == 0 ? 1 : c.armor,
      traits: traits,
    );
    if (_copies.length < 4096) _copies[id] = copy;
    return copy;
  }

  CardDef operator [](String id) =>
      resolve(id) ?? (throw FormatException('Unknown card: $id'));

  static Map<String, T> _byId<T>(Iterable<T> values, String Function(T) id) {
    final result = <String, T>{};
    for (final value in values) {
      final key = id(value);
      if (result.containsKey(key)) throw FormatException('Duplicate ID: $key');
      result[key] = value;
    }
    return Map.unmodifiable(result);
  }

  factory RuleBook.fromJson(Json json) => RuleBook(
    cards: readList(json['cards'], CardDef.fromJson),
    factions: readList(json['factions'], Faction.fromJson),
    keywords: readList(json['keywords'] ?? [], ScriptKeyword.fromJson),
  );

  Json toJson() => {
    'factions': factions.values.map((e) => e.toJson()).toList(),
    if (definitions.isNotEmpty)
      'keywords': definitions.values.map((e) => e.toJson()).toList(),
    'cards': cards.values.map((e) => e.toJson()).toList(),
  };
}
