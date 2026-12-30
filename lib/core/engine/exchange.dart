import 'dart:math' show max, min;

import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/nodes.dart';
import 'view.dart';
import 'filters.dart';
import 'development.dart';
import '../models/maneuver.dart';

enum ReturnFire { none, simultaneous, ambush }

ReturnFire returnFire(RuleBook rules, Piece attacker, Piece defender) {
  final from = rules[attacker.cardId].kind;
  final to = rules[defender.cardId].kind;
  // 先看兵种是否允许反击。伏击不能迫使火炮或免疫反击的轰炸机挨打。
  if (to == CardKind.headquarters ||
      to == CardKind.bomber ||
      attacker.has(Trait.shock) ||
      from == CardKind.artillery ||
      (from == CardKind.bomber && to != CardKind.fighter)) {
    return ReturnFire.none;
  }
  return defender.has(Trait.ambush) && !defender.ambushUsed
      ? ReturnFire.ambush
      : ReturnFire.simultaneous;
}

int damageAfterArmor(Piece target, int raw, {bool ignoreArmor = false}) =>
    target.immune
    ? 0
    : max(
        0,
        raw - (ignoreArmor || !target.has(Trait.armor) ? 0 : target.armor),
      );

int combatPower(
  RuleBook rules,
  Piece attacker,
  Piece target, {
  int bonus = 1,
  int Function(int)? roll,
}) {
  if (rules[attacker.cardId].kind == CardKind.headquarters) return 0;
  final kind = rules[target.cardId].kind;
  var power = attacker.attack;
  if (activeRule(rules, attacker, Maneuver.partisan) &&
          kind.isUnit &&
          !kind.isAir ||
      activeRule(rules, attacker, Maneuver.howitzer) &&
          kind == CardKind.infantry) {
    power *= 2;
  }
  if (activeRule(rules, attacker, Maneuver.katyusha)) power += bonus;
  if (!attacker.suppressed) {
    final mods = rules[attacker.cardId].passives;
    bool applies(Effect? e) =>
        e != null &&
        fits(e.match, rules[target.cardId], piece: target, self: attacker);
    final multiplier = mods[Passive.combatMultiplier];
    if (applies(multiplier)) power *= multiplier!.amount;
    final extra = mods[Passive.combatBonus];
    if (applies(extra)) {
      power += extra!.amount;
      if (roll != null && extra.defense > extra.amount) {
        power += roll(extra.defense - extra.amount + 1);
      }
    }
  }
  return power;
}

int effectiveDamage(
  RuleBook rules,
  Piece target,
  int raw, {
  bool ignoreArmor = false,
}) {
  final amount = damageAfterArmor(target, raw, ignoreArmor: ignoreArmor);
  if (activeRule(rules, target, Maneuver.mu) ||
      !ignoreArmor && activeRule(rules, target, Maneuver.thousand)) {
    return min(amount, 1);
  }
  if (!target.suppressed) {
    final mods = rules[target.cardId].passives;
    var capped = amount;
    if (mods[Passive.incomingLimit] case final e?) {
      capped = min(e.amount, capped);
    }
    if (!ignoreArmor && mods[Passive.combatLimit] != null) {
      capped = min(mods[Passive.combatLimit]!.amount, capped);
    }
    return capped;
  }
  return amount;
}

typedef FireEstimate = ({int dealt, int taken, bool conditional});

/// These reactions have public, fixed outcomes in the stat preview. A
/// defender gaining attack after a hit does not change its return fire.
bool fixedStatReaction(Ability a, Effect e) {
  if (a.bound ||
      a.condition != null ||
      a.branch != Branch.sequence ||
      a.limit != RepeatLimit.none ||
      e.amountFrom != null ||
      e.defenseFrom != null ||
      e.repeat != null ||
      e.selector.hasRange) {
    return false;
  }
  final target = e.selector.target;
  final direct =
      target == Target.self ||
      target == Target.ownHq ||
      target == Target.enemyHq;
  return switch (e.type) {
    EffectType.draw => direct,
    EffectType.heal || EffectType.buff =>
      direct || target == Target.allAllies || target == Target.allEnemies,
    _ => false,
  };
}

/// Public exchange only. Never run TCTE, roll the RNG or inspect hidden cards
/// to answer a hover. Mark any unmodelled potential trigger conservatively.
FireEstimate estimateFire(RuleBook rules, PlayerView view, Attack attack) {
  final a = view.piece(attack.unit)!;
  final d = view.piece(attack.target)!;
  // 交火预览不能揭开战场暗牌，也不能拿真实攻防推算损失。
  if (d.masked) return (dealt: 0, taken: 0, conditional: true);
  final reaction = returnFire(rules, a, d);
  final taken = reaction == ReturnFire.none
      ? 0
      : min(a.health, effectiveDamage(rules, a, combatPower(rules, d, a)));
  // 伏击先杀死攻击者时，防守方不受这次攻击的伤害。
  final dealt = reaction == ReturnFire.ambush && taken >= a.health
      ? 0
      : min(d.health, effectiveDamage(rules, d, combatPower(rules, a, d)));

  // Orders can grant a new death effect even after suppression. Only the
  // public mark matters here. Never roll for the target during a preview.
  bool mayTrigger(Piece u, int loss) =>
      loss >= u.health && (u.mark('salvo') > 0 || u.mark('slotLoss') > 0) ||
      !u.suppressed &&
          (rules[u.cardId].maneuver != null ||
              rules[u.cardId].abilities.any(
                (ability) => switch (ability.trigger) {
                  Trigger.beforeAttack || Trigger.afterAttack => u == a,
                  Trigger.passive => rules[u.cardId].hasPassive(
                    Passive.combatBonus,
                  ),
                  Trigger.hurt =>
                    loss > 0 &&
                        loss < u.health &&
                        ability.effects.any(
                          (e) => !fixedStatReaction(ability, e),
                        ),
                  Trigger.death =>
                    loss >= u.health &&
                        ability.effects.any(
                          (e) => !fixedStatReaction(ability, e),
                        ),
                  Trigger.kill =>
                    loss < u.health &&
                        (u == a ? dealt >= d.health : taken >= a.health),
                  _ => false,
                },
              ));
  return (
    dealt: dealt,
    taken: taken,
    conditional: mayTrigger(a, taken) || mayTrigger(d, dealt),
  );
}
