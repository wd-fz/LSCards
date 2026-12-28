part of 'language.dart';

final class _Check {
  _Check(this.parser);
  final _Parser parser;
  final references = <ScriptReference>[];
  final calls = <String>{};
  final _checking = <String>{};
  final _checked = <String, Set<String>>{};
  Set<String> _effects = {};
  // Track reads along the same call graph as effects. Entry previews only
  // have a formation, including HQs, and must agree on mobile, AI and Web.
  String? get _mutation =>
      _effects.where((s) => !s.startsWith('@')).firstOrNull;

  void _entry(String event, int offset) {
    if (event != 'entry') return;
    final access = _effects.where((s) => s.startsWith('@')).firstOrNull;
    if (access != null) {
      throw ScriptProblem(
        offset,
        '入场预览只能读取场上状态，读取「${access.substring(1)}」请用 deploy。',
      );
    }
  }

  static const reserved = {
    'on',
    'fn',
    'when',
    'let',
    'var',
    'if',
    'else',
    'break',
    'continue',
    'for',
    'in',
    'where',
    'repeat',
    'true',
    'false',
    'return',
  };

  void check() {
    for (final f in parser.functions.values) {
      _validLocal(f.name, function: true);
    }
    for (final f in parser.functions.values) {
      _function(f);
    }
    if (parser.filter case final filter?) {
      _pure(filter);
    }
    for (final h in parser.handlers) {
      if (h.signal.isNotEmpty) {
        references.add(
          ScriptReference(ScriptRefType.signal, h.signal, h.offset),
        );
      }
      if (h._when case final condition?) {
        _pure(condition);
        _entry(h.event, condition.token.offset);
      }
      final query = ScriptApi.queries.contains(h.event);
      _effects = {};
      final returns = _block(h._body, {}, 0, query ? _i : _v);
      if (query && !returns) {
        throw ScriptProblem(h.offset, '${h.event} 的每条执行路径都要返回整数。');
      }
      _entry(h.event, h.offset);
      if (query && _mutation != null) {
        throw ScriptProblem(h.offset, '${h.event} 只计算数值，不能调用 $_mutation。');
      }
      if (_effects.contains('cancel') &&
          !const {'enemyPlay', 'enemyAttack'}.contains(h.event)) {
        throw ScriptProblem(
          h.offset,
          'cancel 只适用于 enemyPlay 或 enemyAttack 反制。',
        );
      }
      if (_effects.contains('redirect') && h.event != 'beforeHqHurt') {
        throw ScriptProblem(h.offset, 'redirect 只适用于 beforeHqHurt 反制。');
      }
    }
  }

  void _pure(_Expr expression) {
    _effects = {};
    _expect(expression, _type(expression, {}), _b);
    if (_mutation != null) {
      expression.token.fail('条件必须是只读表达式，不能调用 $_mutation。');
    }
  }

  void _validLocal(_Token name, {bool function = false}) {
    if (reserved.contains(name.word) ||
        ScriptApi.variables.containsKey(name.word) ||
        ScriptApi.functions.containsKey(name.word) ||
        !function && parser.functions.containsKey(name.word)) {
      name.fail('「${name.word}」已经有其他用途，请换一个名称。');
    }
  }

  Set<String> _function(_Function f) {
    final key = f.name.word;
    if (_checked.containsKey(key)) return _checked[key]!;
    if (!_checking.add(key)) f.name.fail('函数「$key」递归调用了自己，请改用有界循环。');
    if (_checking.length > 12) f.name.fail('函数调用不能超过 12 层。');
    final outer = _effects;
    _effects = {};
    final vars = <String, ScriptType>{};
    for (final (param, type) in f.parameters) {
      _validLocal(param);
      if (vars.containsKey(param.word)) param.fail('参数名重复。');
      vars[param.word] = type;
    }
    final returns = _block(f.body, vars, 0, f.result);
    if (f.result != _v && !returns) {
      f.name.fail('函数「$key」的每条执行路径都要返回 ${f.result.label}。');
    }
    _checking.remove(key);
    _checked[key] = _effects;
    _effects = outer;
    return _checked[key]!;
  }

  void _expect(_Expr e, ScriptType actual, ScriptType expected) {
    if (!expected.accepts(actual)) {
      e.token.fail('需要 ${expected.label}，得到 ${actual.label}。');
    }
  }

