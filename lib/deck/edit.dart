import '../core/core.dart';
import 'deck.dart';

/// A draft may be incomplete. A single addition must still obey all per-card
/// and coalition limits. Saving always uses Deck.validate().
extension DeckEdit on Deck {
  DeckIssue? additionIssue(RuleBook rules, String id) {
    if (cards.length >= deckSize) return DeckIssue.size;
    if (rules.factions[faction]?.allyOnly != false) return DeckIssue.faction;
    final card = rules.cards[id];
    if (card == null) return DeckIssue.unknown;
    if (!card.collectible) return DeckIssue.forbidden;
    if (card.eliteOutside(faction)) return DeckIssue.allyElite;
    if ((counts[id] ?? 0) >= card.copyLimit) return DeckIssue.copies;
    if (!card.belongsTo(faction)) {
      final current = partners(rules);
      if (current != null && !card.nations.any(current.contains)) {
        return DeckIssue.allies;
      }
      if (alliedCount(rules) >= allyLimit) return DeckIssue.allyLimit;
    }
    return null;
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
