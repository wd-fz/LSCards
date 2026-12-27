import '../engine/codec.dart';
import '../tcte/nodes.dart';
import 'types.dart';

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
    this.attack = 0,
    this.health = 0,
    this.armor = 0,
    this.resistance = 0,
    this.token = false,
    Iterable<Trait> traits = const [],
    Iterable<Ability> abilities = const [],
  }) : traits = Set.unmodifiable(traits),
       abilities = List.unmodifiable(abilities);

  final String id, faction, exile;
  bool belongsTo(String nation) =>
      faction == nation || exile.isNotEmpty && exile == nation;
  Iterable<String> get nations => [faction, if (exile.isNotEmpty) exile];
  Iterable<Effect> get effects => abilities.expand((a) => a.effects);
  int get intel => effects
      .where((e) => e.type == EffectType.intel)
      .fold(0, (n, e) => n + e.amount);
  bool get promotes => effects.any((e) => e.type == EffectType.promote);
  bool get addsSlots => effects.any((e) => e.type.addsSlots);
  bool get destroysSlots =>
      effects.any((e) => e.type == EffectType.destroyCapacity);
  bool get clearsBoard => effects.any(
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
  final bool token;
  final Set<Trait> traits;
  final List<Ability> abilities;

  bool get neutral => token && faction == neutralFaction;
  static const neutralFaction = 'neutral';
  bool get choosesHand => abilities.any(
    (a) => a.trigger == Trigger.deploy && a.effects.any((e) => e.choosesHand),
  );

  bool get collectible => kind != CardKind.headquarters && !token;
  Iterable<Selector> get choices => abilities
      .where((a) => a.trigger == Trigger.deploy)
      .expand((a) => a.effects)
      .map((e) => e.selector)
      .where((s) => s.target == Target.manual);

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
    bool? token,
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
    token: token ?? this.token,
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
    token: j['token'] as bool? ?? false,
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
    'token': token,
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

final class RuleBook {
  RuleBook({
    required Iterable<CardDef> cards,
    required Iterable<Faction> factions,
  }) : cards = _byId(cards, (card) => card.id),
       factions = _byId(factions, (faction) => faction.id);

  final Map<String, CardDef> cards;
  final Map<String, Faction> factions;
  // A captured card with cooperation changes nation mid-turn. Track the
  // snapshot only if a card in play can actually enable salvage. Scanning
  // the entire catalogue at turn start would alter unrelated replay hashes.
  late final Set<String> salvageSources = _salvageSources();
  Set<String> _salvageSources() {
    final ids = <String>{};
    for (final c in cards.values) {
      if (c.traits.contains(Trait.salvage) ||
          c.effects.any(
            (e) => e.type == EffectType.grant && e.trait == Trait.salvage,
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
  );

  Json toJson() => {
    'factions': factions.values.map((e) => e.toJson()).toList(),
    'cards': cards.values.map((e) => e.toJson()).toList(),
  };
}
