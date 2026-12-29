part of 'language.dart';

enum _TokenKind { name, symbol, number, text, end }

final class _Token {
  const _Token(this.kind, this.word, this.offset);
  final _TokenKind kind;
  final String word;
  final int offset;
  Never fail(String message) => throw ScriptProblem(offset, message);
}

final _word = RegExp(r'[a-zA-Z_\u3400-\u9fff][a-zA-Z0-9_\u3400-\u9fff]*');
final _digits = RegExp(r'[0-9]+');
final _space = RegExp(r'\s+');
const _operators = {
  '==',
  '!=',
  '<=',
  '>=',
  '&&',
  '||',
  '+=',
  '-=',
  '*=',
  '/=',
  '%=',
  '->',
};

List<_Token> _scan(String code, {List<_Token>? partial, _BlockIndex? index}) {
  final tokens = partial ?? <_Token>[];
  var pos = 0;
  while (pos < code.length) {
    final start = pos;
    final c = code[pos];
    final gap = _space.matchAsPrefix(code, pos);
    if (gap != null) {
      pos = gap.end;
      continue;
    }
    if (c == '#' || code.startsWith('//', pos)) {
      final end = code.indexOf('\n', pos);
      index?.comment(code, pos, end < 0 ? code.length : end);
      pos = end < 0 ? code.length : end + 1;
      continue;
    }
    if (tokens.length >= CardScript.maxTokens) {
      throw ScriptProblem(pos, '脚本过长，最多允许 4,096 个符号。');
    }
    final word = _word.matchAsPrefix(code, pos);
    if (word != null) {
      pos = word.end;
      if (pos - start > 64) throw ScriptProblem(start, '名称不能超过 64 个字符。');
      tokens.add(_Token(_TokenKind.name, word[0]!, start));
      continue;
    }
    final digits = _digits.matchAsPrefix(code, pos);
    if (digits != null) {
      pos = digits.end;
      if (pos - start > 6) throw ScriptProblem(start, '整数必须在 ±999999 以内。');
      tokens.add(_Token(_TokenKind.number, digits[0]!, start));
      continue;
    }
    if (c == '"') {
      pos++;
      while (pos < code.length && code[pos] != '"') {
        if (code[pos] == '\\') pos++;
        pos++;
      }
      if (pos >= code.length) throw ScriptProblem(start, '字符串缺少右双引号。');
      String value;
      try {
        value = jsonDecode(code.substring(start, ++pos)) as String;
      } on FormatException {
        throw ScriptProblem(start, '无效字符串，请检查转义和换行。');
      }
      if (value.length > 128) throw ScriptProblem(start, '字符串最多 128 个字符。');
      tokens.add(_Token(_TokenKind.text, value, start));
      continue;
    }
    final both = code.substring(pos, min(pos + 2, code.length));
    if (_operators.contains(both)) {
      pos += 2;
    } else if ('(){}[]+-*/%<>!.,;:='.contains(c)) {
      pos++;
    } else {
      throw ScriptProblem(start, '不认识这个符号，请使用英文引号和标点。');
    }
    tokens.add(_Token(_TokenKind.symbol, code.substring(start, pos), start));
  }
  tokens.add(_Token(_TokenKind.end, '', code.length));
  return tokens;
}

enum _Form { literal, variable, member, call, binary, unary }

final class _Expr {
  _Expr(this.form, this.token, [this.args = const []]) {
    height = 1;
    for (final a in args) {
      height = max(height, a.height + 1);
    }
    if (height > CardScript.maxDepth) token.fail('表达式嵌套过深，请拆分成局部变量。');
  }
  final _Form form;
  final _Token token;
  final List<_Expr> args;
  late int height;
  String get name => token.word;
}

enum _Op { bind, assign, branch, each, repeat, evaluate, stop, next, result }

final class _Stmt {
  const _Stmt(
    this.op,
    this.token, {
    this.expression,
    this.name,
    this.thenDo = const [],
    this.otherwise = const [],
  });
  final _Op op;
  final _Token token;
  final _Expr? expression;
  final _Token? name;
  final List<_Stmt> thenDo, otherwise;
}

final class _Function {
  const _Function(this.name, this.parameters, this.result, this.body);
  final _Token name;
  final List<(_Token, ScriptType)> parameters;
  final ScriptType result;
  final List<_Stmt> body;
}

