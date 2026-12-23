import '../engine/codec.dart';
import '../tcte/nodes.dart';
import 'types.dart';

/// There is deliberately no display name, artwork, or text in this model.
final class CardDef {
  CardDef({
    required this.id,
    required this.faction,
    required this.kind,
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
  final int cost, operation, attack, health, armor;
  final bool token;
  final Set<Trait> traits;
  final List<Ability> abilities;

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
  final String id, hq;
  factory Faction.fromJson(Json j) =>
      Faction(j['id'] as String, j['hq'] as String);
  Json toJson() => {'id': id, 'hq': hq};
}

final class RuleBook {
  RuleBook({
    required Iterable<CardDef> cards,
    required Iterable<Faction> factions,
  }) : cards = _byId(cards, (card) => card.id),
       factions = _byId(factions, (faction) => faction.id);

  final Map<String, CardDef> cards;
  final Map<String, Faction> factions;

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
