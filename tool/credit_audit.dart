import 'package:lscards/core/core.dart';

/// 在引擎外重新计算每一步开支，防止人机和合法动作同时出现相同的费用错误。
final class CreditAudit {
  CreditAudit(this.rules);
  final RuleBook rules;
  int actions = 0, plays = 0, operations = 0, reserves = 0, supplies = 0;
  int counters = 0, projected = 0, choices = 0;

  int _held(Commander p) =>
      p.secrets.fold(0, (sum, id) => sum + rules[id].cost);

  void check(
    MatchState before,
    PlayerView view,
    GameAction action,
    Transition result,
  ) {
    final side = before.active;
    final p = before.player(side);
    final next = result.state;
    Never fail(String cause) => throw StateError(
      '$cause, turn ${before.turn}, $side #${before.revision} ${action.toJson()}',
    );
    int price(GameAction a) => switch (a) {
      Play(:final index) => rules[view.hand[index]].cost,
      Advance(:final unit) ||
      Attack(:final unit) => rules[before.piece(unit)!.cardId].operation,
      _ => 0,
    };
    if (!result.accepted || view.side != side || view.me.credits != p.credits) {
      fail('view');
    }
    final enemy = before.player(side.other);
    if (view.opponent.credits !=
        enemy.credits + _held(enemy) - enemy.coveredCost) {
      fail('hidden credits');
    }
    for (final option in view.legal) {
      choices++;
      if (price(option) > p.credits || option is Disarm) {
        fail('choice ${option.toJson()}');
      }
      if (option is CallReserve && (!p.reserve || p.credits >= creditLimit)) {
        fail('reserve');
      }
    }
    for (final option in view.afterReserve) {
      projected++;
      if (!p.reserve ||
          p.credits >= creditLimit ||
          option is CallReserve ||
          price(option) > p.credits + 1 ||
          option is Disarm) {
        fail('projection');
      }
    }
    for (final q in [next.a, next.b]) {
      if (q.credits < 0 ||
          q.credits > creditLimit ||
          q.coveredCost < 0 ||
          q.coveredCost > _held(q) ||
          q.credits + _held(q) - q.coveredCost > creditLimit ||
          q.capacity < 0 ||
          q.capacity > creditLimit) {
        fail('balance');
      }
    }
    final cost = price(action);
    if (cost > p.credits || action is Disarm) fail('payment');
    actions++;
    if (action is Play) {
      plays++;
      if (rules[p.hand[action.index]].kind == CardKind.counter) counters++;
    }
    if (action is Advance || action is Attack) operations++;
    if (action is CallReserve) reserves++;
    final credits = result.events.where(
      (e) => e.type == EventType.credits && e.side == side,
    );
    final bonuses = credits.where((e) => e.code == 'effect');
    supplies += bonuses.where((e) => e.value! > 0).length;
    final replenished = bonuses.fold<int>(0, (n, e) => n + e.value!);
    final reserve = action is CallReserve ? credits.single.value! : 0;
    final end = next.player(side);
    final refill = result.events.any(
      (e) => e.type == EventType.turn && e.side == side,
    );
    final starting = refill ? next.player(side).capacity : p.credits;
    if (starting -
            cost +
            replenished +
            reserve +
            end.coveredCost -
            p.coveredCost !=
        end.credits) {
      fail('unaccounted change');
    }
    for (final seat in Side.values) {
      var capacity = before.player(seat).capacity;
      for (final event in result.events.where((e) => e.side == seat)) {
        if (event.type == EventType.turn && capacity < 12) capacity++;
        if (event.type == EventType.capacity) capacity += event.value!;
      }
      if (next.player(seat).capacity != capacity) fail('slot change');
    }
  }

  @override
  String toString() =>
      'Checked $actions actions, $plays plays ($counters counters), '
      '$operations operations, $reserves reserves, $supplies positive effects, '
      '$choices choices, $projected projected choices';
}
