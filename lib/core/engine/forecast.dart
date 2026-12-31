import 'dart:math' show max, min;

import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/maneuver.dart';
import '../models/types.dart';
import '../script/language.dart' show ScriptKeyword;
import '../tcte/nodes.dart';
import 'development.dart';
import 'exchange.dart';
import 'filters.dart';
import 'legal.dart';
import 'view.dart';

part 'order_forecast.dart';
part 'stat_forecast.dart';

/// Loss on one visible card. Unknown damage must never look like a block.
typedef ProjectedHit = ({int? loss, bool lethal, bool uncertain});
const _unknown = (loss: null, lethal: false, uncertain: true);

/// Only public information, with no action submission, scripting or RNG.
/// [action] is one of the legal moves offered to this viewer.
Map<int, ProjectedHit> previewHits(
  RuleBook rules,
  PlayerView view,
  GameAction action,
) => previewAction(rules, view, action).hits;

ActionPreview previewAction(
  RuleBook rules,
  PlayerView view,
  GameAction action,
) {
  if (action is Attack) {
    final attacker = view.piece(action.unit);
    final target = view.piece(action.target);
    if (attacker == null || target == null || attacker.masked) {
      return const ActionPreview();
    }
    if (target.masked) return ActionPreview(hits: {target.uid: _unknown});
    final shot = estimateFire(rules, view, action);
    final forecast = _Forecast(rules, view, rules[attacker.cardId], target);
    void exchange(Piece p, int loss) {
      // estimateFire already accounted for armor, immunity and ambush.
      forecast.hit(p, loss, fixed: true);
      forecast.estimates[p.uid] = (
        loss: loss,
        lethal: loss >= p.health,
        uncertain: shot.conditional || rules[p.cardId].programmable,
      );
    }

    exchange(target, shot.dealt);
    if (returnFire(rules, attacker, target) != ReturnFire.none) {
      exchange(attacker, shot.taken);
    }
    forecast.deathDamage();
    return forecast.outcome();
  }
  if (action is! Play || action.index < 0 || action.index >= view.hand.length) {
    return const ActionPreview();
  }
  final card = rules[view.hand[action.index]];
  if (card.kind == CardKind.counter) return const ActionPreview();
  final chosen = action.target == null ? null : view.piece(action.target!);
  if (chosen?.masked == true) return const ActionPreview();
  final forecast = _Forecast(rules, view, card, chosen);
  forecast.project(action);
  return forecast.outcome();
}

/// A private copy of visible stats, shared between the steps of one play.
/// No game, random generator or script host is created while aiming.
final class _Forecast {
  _Forecast(this.rules, this.view, this.card, this.chosen);
  final RuleBook rules;
  final PlayerView view;
  final CardDef card;
  final Piece? chosen;
  late final side = view.side;
  late final legal = Legality(rules);
  final estimates = <int, ProjectedHit>{};
  final draws = <Side, ProjectedDraw>{};
  final _hurt = <int>[];
  final _maybeBuff = <int>{};
  bool playingCard = false;
  final _deaths = <Piece>[];
  late final field = {
    for (final p in view.pieces)
      if (!p.masked) p.uid: p,
  };
  List<int> previousIds = const [];
  bool previousUncertain = false;
  late int possibleIntel = view.opponent.revealed.length;

  bool available(Piece p) =>
      p.health > 0 && (card.kind != CardKind.order || !p.has(Trait.covert));
  bool unit(Piece p) => rules[p.cardId].kind.isUnit;
  Piece? headquarters(Side owner) =>
      field.values.where((p) => p.owner == owner && !unit(p)).firstOrNull;
  bool get finished => field.values.any((p) => p.health <= 0 && !unit(p));

  void suppress(Piece p) {
    final next = p.suppress(rules[p.cardId]);
    // The number on the original card includes any defense stripped before
    // the following damage. A second suppression cannot take it twice.
    hit(p, p.health - next.health, fixed: true, damage: false);
    field[p.uid] = next;
  }

