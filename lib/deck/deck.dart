import '../core/core.dart';
import '../pack/share_code.dart';

/// Headquarters come from the main nation and never enter the draw pile.
const deckSize = 39;
const allyLimit = 12;

enum DeckIssue {
  name,
  faction,
  size,
  unknown,
  forbidden,
  copies,
  allies,
  allyLimit,
  allyElite,
}

final class InvalidDeck extends FormatException {
  InvalidDeck(Set<DeckIssue> problems)
    : issues = Set.unmodifiable(problems),
      super('Invalid deck: ${problems.map((i) => i.name).join(', ')}');

  final Set<DeckIssue> issues;
}

final class Deck {
  Deck(this.name, this.faction, Iterable<String> cards, {this.ally})
    : cards = List.unmodifiable(cards);

  final String name, faction;

  /// Optional explicit choice. A first allied pick can also choose it implicitly.
  final String? ally;
  final List<String> cards;
  Loadout get loadout => (faction: faction, cards: cards);
  late final Map<String, int> counts = _count();

  Map<String, int> _count() {
    final result = <String, int>{};
    for (final id in cards) {
      result[id] = (result[id] ?? 0) + 1;
    }
    return Map.unmodifiable(result);
  }

  // A card available to the main nation never spends a coalition slot.
  // Otherwise all foreign cards must have at least one common ally. Taking
  // the intersection makes the result independent of pick and import order.
  Set<String>? partners(RuleBook rules) {
    Set<String>? pool = ally == null ? null : {ally!};
    for (final id in counts.keys) {
      final card = rules.cards[id];
      if (card == null || card.belongsTo(faction)) continue;
      pool = pool == null
          ? card.nations.toSet()
          : pool.intersection(card.nations.toSet());
      if (pool.isEmpty) return pool;
    }
    return pool;
  }

  String? partner(RuleBook rules) => ally ?? partners(rules)?.firstOrNull;

  int alliedCount(RuleBook rules) =>
      cards.where((id) => rules.cards[id]?.belongsTo(faction) != true).length;

  Set<DeckIssue> inspect(RuleBook rules) {
    final issues = <DeckIssue>{};
    if (name.trim().isEmpty || name.length > 36) issues.add(DeckIssue.name);
    if (rules.factions[faction]?.allyOnly != false) {
      issues.add(DeckIssue.faction);
    }
    // Surface a borrowed elite even while a user is repairing an old list.
    if (cards.any((id) => rules.cards[id]?.eliteOutside(faction) == true)) {
      issues.add(DeckIssue.allyElite);
    }
    if (cards.length != deckSize) issues.add(DeckIssue.size);
    final allies = partners(rules);
    var allied = 0;
    for (final entry in counts.entries) {
      final card = rules.cards[entry.key];
      if (card == null) {
        issues.add(DeckIssue.unknown);
        continue;
      }
      if (!card.collectible) {
        issues.add(DeckIssue.forbidden);
      } else if (entry.value > card.copyLimit) {
        issues.add(DeckIssue.copies);
      }
      if (!card.belongsTo(faction)) {
        allied += entry.value;
      }
    }
    if (allies != null &&
        (allies.isEmpty ||
            allies.contains(faction) ||
            !allies.every(rules.factions.containsKey))) {
      issues.add(DeckIssue.allies);
    }
    if (allied > allyLimit) issues.add(DeckIssue.allyLimit);
    return issues;
  }

  void validate(RuleBook rules) {
    final errors = inspect(rules);
    if (errors.isNotEmpty) throw InvalidDeck(errors);
  }

  Deck copyWith({String? name, String? faction, Iterable<String>? cards}) =>
      Deck(
        name ?? this.name,
        faction ?? this.faction,
        cards ?? this.cards,
        ally: faction != null && faction == ally ? null : ally,
      );

