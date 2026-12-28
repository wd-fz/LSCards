part of 'linter.dart';

/// Validate mod programs at the same trust boundary as imported packs and
/// network rule sets. A malformed program never enters the interpreter.
final class _ProgramLint {
  _ProgramLint(this.card, this.rules, this.error, this.warn);
  final CardDef card;
  final RuleBook rules;
  final void Function(String) error, warn;
  final _seen = <Passive>{};
  bool get unit => card.kind.isUnit;
  bool get piece => unit || card.kind == CardKind.headquarters;
  bool get manual => card.choices.isNotEmpty;

  void filter(CardFilter? f, {bool board = false, bool self = false}) {
    if (f == null) return;
    if (f.external &&
        (f.id == null || !CardLinter.identifier.hasMatch(f.id!))) {
      error('program.filter');
    }
    if (f.id != null && !f.external && !rules.cards.containsKey(f.id)) {
      error('token.missing');
    }
    if (f.nation != null &&
        f.nation != CardDef.neutralFaction &&
        !rules.factions.containsKey(f.nation)) {
      error('faction.missing');
    }
    if (f.skill != null && !CardLinter.validLabel(f.skill!)) {
      error('advanced.name');
    }
    if ([
          f.minAttack,
          f.minHealth,
          f.minPrintedHealth,
          f.maxHealth,
          f.maxOperation,
          f.minTraits,
          f.maxAttack,
          f.minCost,
          f.maxCost,
          f.minOperation,
          f.maxTraits,
        ].any((n) => n != null && (n < 0 || n > 99)) ||
        (f.minHealth ?? 0) > (f.maxHealth ?? 99) ||
        (f.minOperation ?? 0) > (f.maxOperation ?? 99) ||
        (f.minTraits ?? 0) > (f.maxTraits ?? 99) ||
        (f.minAttack ?? 0) > (f.maxAttack ?? 99) ||
        (f.minCost ?? 0) > (f.maxCost ?? 99) ||
        f.trait != null && f.trait == f.without ||
        (f.sameName || f.other) && !self ||
        !board && f.lane != null ||
        board && (f.kind == CardKind.counter || f.kind == CardKind.order) ||
        f.kind != null &&
            (f.family == Family.unit && !f.kind!.isUnit ||
                f.family == Family.air && !f.kind!.isAir ||
                f.family == Family.land && (!f.kind!.isUnit || f.kind!.isAir) ||
                f.family == Family.nonCounter && f.kind == CardKind.counter)) {
      error('program.filter');
    }
  }

  void formula(Formula f, Ability a, {bool previous = false}) {
    final m = f.metric;
    if (f.divisor < 1 ||
        f.divisor > 99 ||
        f.factor.abs() > 99 ||
        f.factor == 0 ||
        f.offset.abs() > 999 ||
        f.cap < 1 ||
        f.cap > 999 ||
        m.usesKey != f.key.isNotEmpty ||
        f.side != Allegiance.ally && !m.usesSide ||
        f.side == Allegiance.any && !m.field && m != Metric.casualties ||
        f.where != null && !m.filterable) {
      error('program.formula');
    }
    if (m.usesKey && !CardLinter.validLabel(f.key)) error('advanced.name');
    if (m.self && !piece && !a.granted ||
        m.target &&
            !(a.trigger == Trigger.deploy && manual ||
                a.trigger == Trigger.beforeAttack ||
                a.trigger == Trigger.afterAttack) ||
        m == Metric.previousCount && !previous) {
      error('program.context');
    }
    filter(f.where, board: m.field, self: m.field && piece);
  }

