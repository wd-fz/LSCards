import 'dart:math' show max, min;

import '../models/cards.dart';
import '../models/match.dart';

/// 指挥点只有一个账本。已激活的反制占用额度，撤回时原额返还。
/// 补给只能填补已花费的空缺，不能借反制的空缺再次补满。
final class CreditBalance {
  CreditBalance._(this.available, this.visible, this.limit, this.canReserve);

  factory CreditBalance(
    Commander p,
    RuleBook rules, {
    int pending = 0,
    bool legacy = false,
  }) {
    final held = p.secrets.fold<int>(
      pending,
      (sum, id) => sum + rules[id].cost,
    );
    // 仅用于核验旧版回放中已经发生的动作。
    if (legacy) {
      final limit = max(creditLimit, max(p.capacity, p.credits));
      return CreditBalance._(
        p.credits,
        min(p.credits + held, limit),
        limit,
        p.reserve && p.credits < creditLimit,
      );
    }
    final limit = max(0, p.capacity - held);
    final available = p.credits.clamp(0, limit).toInt();
    return CreditBalance._(
      available,
      min(available + held, p.capacity),
      limit,
      p.reserve && available < limit,
    );
  }

  final int available, visible, limit;
  final bool canReserve;

  int change(int delta) => (available + delta).clamp(0, limit).toInt();
}
