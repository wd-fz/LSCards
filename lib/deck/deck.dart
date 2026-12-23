import '../core/core.dart';
import '../pack/share_code.dart';

const deckSize = 24;
const copyLimit = 3;
const allyLimit = 6;

enum DeckIssue {
  name,
  faction,
  size,
  unknown,
  forbidden,
  copies,
  allies,
  allyLimit,
}

final class Deck {
  Deck(this.name, this.faction, Iterable<String> cards)
    : cards = List.unmodifiable(cards);

  final String name, faction;
  final List<String> cards;
  Loadout get loadout => (faction: faction, cards: cards);

  Map<String, int> get counts {
    final result = <String, int>{};
    for (final id in cards) {
      result[id] = (result[id] ?? 0) + 1;
    }
    return result;
  }

  Set<DeckIssue> inspect(RuleBook rules) {
    final issues = <DeckIssue>{};
    if (name.trim().isEmpty || name.length > 36) issues.add(DeckIssue.name);
    if (!rules.factions.containsKey(faction)) issues.add(DeckIssue.faction);
    if (cards.length != deckSize) issues.add(DeckIssue.size);
    final allies = <String>{};
    var allied = 0;
    for (final entry in counts.entries) {
      final card = rules.cards[entry.key];
      if (card == null) {
        issues.add(DeckIssue.unknown);
        continue;
      }
      if (!card.collectible) issues.add(DeckIssue.forbidden);
      if (entry.value > copyLimit) issues.add(DeckIssue.copies);
      if (card.faction != faction) {
        allies.add(card.faction);
        allied += entry.value;
      }
    }
    if (allies.length > 1) issues.add(DeckIssue.allies);
    if (allied > allyLimit) issues.add(DeckIssue.allyLimit);
    return issues;
  }

  void validate(RuleBook rules) {
    final errors = inspect(rules);
    if (errors.isNotEmpty) {
      throw FormatException(
        'Invalid deck: ${errors.map((i) => i.name).join(', ')}',
      );
    }
  }

  Deck copyWith({String? name, String? faction, Iterable<String>? cards}) =>
      Deck(name ?? this.name, faction ?? this.faction, cards ?? this.cards);

  factory Deck.fromJson(Json j) =>
      Deck(j['name'] as String, j['faction'] as String, strings(j['cards']));
  Json toJson() => {'name': name, 'faction': faction, 'cards': cards};
  String get code => compressCode('LSD1', toJson());

  factory Deck.fromCode(String code, RuleBook rules) {
    try {
      final deck = Deck.fromJson(expandCode('LSD1', code));
      deck.validate(rules);
      return deck;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid deck');
    }
  }

  /// Deterministic starting list for any sufficiently large pack, favoring an
  /// early game but including expensive units and orders on the first pass.
  factory Deck.starter(RuleBook rules, String faction, String name) {
    final pool =
        rules.cards.values
            .where((card) => card.collectible && card.faction == faction)
            .toList()
          ..sort(
            (a, b) => a.cost != b.cost
                ? a.cost.compareTo(b.cost)
                : a.id.compareTo(b.id),
          );
    final result = <String>[];
    for (var copy = 0; copy < copyLimit; copy++) {
      for (final card in pool) {
        if (result.length == deckSize) break;
        result.add(card.id);
      }
    }
    // A smaller primary faction may still form a legal coalition.
    if (result.length < deckSize) {
      final ally = preferredAlly(rules, faction, result);
      final extras = rules.cards.values.where(
        (c) => c.collectible && c.faction == ally,
      );
      final count = (deckSize - result.length).clamp(0, allyLimit).toInt();
      result.addAll(
        [
          for (var i = 0; i < copyLimit; i++)
            for (final card in extras) card.id,
        ].take(count),
      );
    }
    return Deck(name, faction, result);
  }
}

/// Respect an existing coalition or prefer the faction with the largest
/// remaining card pool when automatically completing an undersized deck.
String? preferredAlly(RuleBook rules, String faction, Iterable<String> cards) {
  for (final id in cards) {
    final c = rules.cards[id];
    if (c != null && c.faction != faction) return c.faction;
  }
  final counts = <String, int>{};
  for (final c in rules.cards.values) {
    if (c.faction != faction && c.collectible) {
      counts[c.faction] = (counts[c.faction] ?? 0) + 1;
    }
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}
