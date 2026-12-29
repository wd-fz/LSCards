import '../core/core.dart';

/// Names in these scopes can be spelled alike without sharing state.
enum RuleName { skill, counter, unit, memory, offer }

final class RuleUsage {
  RuleUsage(this.name);
  final String name;
  final writers = <String>{};
  final readers = <String>{};
}

/// Built on demand when a designer opens the picker. Cover filters and
/// nested expressions as well as the fields visible in a collapsed ability.
List<RuleUsage> ruleNames(RuleBook book, RuleName kind, {CardDef? draft}) {
  final index = <String, RuleUsage>{};
  final cards = {...book.cards};
  if (draft != null) cards[draft.id] = draft;
  for (final card in cards.values) {
    void add(RuleName scope, String? text, {bool read = false}) {
      if (scope != kind || text == null || text.isEmpty) return;
      final usage = index.putIfAbsent(text, () => RuleUsage(text));
      (read ? usage.readers : usage.writers).add(card.id);
    }

    void formula(Formula? f) {
      if (f == null) return;
      if (f.metric == Metric.marks) add(RuleName.counter, f.key, read: true);
      if (f.metric == Metric.selfMark) add(RuleName.unit, f.key, read: true);
    }

    for (final a in card.abilities) {
      add(RuleName.skill, a.skill);
      if (a.limit == RepeatLimit.shared) {
        add(RuleName.skill, a.skill, read: true);
      }
      for (final filter in a.filters) {
        add(RuleName.skill, filter.skill, read: true);
      }
      for (final check in a.checks) {
        if (check.test == Predicate.marks) {
          add(RuleName.counter, check.key, read: true);
        }
        if (check.test == Predicate.namedUnits) {
          add(RuleName.skill, check.key, read: true);
        }
        formula(check.measure);
      }
      for (final e in a.effects) {
        switch (e.type) {
          case EffectType.mark:
            add(RuleName.counter, e.key);
          case EffectType.pieceMark:
            add(RuleName.unit, e.key);
          case EffectType.remember:
            add(RuleName.memory, e.key);
          case EffectType.eraseRemembered:
            add(RuleName.memory, e.key, read: true);
          case EffectType.discover:
            add(RuleName.offer, e.key);
          default:
            break;
        }
        for (final f in e.expressions) {
          formula(f);
        }
      }
    }
  }
  return index.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}