  bool _block(
    List<_Stmt> statements,
    Map<String, ScriptType> outer,
    int loops,
    ScriptType result, [
    Set<String> inherited = const {},
  ]) {
    final vars = {...outer};
    final readOnly = {...inherited};
    var terminal = false, returns = false;
    void add(_Token name, ScriptType type) {
      _validLocal(name);
      if (vars.containsKey(name.word)) name.fail('变量「${name.word}」重复声明。');
      vars[name.word] = type;
    }

    for (final statement in statements) {
      if (terminal) statement.token.fail('这里的语句永远不会执行。');
      final e = statement.expression;
      final type = e == null ? _v : _type(e, vars);
      switch (statement.op) {
        case _Op.bind:
          if (type == _v) statement.token.fail('这个操作没有可保存的返回值。');
          add(statement.name!, type);
          if (statement.token.word == 'let') readOnly.add(statement.name!.word);
        case _Op.assign:
          final name = statement.name!;
          if (readOnly.contains(name.word)) {
            name.fail('「${name.word}」由 let 定义，需要赋值时请改用 var。');
          }
          final expected = vars[name.word];
          if (expected == null) name.fail('只能给已声明的局部变量赋值。');
          _expect(e!, type, expected);
          if (statement.token.word != '=') _expect(e, type, _i);
          _zero(statement.token, e);
        case _Op.evaluate:
          if (e!.form != _Form.call) e.token.fail('独立语句需要调用函数或给变量赋值。');
        case _Op.branch:
          _expect(e!, type, _b);
          final left = _block(statement.thenDo, vars, loops, result, readOnly);
          final right = _block(
            statement.otherwise,
            vars,
            loops,
            result,
            readOnly,
          );
          terminal = returns = left && right;
        case _Op.each || _Op.repeat:
          if (statement.op == _Op.each) {
            _expect(e!, type, _g);
            add(statement.name!, _u);
          } else {
            _expect(e!, type, _i);
            if (e.form == _Form.literal &&
                int.parse(e.name) > CardScript.maxIterations) {
              e.token.fail('一次最多重复 64 次。');
            }
          }
          _block(statement.thenDo, vars, loops + 1, result, readOnly);
          if (statement.name != null) vars.remove(statement.name!.word);
        case _Op.stop || _Op.next:
          if (loops == 0) statement.token.fail('break 和 continue 只能在循环里使用。');
          terminal = true;
        case _Op.result:
          if (e != null) {
            if (result == _v) e.token.fail('这个事件或函数不能返回值。');
            _expect(e, type, result);
          } else if (result != _v) {
            statement.token.fail('请返回 ${result.label}。');
          }
          terminal = returns = true;
      }
    }
    return returns;
  }

  void _zero(_Token op, _Expr right) {
    if (const {'/', '%', '/=', '%='}.contains(op.word) &&
        right.form == _Form.literal &&
        right.token.kind == _TokenKind.number &&
        int.parse(right.name) == 0) {
      right.token.fail('除数不能是 0。');
    }
  }

  ScriptType _type(_Expr e, Map<String, ScriptType> vars) {
    final name = e.name;
    final types = e.args.map((a) => _type(a, vars)).toList();
    void expect(int index, ScriptType type) =>
        _expect(e.args[index], types[index], type);
    switch (e.form) {
      case _Form.literal:
        return switch (e.token.kind) {
          _TokenKind.text => _s,
          _TokenKind.number => _i,
          _ => _b,
        };
      case _Form.variable:
        if (const {
          'turn',
          'active',
          'source',
          'target',
          'playedId',
          'playedKind',
        }.contains(name)) {
          _effects.add('@$name');
        }
        return vars[name] ??
            ScriptApi.variables[name] ??
            e.token.fail('找不到变量「$name」。');
      case _Form.member:
        calls.add('.$name');
        final type = types.single;
        if (type == _p &&
            !const {'other', 'units', 'hq', 'front'}.contains(name)) {
          _effects.add('@player.$name');
        }
        return ScriptApi.properties[type]?[name] ??
            e.token.fail('${type.label} 没有「$name」属性。');
      case _Form.unary:
        final type = name == '!' ? _b : _i;
        expect(0, type);
        return type;
      case _Form.binary:
        if (name == '==' || name == '!=') {
          if (types.first == _v || types.first == _g) {
            e.token.fail('只能比较两个同类型的值，列表请比较长度。');
          }
          expect(1, types.first);
          return _b;
        }
        if (name == '&&' || name == '||') {
          expect(0, _b);
          expect(1, _b);
          return _b;
        }
        expect(0, _i);
        expect(1, _i);
        _zero(e.token, e.args[1]);
        return const {'>=', '>', '<=', '<'}.contains(name) ? _b : _i;
      case _Form.call:
        final supplied = parser.functions[name];
        if (supplied != null) {
          if (supplied.parameters.length != e.args.length) {
            e.token.fail('函数「$name」需要 ${supplied.parameters.length} 个参数。');
          }
          for (final (i, param) in supplied.parameters.indexed) {
            expect(i, param.$2);
          }
          _effects.addAll(_function(supplied));
          return supplied.result;
        }
        final builtin = ScriptApi.functions[name];
        if (builtin == null) e.token.fail('找不到函数「$name」。');
        calls.add(name);
        if (!builtin.pure) _effects.add(name);
        if (name == 'get' && types.firstOrNull == _p) {
          _effects.add('@get(player)');
        }
        if (types.length > builtin.parameters.length ||
            types.length < builtin.parameters.length - builtin.optional) {
          e.token.fail('参数数量不对，请使用 ${builtin.signature(name)}。');
        }
        for (var i = 0; i < types.length; i++) {
          expect(i, builtin.parameters[i]);
        }
        if (builtin.ref case final kind?) {
          final ref = e.args[builtin.refIndex];
          if (ref.form != _Form.literal) ref.token.fail('编号或计数名称需要双引号包围的固定文本。');
          if ((kind == _state || kind == ScriptRefType.signal) &&
              !ScriptKeyword.validName(ref.name)) {
            ref.token.fail('计数或信号名称需要 1 至 20 个字符，首尾不能有空格。');
          }
          if (kind == _key && !ScriptKeyword.identifier.hasMatch(ref.name)) {
            ref.token.fail('无效的词条编号。');
          }
          if (name == 'activate' &&
              Trait.values.any(
                (t) => t.name == ref.name && t != Trait.resistance,
              )) {
            ref.token.fail('只有自定义词条和抵抗可以主动触发。');
          }
          if (const {'grant', 'remove'}.contains(name) &&
              const {'captured', 'cooperation', 'veteran'}.contains(ref.name)) {
            ref.token.fail('不能直接改变这个系统词条。');
          }
          references.add(ScriptReference(kind, ref.name, ref.token.offset));
        }
        return builtin.result;
    }
  }
}