final class _Parser {
  _Parser(this.source, {this.index}) : tokens = _scan(source, index: index);
  final _BlockIndex? index;
  final String source;
  final List<_Token> tokens;
  int pos = 0;
  final handlers = <ScriptHandler>[];
  final functions = <String, _Function>{};
  Selector? target;
  _Expr? filter;
  _Token get current => tokens[pos];
  _Token _read() {
    if (current.kind == _TokenKind.end) current.fail('代码未写完。');
    return tokens[pos++];
  }

  bool _is(String s) => current.kind != _TokenKind.text && current.word == s;
  bool _accept(String s) {
    if (!_is(s)) return false;
    _read();
    return true;
  }

  void _expect(String s) {
    if (!_accept(s)) current.fail('这里需要「$s」。');
  }

  _Token _name() {
    if (current.kind != _TokenKind.name) current.fail('这里需要一个名称。');
    return _read();
  }

  void _end() {
    if (_accept(';') || _is('}') || current.kind == _TokenKind.end) return;
    if (source
        .substring(tokens[pos - 1].offset, current.offset)
        .contains('\n')) {
      return;
    }
    current.fail('语句之间请加分号或换行。');
  }

  void _depth(int depth) {
    if (depth > CardScript.maxDepth) current.fail('代码嵌套超过 36 层。');
  }

  void parse() {
    while (current.kind != _TokenKind.end) {
      final start = current.offset;
      if (_accept('target')) {
        if (target != null) current.fail('只能声明一个手选目标。');
        final mode = _name();
        target = ScriptApi.targets[mode.word];
        if (target == null) {
          mode.fail('可选范围为 enemy、ally、unit、any、enemyAll、allyAll。');
        }
        if (_accept('where')) filter = _expr(0);
        _end();
        index?.mark(target!, start, pos, tokens);
      } else if (_accept('fn')) {
        final function = _function();
        final id = function.name;
        if (functions.containsKey(id.word)) id.fail('函数「${id.word}」已定义。');
        if (functions.length >= 32) id.fail('最多定义 32 个函数。');
        functions[id.word] = function;
        index?.mark(function, start, pos, tokens);
      } else if (_accept('on')) {
        final tag = _name();
        if (!ScriptApi.names.contains(tag.word)) {
          tag.fail('没有「${tag.word}」事件，可在事件列表中查找。');
        }
        if (handlers.length >= 32) tag.fail('最多写 32 个事件。');
        var signal = '';
        if (tag.word == 'signal') {
          _expect('(');
          if (current.kind != _TokenKind.text ||
              !ScriptKeyword.validName(current.word)) {
            current.fail('信号名需要 1 至 20 个字符，用双引号包围。');
          }
          signal = _read().word;
          _expect(')');
        }
        if (ScriptApi.queries.contains(tag.word) &&
            handlers.any((h) => h.event == tag.word)) {
          tag.fail('同一返回数值的事件只能定义一次。');
        }
        final condition = _accept('when') ? _expr(0) : null;
        handlers.add(
          ScriptHandler._(tag.word, signal, tag.offset, condition, _block(0)),
        );
        index?.mark(handlers.last, start, pos, tokens);
      } else {
        current.fail('请用 on 声明事件、fn 定义函数或 target 声明目标。');
      }
    }
    // The workshop can assemble declarations before adding their first event.
    // Compilation, validation and play still require a complete program.
    if (index == null &&
        handlers.isEmpty &&
        (target != null || functions.isNotEmpty)) {
      current.fail('需要至少一个 on 事件来执行代码。');
    }
  }

  ScriptType _type({bool voidAllowed = false}) {
    final label = _name();
    for (final t in [_i, _b, _s, _p, _u, _g, if (voidAllowed) _v]) {
      if (label.word == t.label) return t;
    }
    label.fail('类型可选 int、bool、text、player、unit 和 units。');
  }

  _Function _function() {
    final id = _name();
    _expect('(');
    final args = <(_Token, ScriptType)>[];
    if (!_is(')')) {
      do {
        final name = _name();
        if (args.length >= 12) name.fail('函数最多接收 12 个参数。');
        args.add((name, _accept(':') ? _type() : _i));
      } while (_accept(','));
    }
    _expect(')');
    final result = (_accept(':') || _accept('->'))
        ? _type(voidAllowed: true)
        : _v;
    return _Function(id, args, result, _block(0));
  }

