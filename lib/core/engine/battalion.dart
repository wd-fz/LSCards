part of 'engine.dart';

extension _Battalion on _Resolution {
  void battalion(Maneuver rule, Trigger trigger, _Context ctx, int depth) {
    final unit = ctx.self!;
    final side = unit.owner;
    final enemy = side.other;
    final card = rules[unit.cardId];
    final target = ctx.chosen == null ? null : s.piece(ctx.chosen!);
    final allies = troops(side);
    final foes = troops(enemy);
    switch (trigger) {
      case Trigger.turnStart:
        switch (rule) {
          case Maneuver.partisan:
            boost(unit, 1, 1);
          case Maneuver.puppet:
            final changed = boost(unit, 0, -2);
            if (changed.health == 0) settle([(changed, unit)], depth);
          case Maneuver.german:
            receive(side, roll(2) == 0 ? 'china.panzer' : 'china.panther');
            shuffleIn(side, ['china.kvStudy', 'china.kvUpgrade']);
          default:
            break;
        }
      case Trigger.turnEnd:
        switch (rule) {
          case Maneuver.sunan:
            if (s.player(side).count('sunan') == 0) {
              track(side, 'sunan', 1);
              resist(side, depth);
            }
          case Maneuver.supervisor:
            resist(side, depth);
          case Maneuver.pat:
            final changed = boost(unit, 0, -1);
            if (changed.health == 0) settle([(changed, unit)], depth);
          default:
            break;
        }
      case Trigger.deploy:
        switch (rule) {
          case Maneuver.pak:
            // A copied deployment has no chosen target, so copying another
            // PAK never creates a self-replicating loop.
            if (target != null && rules[target.cardId].cost <= 4) {
              summon(side, rules[target.cardId], depth);
            }
          case Maneuver.intelligence:
            if (allies.any(
              (p) =>
                  p.uid != unit.uid &&
                  RuleBook.printId(p.cardId) == RuleBook.printId(card.id),
            )) {
              boost(unit, 1, 0);
            }
          case Maneuver.light35:
            receive(side, 'china.joint');
          case Maneuver.cadre:
            if (allies.length == 1) boost(unit, 4, 0);
          case Maneuver.supportML:
            if (target != null) applyTo(target, EffectType.pin, depth);
          case Maneuver.redGuard:
            final n = allies.where((p) => p.has(Trait.resistance)).length;
            boost(unit, n, n);
          case Maneuver.tigers:
            receive(side, 'china.chennault');
            shuffleIn(side, ['china.horse']);
          case Maneuver.warehouse:
            for (final p in foes) {
              applyTo(p, EffectType.pin, depth);
              applyTo(p, EffectType.suppress, depth);
            }
            boost(unit, 0, s.pieces.length);
          case Maneuver.sabre || Maneuver.sabreChoice:
            // Legacy plays and indirect summons have no player command.
            // Hand deployments are validated against the three legal options.
            final choice = ctx.option == null
                ? SabreChoice.values[roll(3)]
                : SabreChoice.values.byName(ctx.option!);
            switch (choice) {
              case SabreChoice.guard:
                give(unit, Trait.guard, depth);
              case SabreChoice.armor:
                give(unit, Trait.armor, depth);
              case SabreChoice.attack:
                boost(unit, 3, 0);
            }
          case Maneuver.liaison:
            final offers = rule.dependencies;
            receive(side, ctx.option ?? offers[roll(offers.length)]);
          case Maneuver.sichuan:
            if (target != null && target.owner == enemy) {
              exchange(unit, expose(target), depth);
            }
          case Maneuver.guangxi:
            if (target != null) replace(unit.marked('target', target.uid));
          case Maneuver.american:
            receive(side, 'china.wei');
          case Maneuver.division74:
            receive(side, 'china.t34');
            receive(side, 'china.wave');
          case Maneuver.b24j:
            if (target != null) {
              for (final p in [target, ...foes.where(target.adjacent)]) {
                applyTo(p, EffectType.suppress, depth);
              }
            }
          case Maneuver.b29:
            for (var i = 0; i < 6 && !finished; i++) {
              final targets = targetsOf(enemy);
              strike([targets[roll(targets.length)]], 1, depth, source: unit);
            }
          default:
            break;
        }
      case Trigger.death:
        switch (rule) {
          case Maneuver.militia || Maneuver.firstArmy:
            resist(side, depth);
          case Maneuver.pat:
            draw(side, 1, depth);
            if (!finished) shuffleIn(side, ['china.defender']);
          case Maneuver.supportML:
            if (!card.traits.contains(Trait.blitz)) {
              summon(
                side,
                rules.variant(card, attack: 2, health: 1, grant: {Trait.blitz}),
                depth,
              );
            }
          case Maneuver.pk36:
            // Check this copy before variant() clamps unit defense to 1.
            final defense = card.health - 2;
            if (defense > 0 || replayOldPk36) {
              final copy = rules.variant(
                card,
                attack: card.attack - 2,
                health: defense,
              );
              receive(side, copy.id);
            }
          case Maneuver.redGuard:
            destroy(
              troops().where((u) => u.lane == Lane.front),
              depth,
              source: unit,
            );
          case Maneuver.wolf:
            resist(side, depth);
            destroy(troops(enemy), depth, source: unit);
          case Maneuver.guangxi:
            final marked = s.piece(unit.mark('target'));
            if (marked != null) erase([marked]);
          case Maneuver.yunnan:
            supply(side, 1);
            if (!card.traits.contains(Trait.veteran)) {
              receive(
                side,
                rules
                    .variant(card, attack: 5, health: 7, grant: {Trait.veteran})
                    .id,
              );
            }
          case Maneuver.mu:
            for (final p in targetsOf(side)) {
              boost(p, 0, 3);
            }
          case Maneuver.american || Maneuver.kid:
            if (rule == Maneuver.american) draw(side, 1, depth);
            for (final p in allies) {
              give(p, Trait.resistance, depth);
            }
          case Maneuver.iSix:
            for (var i = 0; i < 2; i++) {
              search(side, (c) => c.resistance > 0, depth);
            }
          case Maneuver.division511:
            if (card.health > 2) {
              summon(
                side,
                rules.variant(
                  card,
                  attack: card.attack - 2,
                  health: card.health - 2,
                  cost: card.cost - 2,
                ),
                depth,
              );
            }
          case Maneuver.puppet:
            strike([hq(side)], 1, depth, source: unit);
          default:
            break;
        }
      default:
        break;
    }
  }
}
