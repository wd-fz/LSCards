import 'dart:math' show min;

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
      case Resign() || Disarm():
        return -100000;
      case CallReserve():
        // Use the single extra credit only if it unlocks a better move now.
        // Already affordable moves are also in the preview, so discount it.
        var best = 0;
        for (final move in v.afterReserve) {
          final score = _score(v, move);
          if (score >= 100000) return score - 1;
          if (score > best) best = score;
        }
        return best - (v.me.capacity < 5 ? 12 : 4);
      case EndTurn():
        return 0;
      case Mulligan(:final indices):
        var score = 0;
        for (final i in indices) {
          final card = rules[v.hand[i]];
          if (card.cost > 3 || card.kind == CardKind.counter) {
            score += 4;
          } else if (level != Difficulty.cadet && card.kind == CardKind.order) {
            // Keep early removal. A hand of boosts with no units is stranded.
            final removal = card.abilities
                .expand((a) => a.effects)
                .any(
                  (e) =>
                      e.type == EffectType.damage &&
                      e.selector.side == Allegiance.enemy,
                );
            score += removal ? -1 : 1;
          } else {
            score -= 2;
          }
        }
        return score;
      case Advance(:final unit, :final slot):
        final u = v.piece(unit)!;
        final kind = rules[u.cardId].kind;
        if (!kind.isGround &&
            !rules[u.cardId].abilities.any(
              (a) => a.trigger == Trigger.capture,
            )) {
          return -1;
        }
        final count = v.pieces.where((p) => p.lane == Lane.front).length;
        final center = 2 - (slot * 2 - count).abs();
        return (v.front == null ? 67 : 35) +
            center +
            u.attack * 3 +
            (kind == CardKind.tank ? 14 : 0);
      case Attack(:final unit, :final target):
        final a = v.piece(unit)!;
        final d = v.piece(target)!;
        final attacker = rules[a.cardId];
        final defender = rules[d.cardId];
        final dealt = damageAfterArmor(d, a.attack);
        if (defender.kind == CardKind.headquarters) {
          if (dealt >= d.health) return 100000;
          return 68 + dealt * 6 + (d.health < 9 ? 35 : 0);
        }
        final reaction = returnFire(rules, a, d);
        final loss = reaction == ReturnFire.none
            ? 0
            : damageAfterArmor(a, d.attack);
        final fatal = loss >= a.health;
        if (level == Difficulty.cadet) return 40 + min(dealt, d.health) * 4;
        if (fatal && reaction == ReturnFire.ambush) return -10;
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
              (slot == hq.slot || slot == hq.slot + 1)) {
            score += 14;
          }
          // A gap belongs to both neighbours. Prefer two useful targets
          // over buffering the HQ with a unit-only deployment ability.
          final adjacent = card.abilities.any(
            (a) =>
                a.trigger == Trigger.deploy &&
                a.effects.any((e) => e.selector.target == Target.adjacent),
          );
          if (card.traits.contains(Trait.mountain)) {
            score +=
                5 *
                v.pieces
                    .where((u) => u.owner == v.side && u.has(Trait.mountain))
                    .length;
          }
          score +=
              (adjacent ? 8 : 1) *
              v.pieces
                  .where(
                    (p) =>
                        p.owner == v.side &&
                        p.lane == Lane.support &&
                        (!adjacent || rules[p.cardId].kind.isUnit) &&
                        (p.slot == slot || p.slot + 1 == slot),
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
            final aim = effect.selector.target;
            if (effect.type == EffectType.draw) {
              final held = v.hand.length + v.secrets.length - 1;
              if (held + effect.amount > handLimit) score -= 40;
            }
            if (effect.type == EffectType.damage && aim == Target.allEnemies) {
              final targets = v.pieces.where(
                (p) =>
                    p.owner != v.side &&
                    (effect.selector.includeHq ||
                        rules[p.cardId].kind.isUnit) &&
                    Legality(rules).matches(effect.selector, v.side, p),
              );
              if (targets.isEmpty && !card.kind.isUnit) score -= 60;
              for (final u in targets) {
                score += (effect.amount >= u.health ? 32 : 7) + u.attack;
              }
            }
            if (effect.type == EffectType.summon &&
                !card.kind.isUnit &&
                v.pieces
                        .where(
                          (u) => u.owner == v.side && u.lane == Lane.support,
                        )
                        .length >=
                    laneSize) {
              score -= 50;
            }
            if (aim == Target.manual && victim != null) {
              if (effect.type == EffectType.heal) {
                score +=
                    min(victim.maxHealth - victim.health, effect.amount) * 7;
              }
              if (effect.type == EffectType.grant) {
                final trait = effect.trait;
                if ((trait == Trait.smoke && victim.lane == Lane.front) ||
                    (trait == Trait.armor && victim.armor >= 3) ||
                    (trait != Trait.armor && victim.traits.contains(trait))) {
                  score -= 24;
                } else if (trait == Trait.blitz && victim.fresh ||
                    trait == Trait.doubleStrike && victim.attacks == 1) {
                  score += 30;
                }
              }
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
                  effect.amount >= hq.health) {
                return 100000;
              }
              if (manual && victim != null && victim.owner != v.side) {
                score += victim.attack * 3 + rules[victim.cardId].cost;
                if (effect.amount >= victim.health) score += 57;
              }
            }
            if (effect.type == EffectType.buff &&
                victim != null &&
                victim.owner == v.side &&
                victim.attacks == 0 &&
                !victim.fresh) {
              score += victim.lane == Lane.front ? 61 : 11;
            }
            if (effect.type == EffectType.suppress && victim != null) {
              score +=
                  victim.traits.length * (level == Difficulty.veteran ? 15 : 7);
              if (victim.suppressed && victim.traits.isEmpty) score -= 15;
            }
          }
        }
        return score;
    }
  }
}
