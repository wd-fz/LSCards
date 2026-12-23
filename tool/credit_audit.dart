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
    final held = _held(p);
    Never fail(String cause) => throw StateError(
      '$cause, turn ${before.turn}, $side #${before.revision} ${action.toJson()}',
    );
    int price(GameAction a) => switch (a) {
      Play(:final index) => rules[p.hand[index]].cost,
      Advance(:final unit) ||
      Attack(:final unit) => rules[before.piece(unit)!.cardId].operation,
      _ => 0,
    };
    if (!result.accepted || view.side != side || view.me.credits != p.credits) {
      fail('view');
    }
    final enemy = before.player(side.other);
    if (view.opponent.credits != enemy.credits + _held(enemy)) {
      fail('hidden credits');
    }
    for (final option in view.legal) {
      choices++;
      if (price(option) > p.credits || price(option) > p.capacity) {
        fail('choice ${option.toJson()}');
      }
      if (option is CallReserve &&
          (!p.reserve || p.credits + held >= p.capacity)) {
        fail('reserve');
      }
    }
    for (final option in view.afterReserve) {
      projected++;
      if (!p.reserve ||
          p.credits + held >= p.capacity ||
          option is CallReserve ||
          price(option) > p.credits + 1 ||
          price(option) > p.capacity) {
        fail('projection');
      }
    }
    for (final q in [next.a, next.b]) {
      if (q.credits < 0 ||
          q.credits + _held(q) > q.capacity ||
          q.capacity > creditLimit) {
        fail('balance');
      }
    }
    final cost = price(action);
    if (cost > p.credits || cost > p.capacity) fail('payment');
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
    final released = action is Disarm ? rules[p.secrets[action.index]].cost : 0;
    final reserve = action is CallReserve ? 1 : 0;
    if (p.credits - cost + replenished + released + reserve !=
        next.player(side).credits) {
      fail('unaccounted change');
    }
    if (action is EndTurn && next.winner == null) {
      final entered = next.player(side.other);
      final expected = (enemy.capacity + 1).clamp(0, creditLimit);
      if (entered.capacity != expected) fail('turn reset');
    }
  }

  @override
  String toString() =>
      'Checked $actions actions, $plays plays ($counters counters), '
      '$operations operations, $reserves reserves, $supplies positive effects, '
      '$choices choices, $projected projected choices';
}
