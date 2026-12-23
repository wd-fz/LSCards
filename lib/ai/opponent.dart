import 'dart:math' show max, min;

import '../core/core.dart';

enum Difficulty { cadet, officer, veteran }

/// No search of the authoritative state, opponent hand or random stream.
/// Stable ordering of legal moves breaks ties reproducibly.
final class Opponent {
  const Opponent(this.rules, {this.level = Difficulty.officer});
  final RuleBook rules;
  final Difficulty level;

  GameAction choose(PlayerView v, {Set<String> exclude = const {}}) {
    if (!v.canAct) throw StateError('Not the acting player');
    GameAction? best;
    var high = -1000000;
    for (final action in v.legal) {
      if (action is Resign ||
          (exclude.isNotEmpty &&
              exclude.contains(canonicalJson(action.toJson())))) {
        continue;
      }
      final value = _score(v, action);
      if (value > high) {
        high = value;
        best = action;
      }
    }
    return best ?? (throw StateError('No eligible actions'));
  }

  int _score(PlayerView v, GameAction action) {
    switch (action) {
      case Resign():
        return -100000;
      case CallReserve():
        if (v.me.capacity < 5) return -1;
        return v.afterReserve.any((move) => _score(v, move) > 0) ? 1 : -1;
      case EndTurn():
        return 0;
      case Mulligan(:final indices):
        var score = 0;
        for (final i in indices) {
          final card = rules[v.hand[i]];
          score += card.cost > 3
              ? 5
              : card.kind == CardKind.counter
              ? 2
              : -2;
        }
        return score;
      case Advance(:final unit, :final slot):
        final u = v.piece(unit)!;
        final kind = rules[u.cardId].kind;
        final center = 2 - (slot - 2).abs();
        return (v.front == null ? 67 : 35) +
            center +
            u.attack * 3 +
            (kind == CardKind.tank ? 14 : 0);
      case Attack(:final unit, :final target):
        final a = v.piece(unit)!;
        final d = v.piece(target)!;
        final attacker = rules[a.cardId];
        final defender = rules[d.cardId];
        final dealt = max(0, a.attack - d.armor);
        if (defender.kind == CardKind.headquarters) {
          if (dealt >= d.health) return 100000;
          return 68 + dealt * 6 + (d.health < 9 ? 35 : 0);
        }
        final returns =
            attacker.kind != CardKind.artillery &&
            (attacker.kind != CardKind.bomber ||
                defender.kind == CardKind.fighter);
        final loss = returns ? max(0, d.attack - a.armor) : 0;
        final fatal = loss >= a.health;
        if (level == Difficulty.cadet) return 40 + min(dealt, d.health) * 4;
        if (fatal && d.has(Trait.ambush)) return -10;
        if (dealt == 0) return -1;
        final kill = dealt >= d.health;
        return 42 +
            min(dealt, d.health) * 7 -
            loss * 3 +
            (kill ? 40 + defender.cost * 4 + d.attack * 4 : 0) +
            (fatal ? -(22 + attacker.cost * 4) : 0) +
            (d.has(Trait.guard) ? 10 : 0) +
            (level == Difficulty.veteran &&
                    (defender.kind == CardKind.artillery ||
                        defender.kind == CardKind.bomber)
                ? 24
                : 0);
      case Play(:final index, :final slot, :final target):
        final card = rules[v.hand[index]];
        var score = 26 + card.cost * 3;
        if (card.cost == v.me.credits) score += 3;
        if (card.kind.isUnit) {
          score += card.attack * 2 + card.health;
          if (card.traits.contains(Trait.blitz)) score += 8;
          if (card.kind == CardKind.artillery || card.kind == CardKind.bomber) {
            score += 13;
          }
          final hq = v.pieces.firstWhere(
            (p) =>
                p.owner == v.side &&
                rules[p.cardId].kind == CardKind.headquarters,
          );
          if (card.traits.contains(Trait.guard) &&
              (slot! - hq.slot).abs() == 1) {
            score += 14;
          }
          score += v.pieces
              .where(
                (p) =>
                    p.owner == v.side &&
                    p.lane == Lane.support &&
                    (p.slot - slot!).abs() == 1,
              )
              .length;
        }
        if (card.kind == CardKind.counter) score -= 10;
        final victim = target == null ? null : v.piece(target);
        if (level != Difficulty.cadet) {
          for (final effect
              in card.abilities
                  .where((a) => a.trigger == Trigger.deploy)
                  .expand((a) => a.effects)) {
            if (effect.type == EffectType.draw &&
                v.hand.length >= handLimit - 1) {
              score -= 40;
            }
            if (effect.type == EffectType.damage) {
              final manual = effect.selector.target == Target.manual;
              final hq = v.pieces.firstWhere(
                (p) =>
                    p.owner != v.side &&
                    rules[p.cardId].kind == CardKind.headquarters,
              );
              if ((effect.selector.target == Target.enemyHq ||
                      (manual && victim == hq)) &&
                  effect.amount >= hq.health + hq.armor) {
                return 100000;
              }
              if (manual && victim != null && victim.owner != v.side) {
                score += victim.attack * 3 + rules[victim.cardId].cost;
                if (effect.amount >= victim.health + victim.armor) score += 57;
              }
            }
            if (effect.type == EffectType.buff &&
                victim != null &&
                victim.owner == v.side &&
                victim.attacks == 0 &&
                !victim.fresh) {
              score += victim.lane == Lane.front ? 61 : 11;
            }
            if (level == Difficulty.veteran &&
                effect.type == EffectType.suppress &&
                victim != null) {
              score += victim.traits.length * 15;
            }
          }
        }
        return score;
    }
  }
}
