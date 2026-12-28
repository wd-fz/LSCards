part of 'language.dart';

/// Evaluation is intentionally value-only. A script cannot hold references
/// to a mutable engine, a pack file, a timer, storage or another VM instance.
final class _Machine {
  _Machine(this.code, this.host);
  final CardScript code;
  final ScriptHost host;
  Map<String, Object?> _locals = {};
  int _calls = 0;

  Object? run(ScriptHandler h) {
    host.step(h.offset);
    try {
      return _block(h._body)?.value;
    } on _ScriptEnd {
      return null;
    }
  }

  // Function calls use independent scopes. Block declarations are unique
  // relative to enclosing scopes, so only their own locals have to be removed.
  _Flow? _block(List<_Stmt> statements) {
    final names = <String>[];
    try {
      for (final st in statements) {
        if (host.stopped) return const _Flow(_Op.result);
        final offset = st.token.offset;
        host.step(offset);
        final name = st.name?.word;
        final arg = st.expression == null ? null : eval(st.expression!);
        if (host.stopped) return const _Flow(_Op.result);
        host.step(offset);
        switch (st.op) {
          case _Op.bind:
            names.add(name!);
            _locals[name] = arg;
            host.note(offset, name, arg);
          case _Op.assign:
            final op = st.token.word;
            final value = op == '=' ? arg : _binary(op[0], _locals[name], arg);
            _locals[name!] = value;
            host.note(offset, name, value);
          case _Op.evaluate:
            break;
          case _Op.branch:
            host.note(offset, 'if', arg);
            final flow = _block(arg == true ? st.thenDo : st.otherwise);
            if (flow != null) return flow;
          case _Op.each || _Op.repeat:
            final items = st.op == _Op.each ? arg as List<Object?> : null;
            final n = items?.length ?? arg as int;
            if (n > CardScript.maxIterations) {
              throw const Exhausted('script.loop');
            }
            for (var i = 0; i < n && !host.stopped; i++) {
              host.step(offset);
              if (name != null) {
                _locals[name] = items![i];
                host.note(offset, name, items[i]);
              } else {
                host.note(offset, 'repeat', i + 1);
              }
              final flow = _block(st.thenDo);
              if (flow?.op == _Op.stop) break;
              if (flow?.op == _Op.result) return flow;
            }
            if (name != null) _locals.remove(name);
          case _Op.next || _Op.stop:
            return _Flow(st.op);
          case _Op.result:
            host.note(offset, 'return', arg);
            return _Flow(_Op.result, arg);
        }
      }
      return null;
    } finally {
      for (final key in names) {
        _locals.remove(key);
      }
    }
  }

  Object? eval(_Expr e) {
    final name = e.name;
    final offset = e.token.offset;
    host.step(offset);
    switch (e.form) {
      case _Form.literal:
        return switch (e.token.kind) {
          _TokenKind.number => int.parse(name),
          _TokenKind.text => name,
          _ => name == 'true',
        };
      case _Form.variable:
        return _locals.containsKey(name) ? _locals[name] : host.read(name);
      case _Form.member:
        final obj = eval(e.args.first);
        if (obj is List<Object?>) {
          return name == 'empty' ? obj.isEmpty : obj.length;
        }
        return host.property(obj, name);
      case _Form.unary:
        final v = eval(e.args.first);
        return name == '!' ? !(v as bool) : _int(-(v as int));
      case _Form.binary:
        final left = eval(e.args.first);
        if (name == '&&' && left == false) return false;
        if (name == '||' && left == true) return true;
        final right = eval(e.args[1]);
        host.step(offset);
        return _binary(name, left, right);
      case _Form.call:
        final args = e.args.map(eval).toList();
        host.step(offset);
        final function = code._functions[name];
        if (function != null) {
          if (++_calls > 12) throw const Exhausted('script.calls');
          final parent = _locals;
          _locals = {
            for (final (i, p) in function.parameters.indexed)
              p.$1.word: args[i],
          };
          try {
            return _block(function.body)?.value;
          } finally {
            _locals = parent;
            _calls--;
          }
        }
        switch (name) {
          case 'abs':
            return _int((args[0] as int).abs());
          case 'min':
            return min(args[0] as int, args[1] as int);
          case 'max':
            return max(args[0] as int, args[1] as int);
          case 'clamp':
            final a = args[1] as int, b = args[2] as int;
            return (args[0] as int).clamp(min(a, b), max(a, b));
          case 'at':
            final items = args[0] as List<Object?>, index = args[1] as int;
            return index >= 0 && index < items.length ? items[index] : null;
          case 'trace':
            host.note(offset, 'trace', args[0]);
            return null;
          default:
            final value = host.call(name, args);
            if (host.stopped) throw const _ScriptEnd();
            if (ScriptApi.functions[name]?.pure == false) {
              host.note(offset, name, value ?? args);
            }
            return value;
        }
    }
  }

  // Cap each intermediate value so even a*b has exactly the same integer
  // representation in a JavaScript fallback build, Wasm and native Dart.
  static int _int(int n) => n.clamp(-CardScript.maxInt, CardScript.maxInt);
  Object _binary(String op, Object? a, Object? b) {
    if (op == '==') return host.equal(a, b);
    if (op == '!=') return !host.equal(a, b);
    if (op == '&&' || op == '||') {
      return b!; // left side was short-circuited above
    }
    final n = a as int, k = b as int;
    if ((op == '/' || op == '%') && k == 0) {
      throw const Exhausted('script.zero');
    }
    return switch (op) {
      '+' => _int(n + k),
      '-' => _int(n - k),
      '*' => _int(n * k),
      '/' => _int(n ~/ k),
      '%' => _int(n % k),
      '<' => n < k,
      '<=' => n <= k,
      '>' => n > k,
      '>=' => n >= k,
      _ => throw const Exhausted('script.operator'),
    };
  }
}

final class _Flow {
  const _Flow(this.op, [this.value]);
  final _Op op;
  final Object? value;
}

final class _ScriptEnd implements Exception {
  const _ScriptEnd();
}
