part of 'language.dart';

/// Use the parsed selectors, never a text search. Comments, a keyword's
/// handlers and calls from later turns cannot cause a deployment preview.
Iterable<({Effect effect, bool uncertain})> _orderHints(
  CardScript program,
) sync* {
  if (!program.valid || !program.handles('deploy')) return;
  const selectors = {
    'hq': Selector(Target.ownHq),
    'enemyHQ': Selector(Target.enemyHq),
    'allies': Selector(Target.allAllies),
    'others': Selector(Target.allAllies),
    'enemies': Selector(Target.allEnemies),
    'board': Selector(Target.all),
  };
  Selector? selector(_Expr expr, Map<String, Selector> scope) {
    if (expr.form == _Form.variable) {
      if (expr.name == 'target') return program.target;
      return scope[expr.name] ?? selectors[expr.name];
    }
    if (expr.form == _Form.member) {
      final who = expr.args.first;
      if (who.form != _Form.variable) return null;
      return switch ((who.name, expr.name)) {
        ('me', 'hq') => selectors['hq'],
        ('foe', 'hq') => selectors['enemyHQ'],
        ('me', 'units') => selectors['allies'],
        ('foe', 'units') => selectors['enemies'],
        _ => null,
      };
    }
    if (expr.form == _Form.call && expr.name == 'pick') {
      return switch (selector(expr.args.first, scope)?.target) {
        Target.allEnemies => const Selector(Target.randomEnemy),
        Target.allAllies => const Selector(Target.randomAlly),
        _ => null,
      };
    }
    return null;
  }

  Iterable<({Effect effect, bool uncertain})> walk(
    List<_Stmt> body,
    Map<String, Selector> scope,
    bool conditional,
  ) sync* {
    for (final statement in body) {
      final expr = statement.expression;
      if (statement.op == _Op.each && expr != null) {
        final group = selector(expr, scope);
        if (group != null) {
          yield* walk(statement.thenDo, {
            ...scope,
            statement.name!.word: group,
          }, conditional || scope.isNotEmpty);
        }
        continue;
      }
      if (statement.op == _Op.branch || statement.op == _Op.repeat) {
        yield* walk(statement.thenDo, scope, true);
        yield* walk(statement.otherwise, scope, true);
        continue;
      }
      if (statement.op != _Op.evaluate ||
          expr == null ||
          expr.form != _Form.call) {
        continue;
      }
      final type = switch (expr.name) {
        'damage' => EffectType.damage,
        'blast' => EffectType.volley,
        'destroy' => EffectType.destroy,
        'suppress' => EffectType.suppress,
        'immune' => EffectType.immunity,
        _ => null,
      };
      if (type == null) continue;
      final subject = expr.args.first;
      final target = selector(subject, scope);
      if (target == null) continue;
      final value = expr.args.length == 1 ? null : expr.args[1];
      final amount = value == null
          ? 1
          : value.form == _Form.literal
          ? int.tryParse(value.name)
          : null;
      yield (
        effect: Effect(type, selector: target, amount: amount ?? 1),
        // A loop can hit one fixed target multiple times, or not at all.
        uncertain:
            conditional ||
            amount == null ||
            scope.isNotEmpty &&
                (subject.form != _Form.variable ||
                    !scope.containsKey(subject.name)),
      );
    }
  }

  for (final handler in program.handlers) {
    if (handler.event == 'deploy') {
      yield* walk(handler._body, const {}, handler.conditional);
    }
  }
}
