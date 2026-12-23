/// Scoped to a whole player action, including any nested summons and deaths.
final class ExecutionBudget {
  ExecutionBudget({required this.maxDepth, required int steps}) : _left = steps;
  final int maxDepth;
  int _left;

  void spend(int depth, [int work = 1]) {
    if (depth > maxDepth) throw const Exhausted('budget.depth');
    _left -= work;
    if (_left < 0) throw const Exhausted('budget.steps');
  }
}

final class Exhausted implements Exception {
  const Exhausted(this.code);
  final String code;
}