  factory Deck.fromJson(Json j) => Deck(
    j['name'] as String,
    j['faction'] as String,
    strings(j['cards']),
    ally: j['ally'] as String?,
  );
  Json toJson() => {
    'name': name,
    'faction': faction,
    if (ally != null) 'ally': ally,
    'cards': cards,
  };
  String get code => compressCode('LSD1', toJson());

  factory Deck.fromCode(String code, RuleBook rules) {
    try {
      final deck = Deck.fromJson(expandCode('LSD1', code)).upgrade(rules);
      deck.validate(rules);
      return deck;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid deck');
    }
  }

  /// Only recognize valid first-edition lists. Keep every original selection
  /// and leave incompatible lists intact for repair in the library.
  Deck upgrade(RuleBook rules) {
    if (cards.length != 24 ||
        ally != null ||
        counts.values.any((v) => v > 3) ||
        alliedCount(rules) > 6 ||
        inspect(rules).any((i) => i != DeckIssue.size)) {
      return this;
    }
    final grown = fill(rules);
    return grown.cards.length == deckSize ? grown : this;
  }

  factory Deck.starter(RuleBook rules, String faction, String name) =>
      Deck(name, faction, const []).fill(rules);

  /// Prefer distinct cards at each pass, and only a single eligible ally.
  /// Explicit allies receive up to 12 slots. Existing picks never get dropped.
  Deck fill(RuleBook rules) {
    if (cards.length >= deckSize ||
        rules.factions[faction]?.allyOnly != false) {
      return this;
    }
    final pool =
        rules.cards.values
            .where((c) => c.collectible && !c.eliteOutside(faction))
            .toList()
          ..sort(
            (a, b) => a.cost != b.cost
                ? a.cost.compareTo(b.cost)
                : a.id.compareTo(b.id),
          );
    final chosen = partner(rules);
    final maxByNation = <String, int>{};
    for (final card in pool) {
      if (card.belongsTo(faction)) continue;
      for (final nation in card.nations) {
        maxByNation[nation] = (maxByNation[nation] ?? 0) + card.copyLimit;
      }
    }
    final other =
        chosen ??
        (maxByNation.isEmpty
            ? null
            : maxByNation.entries
                  .reduce((a, b) => a.value >= b.value ? a : b)
                  .key);
    final result = cards.toList();
    final used = {...counts};
    var allies = alliedCount(rules);
    void put(String? nation) {
      if (nation == null) return;
      final candidates = _curve(
        pool
            .where(
              (c) =>
                  c.belongsTo(nation) &&
                  (nation == faction || !c.belongsTo(faction)),
            )
            .toList(),
        nation == faction ? deckSize : allyLimit,
      );
      for (var copy = 1; copy <= Rarity.standard.copies; copy++) {
        for (final c in candidates) {
          if (result.length >= deckSize ||
              (nation != faction && allies >= allyLimit)) {
            return;
          }
          if (copy > c.copyLimit || (used[c.id] ?? 0) >= copy) continue;
          result.add(c.id);
          used[c.id] = copy;
          if (nation != faction) allies++;
        }
      }
    }

    if (chosen != null) put(other);
    put(faction);
    if (chosen == null) put(other);
    return copyWith(cards: result);
  }
}

// 大牌池仅按费用取前 39 张可能全是低费牌。分段取样保留中后期单位，
// 再按原顺序补缺，已有选牌、同名上限和盟国限制仍由 fill 统一处理。
List<CardDef> _curve(List<CardDef> sorted, int slots) {
  if (sorted.length <= deckSize ||
      sorted.length < 2 * deckSize && sorted[deckSize - 1].cost > 2) {
    return sorted;
  }
  final picked = <CardDef>{};
  void sample(bool units, int count) {
    final pool = sorted.where((c) => c.kind.isUnit == units).toList();
    for (var i = 0; i < count && i < pool.length; i++) {
      picked.add(pool[i * pool.length ~/ count]);
    }
  }

  final units = slots * 3 ~/ 5;
  sample(true, units);
  sample(false, slots - units);
  return [...picked, ...sorted.where((c) => !picked.contains(c))];
}
