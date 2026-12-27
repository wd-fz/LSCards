import 'dart:math' show max, min;

import '../models/cards.dart';
import '../models/match.dart';

enum CreditRules { v2, slotBound, current }

/// 已激活的反制已经扣费，不再占用补给额度。
/// 槽数只决定下回合补满多少，不限制本回合的补给。
final class CreditBalance {
  CreditBalance._(this.available, this.visible, this.limit, this.canReserve);

  factory CreditBalance(
    Commander p,
    RuleBook rules, {
    int pending = 0,
    CreditRules edition = CreditRules.current,
  }) {
    final held = p.secrets.fold<int>(
      pending,
      (sum, id) => sum + rules[id].cost,
    );
    // 仅用于核验旧版回放中已经发生的动作。
    if (edition == CreditRules.v2) {
      final limit = max(naturalCreditLimit, max(p.capacity, p.credits));
      return CreditBalance._(
        p.credits,
        min(p.credits + held, limit),
        limit,
        p.reserve && p.credits < naturalCreditLimit,
      );
    }
    if (edition == CreditRules.current) {
      final available = p.credits.clamp(0, creditLimit);
      final hidden = max(0, held - p.coveredCost);
      return CreditBalance._(
        available,
        min(available + hidden, creditLimit),
        creditLimit,
        p.reserve && available < creditLimit,
      );
    }
    final ceiling = p.capacity;
    final limit = max(0, ceiling - held);
    final available = p.credits.clamp(0, limit).toInt();
    return CreditBalance._(
      available,
      min(available + held, ceiling),
      limit,
      p.reserve && available < limit,
    );
  }

  final int available, visible, limit;
  final bool canReserve;

  // Public and actual balances can reach the limit at different times. Once
  // both are full, the next public payment must reduce both by the same amount.
  int visibleChange(int delta) =>
      (visible + delta).clamp(0, creditLimit) - visible;

  int change(int delta) => (available + delta).clamp(0, limit).toInt();
}
