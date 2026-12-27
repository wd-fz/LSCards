import '../engine/codec.dart';
import '../tcte/nodes.dart';
import 'types.dart';

/// There is deliberately no display name, artwork, or text in this model.
final class CardDef {
  CardDef({
    required this.id,
    required this.faction,
    required this.kind,
    this.rarity = Rarity.standard,
    this.cost = 0,
    this.operation = 0,
    this.attack = 0,
    this.health = 0,
    this.armor = 0,
    this.token = false,
    Iterable<Trait> traits = const [],
    Iterable<Ability> abilities = const [],
  }) : traits = Set.unmodifiable(traits),
       abilities = List.unmodifiable(abilities);

  final String id, faction;
  final CardKind kind;
  final Rarity rarity;
  int get copyLimit => collectible ? rarity.copies : 0;
  // 主国可以担任别国的盟国，但只有自己的主国可以提供精英。
  bool eliteOutside(String main) =>
      collectible && rarity == Rarity.elite && faction != main;
  final int cost, operation, attack, health, armor;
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
    CardKind? kind,
    Rarity? rarity,
    int? cost,
    int? operation,
    int? attack,
    int? health,
    int? armor,
    bool? token,
    Iterable<Trait>? traits,
    Iterable<Ability>? abilities,
  }) => CardDef(
    id: id ?? this.id,
    faction: faction ?? this.faction,
    kind: kind ?? this.kind,
    rarity: rarity ?? this.rarity,
    cost: cost ?? this.cost,
    operation: operation ?? this.operation,
    attack: attack ?? this.attack,
    health: health ?? this.health,
    armor: armor ?? this.armor,
    token: token ?? this.token,
    traits: traits ?? this.traits,
    abilities: abilities ?? this.abilities,
  );

  factory CardDef.fromJson(Json j) => CardDef(
    id: j['id'] as String,
    faction: j['faction'] as String,
    kind: CardKind.values.byName(j['kind'] as String),
    rarity: Rarity.values.byName(j['rarity'] as String? ?? 'standard'),
    cost: j['cost'] as int? ?? 0,
    operation: j['operation'] as int? ?? 0,
    attack: j['attack'] as int? ?? 0,
    health: j['health'] as int? ?? 0,
    armor: j['armor'] as int? ?? 0,
    token: j['token'] as bool? ?? false,
    traits: strings(j['traits'] ?? []).map(Trait.values.byName),
    abilities: readList(j['abilities'] ?? [], Ability.fromJson),
  );

  Json toJson() => {
    'id': id,
    'faction': faction,
    'kind': kind.name,
    if (collectible) 'rarity': rarity.name,
    'cost': cost,
    'operation': operation,
    'attack': attack,
    'health': health,
    'armor': armor,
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

  Iterable<Faction> get mainFactions =>
      factions.values.where((f) => !f.allyOnly);

  Faction primary(String id) {
    final f = factions[id];
    if (f == null || f.allyOnly) {
      throw FormatException('Invalid main nation: $id');
    }
    return f;
  }

  CardDef operator [](String id) =>
      cards[id] ?? (throw FormatException('Unknown card: $id'));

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
