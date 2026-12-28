part of '../engine/engine.dart';

extension _Values on _Resolution {
  /// Resolve once at the beginning of this step. A sweep therefore uses
  /// the same number for all its victims, even after the first one dies.
  int measure(
    Formula formula,
    _Context ctx,
    int depth, [
    RuleInput fieldName = RuleInput.condition,
  ]) {
    budget.spend(depth);
    final side = formula.side == Allegiance.enemy ? ctx.side.other : ctx.side;
    final player = s.player(side);
    final self = ctx.self == null ? null : s.piece(ctx.self!.uid) ?? ctx.self;
    final source = ctx.source;
    final card = source == null ? ctx.played : rules[source.cardId];
    final target = ctx.chosen == null
        ? null
        : s.piece(ctx.chosen!) ?? ctx.selected;
    final metric = formula.metric;
    final field = s.pieces.where(
      (p) =>
          (formula.side == Allegiance.any || p.owner == side) &&
          (!ctx.order || !p.has(Trait.covert)) &&
          (metric == Metric.pieces || rules[p.cardId].kind.isUnit) &&
          fits(formula.where, rules[p.cardId], piece: p, self: self),
    );
    int count(List<String> pile) {
      if (formula.where == null) return pile.length;
      budget.spend(depth, 1 + pile.length ~/ 16);
      return pile.where((id) => fits(formula.where, rules[id])).length;
    }

    final n = switch (metric) {
      Metric.units || Metric.pieces => field.length,
      Metric.attackLead =>
        troops()
            .where((u) => !ctx.order || !u.has(Trait.covert))
            .fold<int>(
              0,
              (n, p) => n + (p.owner == ctx.side ? -p.attack : p.attack),
            ),
      Metric.attackSum => field.fold<int>(0, (n, p) => n + p.attack),
      Metric.healthSum => field.fold<int>(0, (n, p) => n + p.health),
      Metric.kinds => {
        for (final p in field) rules[p.cardId].kind,
        if (field.any((p) => countsAsTank(rules, p))) CardKind.tank,
      }.length,
      Metric.hqHealth => hq(side).health,
      Metric.capacity => player.capacity,
      // Only the publicly visible wallet is readable across the table.
      Metric.credits =>
        side == ctx.side ? balance(side).available : balance(side).visible,
      Metric.handSize => player.handSize,
      Metric.deckSize => count(player.deck),
      Metric.discardSize => count(player.discard),
      Metric.marks => player.marks(formula.key),
      Metric.casualties =>
        formula.side == Allegiance.any
            ? s.a.count('casualties') + s.b.count('casualties')
            : player.count('casualties'),
      Metric.lostSlots => player.count('lost'),
      Metric.sharedCapacity => min(s.a.capacity, s.b.capacity),
      Metric.turn => s.turn,
      Metric.selfAttack => self?.attack ?? 0,
      Metric.printedHealth => ctx.executing?.health ?? 0,
      Metric.selfHealth => self?.health ?? 0,
      Metric.selfResistance => self?.resistance ?? 0,
      Metric.selfMark => self?.mark('mod:${formula.key}') ?? 0,
      Metric.sourceAttack => source?.attack ?? card?.attack ?? 0,
      Metric.sourceHealth => source?.health ?? card?.health ?? 0,
      Metric.sourceOperation => card?.operation ?? 0,
      Metric.sourceCost => card?.cost ?? 0,
      Metric.targetAttack => target?.attack ?? 0,
      Metric.targetHealth => target?.health ?? 0,
      Metric.targetTotal => (target?.attack ?? 0) + (target?.health ?? 0),
      Metric.targetOperation =>
        target == null ? 0 : rules[target.cardId].operation,
      Metric.eventAmount => ctx.value,
      Metric.previousCount => ctx.previous.length,
    };
    final value = formula.evaluate(n);
    if (trace != null && ctx.executing != null && ctx.current != null) {
      record(
        ctx,
        ctx.current!,
        RuleStage.measured,
        formula: formula,
        field: fieldName,
        input: n,
        value: value,
      );
    }
    return value;
  }

  Effect? evaluate(Effect e, _Context ctx, int depth) {
    if (e.amountFrom == null && e.defenseFrom == null) return e;
    int amount = e.amountFrom == null
        ? e.amount
        : measure(e.amountFrom!, ctx, depth, RuleInput.amount);
    final defense = e.defenseFrom == null
        ? e.defense
        : measure(e.defenseFrom!, ctx, depth, RuleInput.defense);
    final maximum = switch (e.type) {
      EffectType.create ||
      EffectType.discard ||
      EffectType.seek ||
      EffectType.draw => handLimit,
      EffectType.shuffleIn => 39,
      EffectType.reinforce ||
      EffectType.duplicate ||
      EffectType.summon => 2 * laneSize,
      EffectType.skipTurn => 3,
      EffectType.capacity ||
      EffectType.filledCapacity ||
      EffectType.destroyCapacity ||
      EffectType.setCapacity ||
      EffectType.nextCredits ||
      EffectType.income ||
      EffectType.credits => creditLimit,
      EffectType.distribute => 99,
      _ => 999,
    };
    final signed = const {
      EffectType.buff,
      EffectType.credits,
      EffectType.mark,
      EffectType.pieceMark,
      EffectType.income,
      EffectType.nextCredits,
    }.contains(e.type);
    amount = amount.clamp(signed ? -maximum : 0, maximum);
    if (amount == 0 &&
        !const {
          EffectType.setAttack,
          EffectType.setCapacity,
          EffectType.setDefense,
          EffectType.setOperation,
          EffectType.buff,
        }.contains(e.type)) {
      return null;
    }
    return e.resolved(amount, defense);
  }
}
