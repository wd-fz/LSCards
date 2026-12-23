import '../core/core.dart';
import 'deck.dart';

/// A draft may be incomplete. A single addition must still obey all per-card
/// and coalition limits. Saving always uses Deck.validate().
extension DeckEdit on Deck {
  DeckIssue? additionIssue(RuleBook rules, String id) {
    if (cards.length >= deckSize) return DeckIssue.size;
    final next = copyWith(cards: [...cards, id]);
    return next
        .inspect(rules)
        .where((e) => e != DeckIssue.size && e != DeckIssue.name)
        .firstOrNull;
  }

  int alliedCount(RuleBook rules) =>
      cards.where((id) => rules.cards[id]?.faction != faction).length;

  /// Make a low-cost, varied list without dropping any manually selected card.
  Deck fill(RuleBook rules) {
    var result = this;
    final pool = rules.cards.values.where((card) => card.collectible).toList()
      ..sort(
        (a, b) =>
            a.cost != b.cost ? a.cost.compareTo(b.cost) : a.id.compareTo(b.id),
      );
    final ally = preferredAlly(rules, faction, cards);
    for (final main in [true, false]) {
      final sorted = pool.where((c) => c.faction == (main ? faction : ally));
      for (var i = 0; i < copyLimit; i++) {
        for (final c in sorted) {
          if (result.cards.length >= deckSize) return result;
          if (result.additionIssue(rules, c.id) == null) {
            result = result.copyWith(cards: [...result.cards, c.id]);
          }
        }
      }
    }
    return result;
  }

  List<int> curve(RuleBook rules) {
    final result = List<int>.filled(7, 0);
    for (final id in cards) {
      final c = rules.cards[id];
      if (c != null) result[c.cost.clamp(0, 6)]++;
    }
    return result;
  }
}
