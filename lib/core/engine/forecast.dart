import 'dart:math' show min;

import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/nodes.dart';
import 'exchange.dart';
import 'legal.dart';
import 'view.dart';

/// Loss on one visible card. Unknown damage must never look like a block.
typedef ProjectedHit = ({int? loss, bool lethal, bool uncertain});
const _unknown = (loss: null, lethal: false, uncertain: true);

/// Only public information, with no action submission, scripting or RNG.
/// [action] is one of the legal moves offered to this viewer.
Map<int, ProjectedHit> previewHits(
  RuleBook rules,
  PlayerView view,
  GameAction action,
) {
  if (action is Attack) {
    final attacker = view.piece(action.unit);
    final target = view.piece(action.target);
    if (attacker == null || target == null || attacker.masked) return {};
    if (target.masked) return {target.uid: _unknown};
    final shot = estimateFire(rules, view, action);
    ProjectedHit hit(Piece p, int loss) => (
      loss: loss,
      lethal: loss >= p.health,
      uncertain: shot.conditional || rules[p.cardId].programmable,
    );
    return {
      target.uid: hit(target, shot.dealt),
      if (returnFire(rules, attacker, target) != ReturnFire.none)
        attacker.uid: hit(attacker, shot.taken),
    };
  }
  if (action is! Play || action.index < 0 || action.index >= view.hand.length) {
    return {};
  }
  final card = rules[view.hand[action.index]];
  if (card.kind == CardKind.counter) return {};
  final chosen = action.target == null ? null : view.piece(action.target!);
  if (chosen?.masked == true) return {};
  final estimates = <int, ProjectedHit>{};
  final field = {
    for (final p in view.pieces)
      if (!p.masked) p.uid: p,
  };
  final side = view.side;
  final legal = Legality(rules);

  bool? passes(Condition? condition) {
    if (condition == null) return true;
    if (condition is Group) {
      final results = condition.children.map(passes).toList();
      return switch (condition.join) {
        Junction.not =>
          results.length != 1 || results.first == null ? null : !results.first!,
        Junction.all =>
          results.contains(false)
              ? false
              : results.contains(null)
              ? null
              : true,
        Junction.any =>
          results.contains(true)
              ? true
              : results.contains(null)
              ? null
              : false,
      };
    }
    if (condition is! Check) return null;
    final commander = condition.side == Allegiance.enemy
        ? view.opponent
        : view.me;
    final owner = condition.side == Allegiance.enemy ? side.other : side;
    bool test(int n) => condition.compare.test(n, condition.value);
    return switch (condition.test) {
      Predicate.nation => commander.faction == condition.key,
      Predicate.targetNation =>
        chosen != null &&
            (chosen.owner == side ? view.me : view.opponent).faction ==
                condition.key,
      Predicate.cardTrait => card.traits.contains(condition.trait),
      Predicate.capacity => test(commander.capacity),
      Predicate.hqHealth => field.values.any(
        (p) =>
            p.owner == owner &&
            rules[p.cardId].kind == CardKind.headquarters &&
            test(p.health),
      ),
      Predicate.frontline =>
        view.front == (condition.side == Allegiance.any ? null : owner),
      Predicate.kind =>
        (chosen == null ? card : rules[chosen.cardId]).kind == condition.kind,
      Predicate.trait => (chosen?.traits ?? card.traits).contains(
        condition.trait,
      ),
      Predicate.inFront => chosen?.lane == Lane.front,
      Predicate.health => chosen != null && test(chosen.health),
      Predicate.knownCards => test(view.opponent.revealed.length),
      Predicate.unitCount when !card.kind.isUnit => test(
        view.pieces
            .where(
              (p) =>
                  (condition.side == Allegiance.any || p.owner == owner) &&
                  (p.masked || rules[p.cardId].kind.isUnit),
            )
            .length,
      ),
      _ => null,
    };
  }

  bool matches(Selector s, Piece p) {
    if (p.health <= 0 || card.kind == CardKind.order && p.has(Trait.covert)) {
      return false;
    }
    if (!legal.matches(s, side, p)) return false;
    final hq = rules[p.cardId].kind == CardKind.headquarters;
    if (s.target == Target.ownHq) return hq && p.owner == side;
    if (s.target == Target.enemyHq) return hq && p.owner != side;
    if (hq && !s.includeHq) return false;
    return switch (s.target) {
      Target.manual =>
        chosen != null &&
            p.owner == chosen.owner &&
            p.lane == chosen.lane &&
            (p.slot - chosen.slot).abs() <= s.radius,
      Target.all => true,
      Target.allEnemies || Target.randomEnemy => p.owner != side,
      Target.allAllies || Target.randomAlly => p.owner == side,
      Target.matching =>
        chosen != null &&
            p.owner == chosen.owner &&
            RuleBook.printId(p.cardId) == RuleBook.printId(chosen.cardId),
      _ => false,
    };
  }

  bool? previous = true;
  for (final a in card.abilities) {
    if (a.trigger != Trigger.deploy || a.bound) continue;
    if (a.branch == Branch.choice &&
        action.option != null &&
        card.options[action.option] != a) {
      continue;
    }
    final applies = a.branch == Branch.fallback
        ? (previous == null ? null : !previous)
        : passes(a.condition);
    previous = a.branch == Branch.sequence ? applies : true;
    if (applies == false) continue;
    for (final e in a.effects) {
      if (!const {
        EffectType.damage,
        EffectType.distribute,
        EffectType.barrage,
        EffectType.volley,
        EffectType.split,
        EffectType.destroy,
        EffectType.suppress,
      }.contains(e.type)) {
        continue;
      }
      final s = e.selector;
      final uncertain =
          applies == null ||
          a.branch == Branch.random ||
          a.branch == Branch.choice && action.option == null ||
          e.type == EffectType.distribute ||
          s.target == Target.randomAlly ||
          s.target == Target.randomEnemy ||
          s.shuffled ||
          s.takeFrom != null ||
          s.union ||
          e.repeat != null ||
          e.amountFrom != null;
      var targets = field.values.where((p) => matches(s, p)).toList();
      final center = field[chosen?.uid];
      if (center != null && s.radius > 0 && targets.remove(center)) {
        targets.insert(0, center);
      } else if (s.target == Target.all &&
          targets.length == 2 &&
          targets.every((p) => rules[p.cardId].kind == CardKind.headquarters) &&
          targets.first.owner != side) {
        targets.add(targets.removeAt(0));
      }
      if (!uncertain) {
        targets = targets
            .skip(s.skip)
            .take(s.take > 0 ? s.take : targets.length)
            .toList();
      }
      for (final (i, p) in targets.indexed) {
        final def = rules[p.cardId];
        if (!def.kind.isUnit &&
            (e.type == EffectType.barrage || e.type == EffectType.destroy)) {
          continue;
        }
        if (e.type == EffectType.suppress) {
          if (!uncertain) field[p.uid] = p.suppress(def);
          continue;
        }
        final prior = estimates[p.uid];
        if (uncertain) {
          estimates[p.uid] = prior == null
              ? _unknown
              : (loss: prior.loss, lethal: prior.lethal, uncertain: true);
          continue;
        }
        final raw = e.type == EffectType.split
            ? e.amount ~/ targets.length +
                  (i < e.amount % targets.length ? 1 : 0)
            : e.amount;
        if (raw <= 0 && e.type != EffectType.destroy) continue;
        final loss = e.type == EffectType.destroy
            ? p.health
            : min(p.health, effectiveDamage(rules, p, raw, ignoreArmor: true));
        field[p.uid] = p.copyWith(health: p.health - loss);
        estimates[p.uid] = (
          loss: (prior?.loss ?? 0) + loss,
          lethal: loss == p.health,
          uncertain:
              prior?.uncertain == true ||
              def.programmable ||
              card.programmable ||
              card.maneuver != null,
        );
      }
    }
  }
  return estimates;
}