  void hit(
    Piece? target,
    int? amount, {
    bool destroy = false,
    bool fixed = false,
    bool damage = true,
  }) {
    final p = field[target?.uid];
    if (p == null || p.health <= 0 || destroy && !unit(p)) return;
    final prior = estimates[p.uid];
    if (amount == null) {
      // Random extra hits cannot change a guaranteed block.
      if (prior?.loss == 0 && p.immune && !destroy && !fixed) return;
      estimates[p.uid] = prior == null
          ? _unknown
          : (loss: prior.loss, lethal: prior.lethal, uncertain: true);
      return;
    }
    if (amount <= 0 && !destroy) return;
    final loss = destroy
        ? p.health
        : min(
            p.health,
            fixed
                ? amount
                : effectiveDamage(rules, p, amount, ignoreArmor: true),
          );
    field[p.uid] = p.copyWith(health: p.health - loss);
    if (loss > 0 && unit(p) && !p.suppressed) {
      if (loss == p.health) {
        _deaths.add(p);
      } else if (damage && !destroy) {
        _hurt.add(p.uid);
      }
    }
    estimates[p.uid] = (
      loss: (prior?.loss ?? 0) + loss,
      lethal: loss == p.health,
      uncertain:
          prior?.uncertain == true ||
          !destroy && !fixed && !p.suppressed && rules[p.cardId].programmable,
    );
  }

  void strike(List<Piece> targets, int? amount, {bool divide = false}) {
    for (final (index, target) in targets.indexed) {
      hit(
        target,
        divide && amount != null
            ? amount ~/ targets.length +
                  (index < amount % targets.length ? 1 : 0)
            : amount,
      );
    }
  }