  List<_Stmt> _block(int depth) {
    _depth(depth);
    final start = current.offset;
    _expect('{');
    final statements = <_Stmt>[];
    while (!_accept('}')) {
      if (current.kind == _TokenKind.end) current.fail('代码块缺少右大括号。');
      statements.add(_statement(depth + 1));
    }
    index?.mark(statements, start, pos, tokens);
    return statements;
  }

  _Stmt _statement(int depth) {
    final start = current.offset;
    final stmt = _parseStatement(depth);
    index?.mark(stmt, start, pos, tokens);
    return stmt;
  }

  _Stmt _parseStatement(int depth) {
    _depth(depth);
    final start = current;
    if (_accept('if')) {
      final test = _expr(0);
      final yes = _block(depth);
      final no = !_accept('else')
          ? <_Stmt>[]
          : _is('if')
          ? [_statement(depth + 1)]
          : _block(depth);
      return _Stmt(
        _Op.branch,
        start,
        expression: test,
        thenDo: yes,
        otherwise: no,
      );
    }
    if (_accept('for')) {
      final wrap = _accept('(');
      final name = _name();
      _expect('in');
      final group = _expr(0);
      if (wrap) _expect(')');
      return _Stmt(
        _Op.each,
        start,
        name: name,
        expression: group,
        thenDo: _block(depth),
      );
    }
    if (_accept('repeat')) {
      return _Stmt(
        _Op.repeat,
        start,
        expression: _expr(0),
        thenDo: _block(depth),
      );
    }
    final _Stmt statement;
    if (_accept('let') || _accept('var')) {
      final local = _name();
      _expect('=');
      statement = _Stmt(_Op.bind, start, name: local, expression: _expr(0));
    } else if (_accept('return')) {
      final bare = _is(';') || _is('}');
      statement = _Stmt(_Op.result, start, expression: bare ? null : _expr(0));
    } else if (_accept('continue') || _accept('break')) {
      statement = _Stmt(start.word == 'break' ? _Op.stop : _Op.next, start);
    } else if (current.kind == _TokenKind.name &&
        tokens[pos + 1].kind == _TokenKind.symbol &&
        const {
          '=',
          '+=',
          '-=',
          '*=',
          '/=',
          '%=',
        }.contains(tokens[pos + 1].word)) {
      final name = _read();
      final op = _read();
      statement = _Stmt(_Op.assign, op, name: name, expression: _expr(0));
    } else {
      statement = _Stmt(_Op.evaluate, start, expression: _expr(0));
    }
    _end();
    return statement;
  }

  static const _priority = {
    '||': 1,
    '&&': 2,
    '==': 3,
    '!=': 3,
    '<': 4,
    '<=': 4,
    '>': 4,
    '>=': 4,
    '+': 5,
    '-': 5,
    '*': 6,
    '/': 6,
    '%': 6,
  };

  _Expr _expr(int depth, [int minimum = 1]) {
    _depth(depth);
    final first = _read();
    _Expr left;
    if (first.kind == _TokenKind.text ||
        first.kind == _TokenKind.number ||
        first.word == 'true' ||
        first.word == 'false') {
      left = _Expr(_Form.literal, first);
    } else if (first.word == '(') {
      left = _expr(depth + 1);
      _expect(')');
    } else if (first.word == '!' || first.word == '-') {
      left = _Expr(_Form.unary, first, [_expr(depth + 1, 7)]);
    } else if (first.kind == _TokenKind.name) {
      if (_accept('(')) {
        final args = <_Expr>[];
        if (!_is(')')) {
          do {
            args.add(_expr(depth + 1));
          } while (_accept(','));
        }
        _expect(')');
        left = _Expr(_Form.call, first, args);
      } else {
        left = _Expr(_Form.variable, first);
      }
    } else {
      first.fail('这里需要变量、数字或函数调用。');
    }
    while (true) {
      index?.mark(left, first.offset, pos, tokens);
      if (_accept('.')) {
        left = _Expr(_Form.member, _name(), [left]);
        continue;
      }
      if (_accept('[')) {
        final offset = tokens[pos - 1].offset;
        left = _Expr(_Form.call, _Token(_TokenKind.name, 'at', offset), [
          left,
          _expr(depth + 1),
        ]);
        _expect(']');
        continue;
      }
      final p = current.kind == _TokenKind.symbol
          ? _priority[current.word]
          : null;
      if (p == null || p < minimum) break;
      final token = _read();
      left = _Expr(_Form.binary, token, [left, _expr(depth + 1, p + 1)]);
    }
    return left;
  }
}
