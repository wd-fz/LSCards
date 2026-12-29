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
      final value = _score(v, action, v.me.credits);
      if (value > high) {
        high = value;
        best = action;
      }
    }
    return best ?? (throw StateError('No eligible actions'));
  }

  // 只有当前能触发的收益全是补给时，才需要为这张牌预留空间。
  // 不假设看得见敌方手牌或暗置反制的费用。
  bool _wastesSupply(PlayerView v, CardDef card, int index, int budget) {
    if (card.kind != CardKind.order) return false;
    var gain = 0;
    for (final a in card.abilities) {
      if (a.trigger != Trigger.deploy) continue;
      if (a.condition case Check(test: Predicate.frontline, :final side)) {
        final expected = switch (side) {
          Allegiance.ally => v.side,
          Allegiance.enemy => v.side.other,
          Allegiance.any => null,
        };
        if (v.front != expected) continue;
      } else if (a.condition != null) {
        // 交给通常的估分处理其他条件，避免把有额外效果的牌当作纯补给。
        return false;
      }
      for (final effect in a.effects) {
        if (effect.type != EffectType.credits) return false;
        gain += effect.amount;
      }
    }
    if (gain <= 0) return false;
    final after = min(creditLimit, budget - card.cost + gain);
    if (after <= budget) return true;
    // 额度会在回合开始时重置。手中和场上均无需付费时，留下补给。
    bool payable(int amount) => amount > 0 && amount <= after;
    return !v.hand.indexed.any(
          (item) => item.$1 != index && payable(rules[item.$2].cost),
        ) &&
        !v.pieces.any((u) {
          if (u.owner != v.side) return false;
          final c = rules[u.cardId];
          return c.kind.isUnit &&
              !u.pinned &&
              (!u.fresh || u.has(Trait.blitz)) &&
              payable(c.operation);
        });
  }

  int _score(PlayerView v, GameAction action, int budget) {
    switch (action) {
      case Resign() || Disarm():
        return -100000;
      case CallReserve():
        // Use the single extra credit only if it unlocks a better move now.
        // Already affordable moves are also in the preview, so discount it.
        var best = 0;
        for (final move in v.afterReserve) {
          final score = _score(v, move, budget + 1);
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
        final entry = v.front == null ? Trigger.capture : Trigger.enterFront;
        final activates =
            !u.suppressed &&
            rules[u.cardId].abilities.any((a) => a.trigger.respondsTo(entry));
        if (!kind.isGround && !activates) return -1;
        final count = v.pieces.where((p) => p.lane == Lane.front).length;
        final center = 2 - (slot * 2 - count).abs();
        return (v.front == null ? 67 : 35) +
            (activates ? 20 : 0) +
            center +
            u.attack * 3 +
            (kind == CardKind.tank ? 14 : 0);
      case Attack(:final unit, :final target):
        final a = v.piece(unit)!;
        final d = v.piece(target)!;
        final attacker = rules[a.cardId];
        // 暗牌不能拿真实属性估算交换价值。优先用远射或低费单位探路。
        if (d.masked) {
          return 44 +
              (attacker.kind == CardKind.artillery || a.has(Trait.shock)
                  ? 16
                  : 0) -
              attacker.cost * 2;
        }
        final defender = rules[d.cardId];
        final dealt = damageAfterArmor(d, a.attack);
        if (d.immune &&
            !attacker.abilities.any((a) => a.trigger == Trigger.beforeAttack)) {
          return -1;
        }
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
            (kill && a.has(Trait.salvage) && v.hand.length < handLimit
                ? 18
                : 0) +
            (kill &&
                    !fatal &&
                    !a.suppressed &&
                    !a.has(Trait.veteran) &&
                    attacker.abilities.any((s) => s.trigger == Trigger.kill)
                ? 25
                : 0) +
            (fatal ? -(22 + attacker.cost * 4) : 0) +
            (d.has(Trait.guard) ? 10 : 0) +
            (level == Difficulty.veteran &&
                    (defender.kind == CardKind.artillery ||
                        defender.kind == CardKind.bomber)
                ? 24
                : 0);
      case Play(:final index, :final slot, :final target, :final handTarget):
        final original = rules[v.hand[index]];
        final picked = original.options[action.option];
        final card = picked == null
            ? original
            : original.copyWith(
                abilities: [
                  for (final a in original.abilities)
                    if (a.branch != Branch.choice || identical(a, picked)) a,
                ],
              );
        var score = 26 + card.cost * 3;
        if (picked != null) {
          for (final e in picked.effects) {
            if (e.type == EffectType.create) {
              score += rules[e.token!].cost <= v.me.capacity ? 8 : 4;
            }
            if (e.type == EffectType.buff && e.selector.target == Target.self) {
              score += e.amount * 3 + e.defense * 2;
            }
          }
        }
        final risk = v.moraleCost(card);
        if (risk > 0) {
          final home = v.pieces.firstWhere(
            (p) =>
                p.owner == v.side &&
                rules[p.cardId].kind == CardKind.headquarters,
          );
          if (!home.immune && risk >= home.health) return -10000;
          if (!home.immune) score -= risk * (home.health <= 7 ? 15 : 5);
        }
        if (_wastesSupply(v, card, index, budget)) return -1;
        if (card.kind == CardKind.order &&
            card.effects.isNotEmpty &&
            card.effects.every(
              (e) => e.type.addsSlots && e.selector.target == Target.self,
            )) {
          if (v.me.capacity >= creditLimit) return -1;
          // Extra slots have more remaining turns of value early on.
          score += v.me.capacity < naturalCreditLimit ? 10 : 2;
        }
        if (card.destroysSlots && card.kind == CardKind.order) {
          final pure =
              card.effects.isNotEmpty &&
              card.effects.every(
                (e) =>
                    e.type == EffectType.destroyCapacity &&
                    e.selector.target == Target.enemyHq,
              );
          if (pure && v.opponent.capacity == 0) return -1;
          // Prioritize slowing an opponent who has ramped ahead.
          if (v.opponent.capacity > v.me.capacity) score += 12;
        }
        if (card.cost == budget) score += 3;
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
          final mountain = mountainBonus(rules, v.pieces, v.side, card);
          score += 5 * mountain;
          if (rules.scriptedEvents.contains('entry')) {
            final entry = resistanceEntry(v.pieces, v.side, card, rules: rules);
            final lost = entry.healthAfter(card.health + mountain) == 0;
            score += lost ? -100 : 4 * entry.defense - 4 * entry.damage;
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
        if (card.kind == CardKind.order &&
            card.clearsBoard &&
            card.effects.isNotEmpty &&
            card.effects.every((e) => e.selector.target == Target.allEnemies) &&
            !card.effects.any(
              (e) => v.pieces.any(
                (p) =>
                    p.owner != v.side &&
                    !p.masked &&
                    rules[p.cardId].kind.isUnit &&
                    (!p.immune ||
                        e.type != EffectType.barrage &&
                            e.type != EffectType.damage) &&
                    Legality(rules).matches(e.selector, v.side, p),
              ),
            )) {
          return -1;
        }
        final victim = target == null ? null : v.piece(target);
        if (victim?.masked == true) return score;
        if (card.maneuver case final rule?) {
          final units = v.pieces.where(
            (u) => !u.masked && rules[u.cardId].kind.isUnit,
          );
          final own = units.where((u) => u.owner == v.side);
          final enemy = units.where((u) => u.owner != v.side);
          final resist = own.where((u) => u.has(Trait.resistance)).length;
          final hostile = const {
            Maneuver.sunset,
            Maneuver.loyalty,
            Maneuver.supportML,
            Maneuver.guangxi,
            Maneuver.raid,
          };
          if (hostile.contains(rule) && victim?.owner == v.side) return -1000;
          if (rule == Maneuver.light && victim?.owner != v.side ||
              rule == Maneuver.youth && victim?.owner != v.side) {
            return -1000;
          }
          if (rule == Maneuver.cheer && resist < 2 ||
              rule == Maneuver.wan && resist == 0 ||
              rule == Maneuver.firepower && own.isEmpty ||
              rule == Maneuver.archive && !own.any((u) => u.attack >= 4) ||
              rule == Maneuver.endless &&
                  v.me.discard.every((id) => !rules[id].kind.isUnit)) {
            return -1;
          }
          if (const {
            Maneuver.will,
            Maneuver.hundred,
            Maneuver.united,
            Maneuver.conference,
          }.contains(rule)) {
            if (own.isEmpty) return -1;
            score += own.length * 12;
          }
          if (const {
            Maneuver.wang,
            Maneuver.fireOnMe,
            Maneuver.martyr,
            Maneuver.inch,
            Maneuver.flood,
            Maneuver.bayonet,
            Maneuver.people,
            Maneuver.purge,
            Maneuver.wuhan,
          }.contains(rule)) {
            if (enemy.length <= own.length) return -1;
            score += 15 * (enemy.length - own.length);
          }
          if (rule == Maneuver.august) {
            final ours = v.pieces.firstWhere(
              (p) =>
                  p.owner == v.side &&
                  rules[p.cardId].kind == CardKind.headquarters,
            );
            final theirs = v.pieces.firstWhere(
              (p) =>
                  p.owner != v.side &&
                  !p.masked &&
                  rules[p.cardId].kind == CardKind.headquarters,
            );
            if (theirs.immune) return -1;
            if (ours.health >= theirs.health) return 9000;
          }
          if (action.option case final option?) {
            if (rule == Maneuver.sabreChoice) {
              score += switch (SabreChoice.values.byName(option)) {
                SabreChoice.guard =>
                  v.pieces.any(
                        (p) =>
                            p.owner == v.side &&
                            rules[p.cardId].kind == CardKind.headquarters &&
                            p.health <= 8,
                      )
                      ? 24
                      : 6,
                SabreChoice.armor => enemy.length >= 3 ? 18 : 9,
                SabreChoice.attack => 14,
              };
            } else {
              final next = rules[option];
              score += next.cost <= v.me.capacity + 1 ? 10 : 0;
              if (next.kind.isUnit) score += next.attack;
            }
          }
        }
        if (card.kind == CardKind.order &&
            card.effects.isNotEmpty &&
            card.effects.every((e) {
              if (e.type != EffectType.damage &&
                  e.type != EffectType.immunity) {
                return false;
              }
              return switch (e.selector.target) {
                Target.manual => victim?.immune ?? false,
                Target.enemyHq || Target.ownHq => v.pieces.any(
                  (u) =>
                      u.immune &&
                      rules[u.cardId].kind == CardKind.headquarters &&
                      (u.owner == v.side) ==
                          (e.selector.target == Target.ownHq),
                ),
                _ => false,
              };
            })) {
          return -1;
        }
        if (level != Difficulty.cadet) {
          for (final effect
              in card.abilities
                  .where((a) => a.trigger == Trigger.deploy)
                  .expand((a) => a.effects)) {
            final aim = effect.selector.target;
            if (effect.type == EffectType.convert) {
              final into = rules[effect.token!];
              if (effect.choosesHand && handTarget != null) {
                final spent = rules[v.hand[handTarget]];
                if (spent.id == into.id) return -1;
                score -= spent.cost * 4;
                if (v.hand.where((id) => id == spent.id).length > 1) score += 6;
              } else if (effect.scope.board &&
                  aim == Target.manual &&
                  victim != null) {
                for (final u in v.pieces) {
                  if (u.masked || !rules[u.cardId].kind.isUnit) continue;
                  if (u.uid != victim.uid &&
                      (effect.scope != ConvertScope.formation ||
                          !u.adjacent(victim))) {
                    continue;
                  }
                  final loss =
                      (u.attack - into.attack) * 5 +
                      (u.health - into.health) * 3;
                  score += u.owner == v.side ? -loss : loss;
                }
              } else if (effect.scope.hand &&
                  effect.selector.side == Allegiance.enemy) {
                score += min(v.opponent.handCount, effect.amount) * 6;
              }
            }
            if (effect.type == EffectType.intel) {
              final n = min(
                effect.amount,
                v.opponent.handCount - v.opponent.revealed.length,
              );
              score += n * 4;
              if (n == 0 &&
                  card.kind == CardKind.order &&
                  card.abilities.expand((a) => a.effects).length == 1) {
                return -1;
              }
            }
            if (effect.type == EffectType.control && victim != null) {
              final sole =
                  victim.lane == Lane.front &&
                  v.pieces.where((u) => u.lane == Lane.front).length == 1;
              score += victim.attack * 7 + victim.health * 3 + (sole ? 40 : 0);
            }
            if (effect.type == EffectType.draw) {
              final held = v.hand.length + v.secrets.length - 1;
              if (held + effect.amount > handLimit) score -= 40;
            }
            if (const {
                  EffectType.damage,
                  EffectType.barrage,
                  EffectType.destroy,
                  EffectType.recall,
                }.contains(effect.type) &&
                aim == Target.allEnemies) {
              final destroy = effect.type == EffectType.destroy;
              final recall = effect.type == EffectType.recall;
              final targets = v.pieces.where(
                (p) =>
                    p.owner != v.side &&
                    !p.masked &&
                    (destroy || recall || !p.immune) &&
                    (effect.selector.includeHq ||
                        rules[p.cardId].kind.isUnit) &&
                    Legality(rules).matches(effect.selector, v.side, p),
              );
              if (targets.isEmpty &&
                  !card.kind.isUnit &&
                  card.effects.length == 1) {
                score -= 60;
              }
              for (final u in targets) {
                final lethal =
                    !recall && (destroy || effect.amount >= u.health);
                score +=
                    (lethal
                        ? 32
                        : recall
                        ? 14
                        : 7) +
                    u.attack;
                if (lethal && card.traits.contains(Trait.salvage)) score += 12;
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
              if (effect.type == EffectType.link) {
                score +=
                    victim.health +
                    (victim.lane == Lane.front ? 12 : 0) +
                    (victim.has(Trait.doubleStrike) ? 15 : 0) +
                    (victim.attacks == 0 && !victim.fresh && !victim.pinned
                        ? 21
                        : 0);
              }
              if (effect.type == EffectType.immunity) {
                if (victim.owner != v.side || victim.immune) {
                  score -= card.kind.isUnit ? 10 : 65;
                } else {
                  score +=
                      victim.attack * 4 +
                      (victim.lane == Lane.front ? 19 : 0) +
                      (victim.has(Trait.guard) ? 15 : 0) +
                      (victim.health <= 2 ? 8 : 0);
                }
              }
              if (effect.type == EffectType.heal) {
                // 增加防御对满防单位同样有效，优先保护前线和高价值单位。
                final gain =
                    effect.amount * 7 +
                    victim.attack +
                    (victim.lane == Lane.front ? 5 : 0);
                score += victim.owner == v.side ? gain : -gain;
              }
              if (effect.type == EffectType.grant) {
                final trait = effect.trait;
                if ((trait == Trait.smoke &&
                        !victim.canReceiveSmoke(rules[victim.cardId].kind)) ||
                    (trait == Trait.armor && victim.armor >= 3) ||
                    (trait?.stacked != true && victim.traits.contains(trait))) {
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
                    !p.masked &&
                    rules[p.cardId].kind == CardKind.headquarters,
              );
              if ((effect.selector.target == Target.enemyHq ||
                      (manual && victim == hq)) &&
                  !hq.immune &&
                  effect.amount >= hq.health) {
                return 100000;
              }
              if (manual &&
                  victim != null &&
                  !victim.immune &&
                  victim.owner != v.side) {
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
            if (effect.type == EffectType.pin && victim != null) {
              if (victim.pinned ||
                  victim.owner == v.side ||
                  victim.attack == 0) {
                score -= card.kind.isUnit ? 4 : 45;
              } else {
                score +=
                    victim.attack * 6 + (victim.lane == Lane.front ? 12 : 0);
              }
            }
            if (effect.type == EffectType.retreat && victim != null) {
              score += victim.owner == v.side
                  ? -35
                  : victim.attack * 4 +
                        (victim.lane == Lane.front ? 23 : 0) +
                        (victim.has(Trait.guard) ? 12 : 0);
            }
            if (effect.type == EffectType.suppress && victim != null) {
              score +=
                  victim.traits.length * (level == Difficulty.veteran ? 15 : 7);
              score += victim.linkedAttack * 12 + (victim.immune ? 42 : 0);
              if (victim.suppressed && victim.traits.isEmpty) score -= 15;
            }
          }
        }
        return score;
    }
  }
}