  int? measure(Formula? f, int fallback) {
    if (f == null) return fallback;
    final owner = f.side == Allegiance.enemy ? side.other : side;
    final player = owner == side ? view.me : view.opponent;
    final target = field[chosen?.uid] ?? chosen;
    final pieces = field.values.where(
      (p) =>
          available(p) &&
          (f.side == Allegiance.any || p.owner == owner) &&
          (f.metric == Metric.pieces || unit(p)) &&
          fits(f.where, rules[p.cardId], piece: p),
    );
    final n = switch (f.metric) {
      Metric.units || Metric.pieces => pieces.length,
      Metric.attackSum => pieces.fold<int>(0, (n, p) => n + p.attack),
      Metric.healthSum => pieces.fold<int>(0, (n, p) => n + p.health),
      Metric.kinds => {
        for (final p in pieces) rules[p.cardId].kind,
        if (pieces.any((p) => countsAsTank(rules, p))) CardKind.tank,
      }.length,
      Metric.attackLead =>
        field.values
            .where((p) => available(p) && unit(p))
            .fold<int>(
              0,
              (n, p) => n + (p.owner == side ? -p.attack : p.attack),
            ),
      Metric.hqHealth => headquarters(owner)?.health,
      Metric.capacity => player.capacity,
      Metric.sharedCapacity => min(view.me.capacity, view.opponent.capacity),
      Metric.casualties =>
        f.side == Allegiance.any
            ? view.me.casualties + view.opponent.casualties
            : player.casualties,
      Metric.lostSlots => player.lostSlots,
      Metric.marks => player.marks[f.key] ?? 0,
      Metric.turn => view.turn,
      Metric.targetAttack => target?.attack,
      Metric.targetHealth => target?.health,
      Metric.targetTotal =>
        target == null ? null : target.health + target.attack,
      Metric.targetOperation =>
        target == null ? null : rules[target.cardId].operation,
      Metric.previousCount => previousUncertain ? null : previousIds.length,
      Metric.deckSize when f.where == null => player.deckCount,
      _ => null,
    };
    return n == null ? null : f.evaluate(n);
  }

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
    final chosen = field[this.chosen?.uid];
    final commander = condition.side == Allegiance.enemy
        ? view.opponent
        : view.me;
    final owner = condition.side == Allegiance.enemy ? side.other : side;
    bool test(int n) => condition.compare.test(n, condition.value);
    bool? intel() {
      final known = view.opponent.revealed.length;
      final result = test(known);
      for (var n = known + 1; n <= possibleIntel; n++) {
        if (test(n) != result) return null;
      }
      return result;
    }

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
      Predicate.measure => switch (measure(condition.measure, 0)) {
        final n? => test(n),
        _ => null,
      },
      Predicate.knownCards => intel(),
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
    if (!available(p)) return false;
    final chosen = this.chosen;
    final subject =
        s.target == Target.manual &&
            s.where != null &&
            chosen != null &&
            chosen.uid == p.uid
        ? chosen
        : p;
    if (!legal.matches(s, side, subject)) return false;
    final hq = rules[p.cardId].kind == CardKind.headquarters;
    if (s.target == Target.ownHq) return hq && p.owner == side;
    if (s.target == Target.enemyHq) return hq && p.owner != side;
    if (hq && !s.includeHq) return false;
    return switch (s.target) {
      Target.manual =>
        chosen != null &&
            (p.uid == chosen.uid ||
                s.radius > 0 &&
                    field[chosen.uid]!.health > 0 &&
                    p.owner == chosen.owner &&
                    p.lane == chosen.lane &&
                    (p.slot - chosen.slot).abs() <= s.radius),
      Target.all => true,
      Target.previous => previousIds.contains(p.uid),
      Target.allEnemies || Target.randomEnemy => p.owner != side,
      Target.allAllies || Target.randomAlly => p.owner == side,
      Target.matching =>
        chosen != null &&
            p.owner == chosen.owner &&
            RuleBook.printId(p.cardId) == RuleBook.printId(chosen.cardId),
      _ => false,
    };
  }

  void project(Play action) {
    playingCard = true;
    final cost = view.moraleCost(card);
    if (cost > 0) {
      hit(headquarters(side), cost);
      if (headquarters(side)?.health == 0) return;
    }
    if (card.kind == CardKind.order && card.maneuver != null) {
      specialOrder(card.maneuver!);
      deathDamage();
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
      previousIds = const [];
      previousUncertain = false;
      for (final e in a.effects) {
        final times = measure(e.repeat, 1);
        if (times != null && times <= 0) {
          previousIds = const [];
          previousUncertain = false;
          continue;
        }
        // Keep projections bounded even for user-authored repeat formulas.
        final uncertain =
            applies == null ||
            a.branch == Branch.random ||
            a.branch == Branch.choice && action.option == null ||
            times == null ||
            times > 32;
        for (var i = 0; i < (uncertain ? 1 : times); i++) {
          if (finished) break;
          effect(e, uncertain);
          deathDamage();
        }
      }
    }
    if (card.kind == CardKind.order && card.programmable) {
      for (final script in rules.programs(card)) {
        for (final hint in script.code.orderHints) {
          if (finished) break;
          final e = hint.effect;
          if (e.type == EffectType.draw && e.amount > handLimit) {
            effect(
              Effect(e.type, selector: e.selector, amount: handLimit),
              hint.uncertain,
            );
          } else {
            effect(e, hint.uncertain);
          }
          deathDamage();
        }
      }
    }
  }

  ActionPreview outcome() {
    if (estimates.isNotEmpty) {
      // Print the change from the visible card, not the sum of intermediate
      // hits. For example, +3 defense followed by 1 self-damage is a gain.
      for (final p in view.pieces) {
        final hit = estimates[p.uid];
        if (hit == null || hit.loss == null || hit.loss == 0) continue;
        final remaining = field[p.uid]!.health;
        final net = p.health - remaining;
        // react() already applied guaranteed repairs between waves. A
        // conditional repair can still prevent an apparent HQ kill.
        if (net > 0 && !unit(p) && _maybeBuff.contains(p.uid)) {
          estimates[p.uid] = _unknown;
        } else if (net > 0) {
          estimates[p.uid] = (
            loss: net,
            lethal: remaining == 0,
            uncertain: hit.uncertain,
          );
        } else if (hit.uncertain) {
          estimates[p.uid] = _unknown;
        } else {
          estimates.remove(p.uid);
        }
      }
    }
    return statsAndDraws();
  }

  // Resolve visible wound reactions and direct death shots after removing
  // casualties. Unit effects have their own owner and can hit covert units.
  void deathDamage() {
    while ((_hurt.isNotEmpty || _deaths.isNotEmpty) && !finished) {
      if (_hurt.isNotEmpty) {
        final unit = field[_hurt.removeAt(0)]!;
        if (unit.health > 0 && !unit.suppressed) {
          react(unit, Trigger.hurt);
        }
        continue;
      }
      final source = _deaths.removeAt(0);
      // A random volley may or may not have finished this unit. Its
      // secondary shots are possible even with only one eligible target.
      final possible = field[source.uid]!.health > 0;
      react(source, Trigger.death, possible: possible);
      for (final a in rules[source.cardId].abilities) {
        if (a.trigger != Trigger.death || a.bound) continue;
        for (final e in a.effects) {
          if (e.type != EffectType.damage && e.type != EffectType.volley) {
            continue;
          }
          final selector = e.selector;
          final owner = source.owner;
          final amount =
              !possible &&
                  a.condition == null &&
                  a.branch == Branch.sequence &&
                  e.amountFrom == null &&
                  e.repeat == null &&
                  !selector.hasRange
              ? e.amount
              : null;
          bool eligible(Piece p) =>
              p.health > 0 && legal.matches(selector, owner, p, self: source);
          switch (selector.target) {
            case Target.enemyHq || Target.ownHq:
              final hq = headquarters(
                selector.target == Target.enemyHq ? owner.other : owner,
              );
              if (hq != null && eligible(hq)) hit(hq, amount);
            case Target.randomEnemy ||
                Target.randomAlly ||
                Target.allEnemies ||
                Target.allAllies:
              final random =
                  selector.target == Target.randomEnemy ||
                  selector.target == Target.randomAlly;
              final side =
                  selector.target == Target.randomEnemy ||
                      selector.target == Target.allEnemies
                  ? owner.other
                  : owner;
              final targets = field.values
                  .where(
                    (p) =>
                        p.owner == side &&
                        (unit(p) || selector.includeHq) &&
                        eligible(p),
                  )
                  .toList();
              final hidden = view.pieces.any(
                (p) => p.masked && p.owner == side,
              );
              strike(
                targets,
                random && (targets.length > 1 || hidden) ? null : amount,
              );
            default:
              break;
          }
        }
      }
    }
  }

  void effect(Effect e, bool uncertain) {
    final s = e.selector;
    final amount = measure(e.amountFrom, e.amount);
    final take = measure(s.takeFrom, s.take);
    final targets = field.values.where((p) => matches(s, p)).toList();
    final center = field[chosen?.uid];
    if (s.target == Target.previous) {
      targets.sort(
        (a, b) =>
            previousIds.indexOf(a.uid).compareTo(previousIds.indexOf(b.uid)),
      );
    } else if (center != null && s.radius > 0 && targets.remove(center)) {
      targets.insert(0, center);
    } else if (s.target == Target.all &&
        targets.length == 2 &&
        targets.every((p) => !unit(p)) &&
        targets.first.owner != side) {
      targets.add(targets.removeAt(0));
    }
    final sample =
        s.target == Target.randomAlly || s.target == Target.randomEnemy;
    final random =
        sample && targets.length > 1 ||
        s.shuffled &&
            (s.skip > 0 ||
                take != null && take > 0 && take < targets.length ||
                e.type == EffectType.split);
    final unknownSelection =
        random ||
        take == null ||
        (s.target == Target.previous || s.union) && previousUncertain;
    final selected = <Piece>{
      if (s.union)
        for (final uid in previousIds)
          if (field[uid] case final p?)
            if (available(p) && (unit(p) || s.includeHq)) p,
      if (unknownSelection || sample)
        ...targets
      else
        ...targets
            .skip(s.skip)
            .take(
              take == 0 && s.takeFrom == null
                  ? targets.length
                  : take.clamp(0, targets.length),
            ),
    }.toList();
    previousIds = [for (final p in selected) p.uid];
    previousUncertain =
        uncertain ||
        unknownSelection ||
        e.type == EffectType.distribute && selected.length > 1;
    final raw = previousUncertain ? null : amount;
    if (card.kind == CardKind.order &&
        previousUncertain &&
        (e.type == EffectType.damage ||
            e.type == EffectType.volley ||
            e.type == EffectType.distribute ||
            e.type == EffectType.barrage ||
            e.type == EffectType.destroy)) {
      for (final p in selected.where(unit)) {
        if (p.suppressed) continue;
        if (e.type == EffectType.destroy ||
            !p.immune && (amount == null || amount >= p.health)) {
          _deaths.add(p);
        }
      }
    }
    switch (e.type) {
      case EffectType.draw || EffectType.seek:
        final owners = s.target == Target.self
            ? {side}
            : selected.map((p) => p.owner).toSet();
        for (final owner in owners) {
          draw(owner, e.type == EffectType.seek ? null : raw);
        }
        previousIds = const [];
      case EffectType.intel:
        possibleIntel = min(
          view.opponent.handCount,
          possibleIntel + (amount ?? view.opponent.handCount),
        );
      case EffectType.distribute:
        // Each random point has its own incoming-damage limit. With a
        // single possible victim these points are fully predictable.
        if (raw == null) {
          strike(selected, null);
        } else if (selected.isNotEmpty) {
          for (var i = 0; i < min(raw, 99); i++) {
            hit(selected.single, 1);
          }
        }
      case EffectType.damage ||
          EffectType.volley ||
          EffectType.split ||
          EffectType.barrage:
        strike(
          e.type == EffectType.barrage
              ? selected.where(unit).toList()
              : selected,
          raw,
          divide: e.type == EffectType.split,
        );
      case EffectType.destroy:
        for (final p in selected.where(unit)) {
          hit(p, previousUncertain ? null : 0, destroy: true);
        }
      case EffectType.triggerResistance:
        if (!previousUncertain) {
          for (final p in selected.where(unit)) {
            resistance(p);
          }
        }
      case EffectType.suppress ||
          EffectType.immunity ||
          EffectType.heal ||
          EffectType.link ||
          EffectType.setAttack ||
          EffectType.setDefense ||
          EffectType.buff:
        if (previousUncertain) {
          if (e.type != EffectType.suppress && e.type != EffectType.immunity) {
            _maybeBuff.addAll(previousIds);
          }
          return;
        }
        for (final p in selected) {
          if (e.type == EffectType.suppress && unit(p)) {
            suppress(p);
          } else if (e.type == EffectType.immunity) {
            field[p.uid] = p.copyWith(immune: true);
          } else if (e.type == EffectType.buff) {
            final defense = measure(e.defenseFrom, e.defense);
            if (defense == null || raw == null) _maybeBuff.add(p.uid);
            boost(p, raw ?? 0, defense ?? 0);
          } else if (raw == null) {
            _maybeBuff.add(p.uid);
          } else if (e.type == EffectType.heal) {
            field[p.uid] = p.gainDefense(max(0, raw));
          } else if (e.type == EffectType.setAttack && unit(p)) {
            boost(p, raw - p.attack, 0);
          } else if (e.type == EffectType.setDefense) {
            boost(p, 0, raw - p.health);
          } else if (e.type == EffectType.link &&
              card.kind.isUnit &&
              unit(p) &&
              p.owner == side &&
              raw > 0) {
            // The incoming deployment has no public uid until resolution.
            field[p.uid] = p.withLink(-1, raw);
          }
        }
      default:
        break;
    }
  }
}
