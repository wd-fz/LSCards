part of '../engine/engine.dart';

/// Diagnostic output only for a local workshop trial. Never sent to a peer or
/// added to a player's view, event stream, save file or replay.
enum RuleInput { condition, repeat, amount, defense, take }

enum RuleStage {
  script,
  checked,
  condition,
  limited,
  waiting,
  zero,
  resolved,
  measured,
}

final class RuleTrace {
  const RuleTrace(
    this.stage,
    this.card,
    this.ability,
    this.step,
    this.trigger, {
    required this.skill,
    required this.granted,
    this.script,
    this.effect,
    this.targets = const [],
    this.formula,
    this.field,
    this.input,
    this.value,
    this.check,
    this.passed,
  });
  final RuleStage stage;
  final ({
    String event,
    String keyword,
    int offset,
    int line,
    int column,
    String operation,
    String display,
  })?
  script;
  final String card, skill;
  final bool granted;
  final int ability, step;
  final Trigger trigger;
  final Effect? effect;
  final List<({String card, int uid})> targets;
  final Formula? formula;
  final RuleInput? field;
  final int? input, value;
  final Check? check;
  final bool? passed;
}

extension _Tracing on _Resolution {
  void record(
    _Context ctx,
    Ability a,
    RuleStage stage, {
    Effect? effect,
    List<Piece> targets = const [],
    Check? check,
    bool? passed,
    Formula? formula,
    RuleInput? field,
    int? input,
    int? value,
  }) {
    final card = ctx.executing;
    if (trace == null || card == null) return;
    trace!.add(
      RuleTrace(
        stage,
        card.id,
        card.abilities.indexOf(a) + 1,
        ctx.step,
        a.trigger,
        skill: a.skill,
        granted: a.granted,
        effect: effect,
        check: check,
        passed: passed,
        formula: formula,
        field: field,
        input: input,
        value: value,
        targets: List.unmodifiable(
          targets.map((p) => (card: p.cardId, uid: p.uid)),
        ),
      ),
    );
  }
}
