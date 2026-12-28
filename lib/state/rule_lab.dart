import '../core/core.dart';
import '../pack/kpack.dart';
import 'sandbox.dart';

final class TrialStep {
  const TrialStep(this.before, this.action, this.result, this.trace);
  final MatchState before;
  final GameAction action;
  final Transition result;
  final List<RuleTrace> trace;
}

/// A private, short undo stack. Both players' actions are supplied by the
/// designer. The same legal moves, transactions and RNG drive real battles.
final class RuleLab {
  RuleLab(this.board) : engine = GameEngine(board.pack.rules);
  final TrialBoard board;
  final GameEngine engine;
  KPack get pack => board.pack;
  final _history = <TrialStep>[];
  final _future = <TrialStep>[];
  static const historyLimit = 40;
  TrialStep? get last => _history.lastOrNull;
  MatchState? _oldest;
  MatchState get state => last?.result.state ?? _oldest ?? board.state;
  bool get canUndo => _history.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;
  bool get canReset => canUndo || canRedo || _oldest != null;
  void reset() {
    _oldest = null;
    _future.clear();
    _history.clear();
  }

  void undo() {
    if (canUndo) _future.add(_history.removeLast());
  }

  void redo() {
    if (canRedo) _history.add(_future.removeLast());
  }

  TrialStep perform(GameAction action) {
    final trace = <RuleTrace>[];
    final before = state;
    final result = engine.apply(
      before,
      before.active,
      action,
      trialTrace: trace,
    );
    final step = TrialStep(before, action, result, List.unmodifiable(trace));
    // Branching from an earlier position invalidates the former continuation.
    _future.clear();
    // A failed transaction can still explain a recursion or budget limit.
    if (last?.result.accepted == false) _history.removeLast();
    if (_history.length >= historyLimit) {
      _oldest = _history.removeAt(0).result.state;
    }
    _history.add(step);
    return step;
  }

  /// Group the legal actions without dropping placement, target or choice.
  /// This avoids a single dropdown with hundreds of almost identical items.
  List<List<GameAction>> get choices {
    final actions = Legality(pack.rules).choices(state, state.active);
    final choices = <String, List<GameAction>>{};
    for (final action in actions) {
      final key = switch (action) {
        Play(:final index) => 'card.$index',
        Advance(:final unit) => 'move.$unit',
        Attack(:final unit) => 'attack.$unit',
        CallReserve() => 'reserve',
        _ => null,
      };
      if (key != null) (choices[key] ??= []).add(action);
    }
    return choices.values.toList();
  }
}

Set<String> trialMarks(CardDef card, {RuleBook? rules}) {
  final names = <String>{
    ...card.program.counters,
    if (rules != null)
      for (final id in rules.closure(card))
        ...rules.keywords[id]!.program.counters,
  };
  void add(Formula? f) {
    if (f?.metric == Metric.marks) names.add(f!.key);
  }

  for (final a in card.abilities) {
    for (final c in a.checks) {
      if (c.test == Predicate.marks) names.add(c.key);
      add(c.measure);
    }
    for (final e in a.effects) {
      if (e.type == EffectType.mark) names.add(e.key);
      add(e.amountFrom);
      add(e.defenseFrom);
      add(e.repeat);
      add(e.selector.takeFrom);
    }
  }
  return names;
}
