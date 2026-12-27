import '../core/core.dart';
import 'deck.dart';
import 'edit.dart';

/// A seeded local draft. Each pick is a new round. Going back to a previous
/// round restores exactly its offers, without rerolling any of the choices.
final class Draft {
  Draft(this.rules, this.deck, int seed) : _rng = XorShift32(seed);
  final RuleBook rules;
  final Deck deck;
  final XorShift32 _rng;

  bool get complete => deck.inspect(rules).isEmpty;
  late final _deal = _rng.shuffle(_eligible());
  late final List<String> offers = List.unmodifiable(_deal.$1.take(3));

  Iterable<String> _eligible() sync* {
    if (deck.cards.length >= deckSize) return;
    final slots = <String, int>{};
    final available = rules.cards.values.where(
      (c) => c.collectible && !c.eliteOutside(deck.faction),
    );
    for (final c in available) {
      for (final nation
          in c.belongsTo(deck.faction) ? [deck.faction] : c.nations) {
        slots[nation] = (slots[nation] ?? 0) + c.copyLimit;
      }
    }
    final shortage = deckSize - (slots[deck.faction] ?? 0);
    if (shortage > allyLimit) return;
    final selected = deck.partners(rules);
    bool sufficient(String id) =>
        (selected == null || selected.contains(id)) &&
        (slots[id] ?? 0) >= shortage;
    if (selected != null && !selected.any(sufficient)) return;
    final needsAlly = shortage > 0;
    if (needsAlly &&
        !slots.entries.any(
          (e) => e.key != deck.faction && e.value >= shortage,
        )) {
      return;
    }
    for (final card in available) {
      // Prevent a small allied pool from leaving an impossible final round.
      if (!card.belongsTo(deck.faction) && !card.nations.any(sufficient)) {
        continue;
      }
      if (deck.additionIssue(rules, card.id) == null) yield card.id;
    }
  }

  Draft choose(int index) => Draft(
    rules,
    deck.copyWith(cards: [...deck.cards, offers[index]]),
    _deal.$2.state,
  );
}
