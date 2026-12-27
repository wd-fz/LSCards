import 'dart:math' show max, min;

import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/nodes.dart';
import 'view.dart';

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

typedef FireEstimate = ({int dealt, int taken, bool conditional});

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
      : min(a.health, damageAfterArmor(a, d.attack));
  // 伏击先杀死攻击者时，防守方不受这次攻击的伤害。
  final dealt = reaction == ReturnFire.ambush && taken >= a.health
      ? 0
      : min(d.health, damageAfterArmor(d, a.attack));

  bool mayTrigger(Piece u, int loss) =>
      !u.suppressed &&
      rules[u.cardId].abilities.any(
        (ability) => switch (ability.trigger) {
          Trigger.beforeAttack => u == a,
          Trigger.hurt => loss > 0 && loss < u.health,
          Trigger.death => loss >= u.health,
          Trigger.kill =>
            loss < u.health && (u == a ? dealt >= d.health : taken >= a.health),
          _ => false,
        },
      );
  return (
    dealt: dealt,
    taken: taken,
    conditional: mayTrigger(a, taken) || mayTrigger(d, dealt),
  );
}
