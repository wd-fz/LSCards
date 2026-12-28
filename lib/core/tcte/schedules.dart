part of '../engine/engine.dart';

/// A saved effect is a bounded count keyed by card id and ability index.
/// Its implementation always comes from the validated, hashed rule book.
extension _Schedules on _Resolution {
  void bind(CardDef card, Ability a, _Context ctx) {
    final key =
        'rule:${RuleBook.printId(card.id)}:${card.abilities.indexOf(a)}';
    if (a.granted) {
      final selected = targets(
        a.bearer!,
        ctx,
      ).where((u) => rules[u.cardId].kind.isUnit).toList();
      if (trace != null) record(ctx, a, RuleStage.waiting, targets: selected);
      for (final unit in selected) {
        replace(unit.marked(key, min(a.stackLimit, unit.mark(key) + 1)));
      }
      return;
    }
    if (trace != null) record(ctx, a, RuleStage.waiting);
    track(ctx.side, key, min(a.stackLimit, s.player(ctx.side).count(key) + 1));
  }

  void expireRules() {
    if (rules.schedules.isEmpty) return;
    for (final side in Side.values) {
      final p = s.player(side);
      bool expires(String key) =>
          rules.schedules[key]?.$2.lifetime == Lifetime.turn;
      if (p.campaign.keys.any(expires)) {
        player(
          side,
          p.copyWith(
            campaign: {...p.campaign}..removeWhere((key, _) => expires(key)),
          ),
        );
      }
    }
  }

  void scheduled(
    Trigger? trigger,
    Side side,
    int depth, {
    Piece? source,
    Piece? bearer,
    CardDef? played,
    int value = 0,
  }) {
    if (trigger == null || finished || rules.schedules.isEmpty) return;
    final data = bearer?.marks ?? s.player(side).campaign;
    if (data.isEmpty) return;
    // A restored save may have canonicalized map order.
    final keys = data.keys.where(rules.schedules.containsKey).toList()..sort();
    for (final key in keys) {
      final (card, a) = rules.schedules[key]!;
      if (a.trigger != trigger || (bearer != null) != a.granted) continue;
      final count = a.lifetime == Lifetime.next ? 1 : data[key]!;
      for (var i = 0; i < count && !finished; i++) {
        budget.spend(depth);
        final ctx =
            _Context(
                side,
                played: played,
                source: source,
                self: bearer,
                order: bearer == null,
                orderCard: bearer == null ? card : null,
                value: value,
              )
              ..executing = card
              ..current = a;
        if (!passes(a.condition, ctx, depth + 1)) {
          if (trace != null) record(ctx, a, RuleStage.condition);
          continue;
        }
        // Consume one-shot effects before recursion, never after.
        if (a.lifetime == Lifetime.next) {
          final n = s.player(side).count(key);
          if (n <= 0) break;
          track(side, key, n - 1);
        }
        effects(a, ctx, depth + 1);
      }
    }
  }
}