  void ability(Ability a) {
    if (a.limit == RepeatLimit.shared && !CardLinter.validLabel(a.skill)) {
      error('advanced.name');
    }
    if (a.uses < 1 ||
        a.uses > 24 ||
        a.limit == RepeatLimit.none && a.uses != 1 ||
        a.limit == RepeatLimit.perUnit && !piece ||
        a.limit != RepeatLimit.none &&
            (a.trigger == Trigger.passive || a.branch != Branch.sequence)) {
      error('program.limit');
    }
    if (a.stackLimit < 1 ||
        a.stackLimit > 24 ||
        !a.bound && a.stackLimit != 24 ||
        a.bound &&
            (a.branch != Branch.sequence || a.limit != RepeatLimit.none) ||
        a.granted != (a.bearer != null) ||
        a.granted &&
            (a.bearer!.includeHq ||
                !const {
                  Target.previous,
                  Target.all,
                  Target.allEnemies,
                  Target.allAllies,
                  Target.randomAlly,
                  Target.randomEnemy,
                  Target.manual,
                }.contains(a.bearer!.target))) {
      error('program.lifetime');
    }
    if (a.bearer case final recipient?) {
      // A bearer is selected when an order is played. Formula amounts and
      // effect-only modifiers must not bypass validation through this path.
      if (recipient.allowEmpty ||
          recipient.radius != 0 ||
          recipient.hasRange ||
          recipient.kind != null && !recipient.kind!.isUnit ||
          (recipient.maxAttack ?? 0) < 0 ||
          (recipient.maxAttack ?? 0) > 99) {
        error('program.lifetime');
      }
      if (recipient.target == Target.previous &&
          !card.abilities
              .takeWhile((earlier) => !identical(earlier, a))
              .any(
                (earlier) =>
                    earlier.trigger == Trigger.deploy && !earlier.bound,
              )) {
        error('program.context');
      }
      filter(recipient.where, board: true);
    }
    if (a.trigger == Trigger.beforeHqHurt &&
        (a.effects.length != 1 ||
            a.effects.single.type != EffectType.redirect)) {
      error('program.redirect');
    }
    if (a.trigger == Trigger.passive &&
        (a.condition != null || a.branch != Branch.sequence)) {
      error('program.passive');
    }
    for (final c in a.checks) {
      if ((c.test == Predicate.nation || c.test == Predicate.targetNation) &&
          (!CardLinter.identifier.hasMatch(c.key) ||
              c.side == Allegiance.any)) {
        error('faction.missing');
      }
      if (c.test == Predicate.targetNation && !manual) error('program.context');
      if (c.test == Predicate.selfTrait && !piece && !a.granted) {
        error('program.context');
      }
      if ((c.test == Predicate.selfTrait || c.test == Predicate.cardTrait) &&
          c.trait == null) {
        error('trait.missing');
      }
      if ((c.test == Predicate.measure) != (c.measure != null)) {
        error('program.formula');
      }
      if (c.measure != null) formula(c.measure!, a);
    }
  }

  void effect(Ability a, Effect e, int index) {
    final t = e.type;
    final sel = e.selector;
    final manual = sel.target == Target.manual;
    final previous = index > 0;
    if (sel.hasRange && !sel.target.supportsRange ||
        sel.skip < 0 ||
        sel.skip > 20 ||
        sel.take < 0 ||
        sel.take > 20 ||
        sel.takeFrom != null && sel.take != 0 ||
        sel.union && !previous ||
        (sel.target == Target.matching || e.origin == CopySource.chosen) &&
            (!this.manual || a.trigger != Trigger.deploy) ||
        t == EffectType.adjustUnit && e.adjust == null ||
        e.farewell != Farewell.none && t != EffectType.redeploy) {
      error('program.context');
    }
    if (t == EffectType.redeploy && rules.cards[e.token]?.kind.isUnit != true) {
      error('token.missing');
    }
    if (e.extra.isNotEmpty &&
        (!(t == EffectType.create || t == EffectType.shuffleIn) ||
            e.origin != CopySource.specified ||
            e.extra.length > 15 ||
            e.extra.any(
              (id) =>
                  !rules.cards.containsKey(id) ||
                  rules[id].kind == CardKind.headquarters,
            ))) {
      error('program.pool');
    }
    if (t == EffectType.discover &&
        (card.choosesHand ||
            card.options.isNotEmpty ||
            card.maneuver != null ||
            card.kind != CardKind.order ||
            a.trigger != Trigger.deploy ||
            a.branch != Branch.sequence ||
            card.effects.where((e) => e.type == EffectType.discover).length !=
                1 ||
            e.amount < 1 ||
            e.amount > 6 ||
            e.key.isNotEmpty && !CardLinter.validLabel(e.key))) {
      error('program.discover');
    }
    if (e.traits.isNotEmpty &&
        (t != EffectType.modifyCards && t != EffectType.randomReward ||
            e.traits.length > 16 ||
            e.traits.any(
              (t) =>
                  t.runtimeOnly ||
                  t == Trait.cooperation ||
                  t == Trait.resistance,
            ))) {
      error('program.pool');
    }
    if (t == EffectType.randomReward &&
            (e.amount < 0 || e.defense < 0 || e.traits.isEmpty) ||
        t == EffectType.scaleOperation && e.defense < 0 ||
        t == EffectType.quickAction &&
            (e.amount < 0 || e.amount > creditLimit)) {
      error('value.range');
    }
    if (t == EffectType.redirect && a.trigger != Trigger.beforeHqHurt) {
      error('program.redirect');
    }
    if ((t == EffectType.passive) != (a.trigger == Trigger.passive) ||
        (t == EffectType.passive) != (e.passive != null)) {
      error('program.passive');
    }
    if (e.passive case final p?) {
      if (!_seen.add(p) ||
          !piece && !p.hand ||
          card.kind == CardKind.headquarters && p.hand ||
          !unit && (p == Passive.deployOnDraw || p == Passive.autoDeploy) ||
          p.hasAmount && e.amount < 1 ||
          p == Passive.holdUntil && e.amount > handLimit ||
          p == Passive.research && card.kind != CardKind.order ||
          p == Passive.autoDeploy && e.amount >= laneSize * 2 ||
          p == Passive.combatBonus && e.defense != 0 && e.defense < e.amount ||
          p == Passive.discount &&
              (e.defense < 0 || e.defense >= laneSize * 2) ||
          sel.target != Target.self ||
          sel.extended) {
        error('program.passive');
      }
    }
    if (t.usesKey && t != EffectType.mark && !CardLinter.validLabel(e.key)) {
      error('advanced.name');
    }
    if ((e.amountFrom != null && !t.hasFormula) ||
        (e.defenseFrom != null && t != EffectType.buff) ||
        e.repeat != null &&
            (t == EffectType.passive ||
                t == EffectType.cancel ||
                t == EffectType.intel ||
                t == EffectType.link ||
                t == EffectType.convert)) {
      error('program.formula');
    }
    for (final f in e.expressions) {
      formula(f, a, previous: previous);
    }
    if (e.match != null && !t.matchesCards && e.passive?.filtered != true) {
      error('program.filter');
    }
    filter(
      e.match,
      board: t == EffectType.passive,
      self: t == EffectType.passive && e.passive?.hand == false,
    );
    filter(sel.where, board: true, self: piece && !manual);
    if (sel.target == Target.previous && !previous ||
        sel.radius < 0 ||
        sel.radius >= laneSize ||
        sel.radius != 0 &&
            (!manual || t.singleTarget || t == EffectType.link) ||
        sel.allowEmpty && (!manual || !unit) ||
        t == EffectType.fight &&
            (!unit ||
                a.trigger == Trigger.death ||
                a.trigger == Trigger.recalled) ||
        t == EffectType.remember && (!unit || a.trigger == Trigger.death) ||
        t == EffectType.eraseRemembered && !unit ||
        t.singleTarget &&
            !const {
              Target.manual,
              Target.source,
              Target.randomAlly,
              Target.randomEnemy,
              Target.enemyHq,
              Target.ownHq,
            }.contains(sel.target)) {
      error('program.context');
    }
    if (e.origin != CopySource.specified && !t.copyOrigin ||
        e.origin != CopySource.specified && e.token != null ||
        e.zone != Zone.hand &&
            t != EffectType.modifyCards &&
            !(t == EffectType.discard && e.zone == Zone.deck) ||
        e.destination != Destination.support && !t.deploys ||
        t == EffectType.modifyCards && e.adjust == null ||
        e.adjust != null && !t.adjustable) {
      error('program.copy');
    }
    if (t.copyOrigin) {
      final copy = e.origin == CopySource.self ? card : rules.cards[e.token];
      if (e.origin != CopySource.lastLoss &&
          e.origin != CopySource.chosen &&
          (copy == null ||
              copy.kind == CardKind.headquarters ||
              t == EffectType.reinforce && !copy.kind.isUnit)) {
        error('token.missing');
      }
      if (t == EffectType.reinforce &&
          copy?.id == card.id &&
          a.trigger == Trigger.deploy) {
        warn('token.recursion');
      }
    }
    if (e.adjust case final mod?) {
      final changes = [
        mod.cost,
        mod.operation,
        mod.attack,
        mod.health,
        mod.resistance,
      ].whereType<int>();
      if (changes.isEmpty && mod.grant == null && mod.second == null ||
          changes.any((n) => n.abs() > 99 || mod.absolute && n < 0) ||
          mod.absolute && mod.health == 0 ||
          t == EffectType.adjustUnit &&
              (mod.grant != null ||
                  mod.second != null ||
                  mod.resistance != null) ||
          mod.second != null && mod.second == mod.grant ||
          [mod.grant, mod.second].any(
            (t) =>
                t == Trait.captured ||
                t == Trait.cooperation ||
                t == Trait.resistance,
          )) {
        error('program.copy');
      }
    }
    if (t.extended && t.hasFormula) {
      final (low, high) = switch (t) {
        EffectType.seek || EffectType.discard => (1, handLimit),
        EffectType.shuffleIn => (1, 39),
        EffectType.duplicate || EffectType.reinforce => (1, laneSize * 2),
        EffectType.setCapacity || EffectType.setOperation => (0, creditLimit),
        EffectType.nextCredits ||
        EffectType.income => (-creditLimit, creditLimit),
        EffectType.setAttack || EffectType.setDefense => (0, 99),
        EffectType.orderDiscount => (1, creditLimit),
        EffectType.skipTurn => (1, 3),
        EffectType.pieceMark => (-99, 99),
        _ => (1, 99),
      };
      if (e.amount < low || e.amount > high) error('value.range');
    }
  }
}
