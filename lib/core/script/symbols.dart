part of 'language.dart';

/// Best-effort completions for an unfinished source file. Reuse the real
/// scanner so comments, escaped strings and braces inside them never introduce
/// symbols. This index has no part in validation, dispatch or serialization.
final class ScriptSymbols {
  ScriptSymbols.before(String prefix) {
    if (prefix.length > CardScript.maxBytes) return;
    final tokens = <_Token>[];
    try {
      _scan(prefix, partial: tokens);
    } on ScriptProblem catch (issue) {
      if (prefix.startsWith('"', issue.offset)) quote = issue.offset + 1;
    }
    _Token? token(int i) => i < 0 || i >= tokens.length ? null : tokens[i];
    String word(int i) {
      final t = token(i);
      return t == null || t.kind == _TokenKind.text ? '' : t.word;
    }

    bool named(int i) => token(i)?.kind == _TokenKind.name;
    ScriptType? type(String id) =>
        ScriptType.values.where((t) => t.label == id).firstOrNull;
    final blocks = [<String, ScriptType?>{}];
    final args = <String, ScriptType?>{};
    final calls = <({String name, int index})>[];
    ScriptRefType? reference() {
      if (calls.isEmpty) return null;
      final call = calls.last;
      if (call.name == 'signal' && call.index == 0) return ScriptRefType.signal;
      final api = ScriptApi.functions[call.name];
      return api?.refIndex == call.index ? api?.ref : null;
    }

    for (var i = 0; i < tokens.length; i++) {
      final next = word(i + 1);
      switch (word(i)) {
        case 'fn' when named(i + 1) && word(i + 2) == '(':
          args.clear();
          var j = i + 3;
          while (named(j)) {
            final param = word(j++);
            if (word(j) == ':') {
              args[param] = type(word(j + 1));
              j += 2;
            } else {
              args[param] = _i;
            }
            if (word(j) != ',') break;
            j++;
          }
          if (word(j) != ')') continue;
          final result = const {':', '->'}.contains(word(j + 1))
              ? type(word(j + 2))
              : _v;
          final parameters = [
            for (final arg in args.entries)
              '${arg.key}: ${arg.value?.label ?? '?'}',
          ];
          functions[next] = (
            label:
                '$next(${parameters.join(', ')})${result == null || result == _v ? '' : ' → ${result.label}'}',
            hasArgs: args.isNotEmpty,
            result: result,
          );
        case '{':
          blocks.add({...args});
          args.clear();
        case '}':
          if (blocks.length > 1) blocks.removeLast();
          args.clear();
        case 'for':
          final start = i + (next == '(' ? 2 : 1);
          if (named(start)) args[word(start)] = _u;
        case 'let' || 'var' when named(i + 1) && word(i + 2) == '=':
          final initial = word(i + 3);
          var hint =
              ScriptApi.variables[initial] ??
              ScriptApi.functions[initial]?.result ??
              functions[initial]?.result;
          if (hint == _g && word(i + 4) == '[') hint = _u;
          blocks.last[next] = hint;
        case '(':
          calls.add((name: word(i - 1), index: 0));
        case ',' when calls.isNotEmpty:
          final call = calls.removeLast();
          calls.add((name: call.name, index: call.index + 1));
        case ')' when calls.isNotEmpty:
          calls.removeLast();
        default:
          if (reference() case final ref?
              when tokens[i].kind == _TokenKind.text) {
            literals.putIfAbsent(ref, () => {}).add(tokens[i].word);
          }
      }
    }
    if (quote != null) expected = reference();
    for (final block in blocks) {
      locals.addAll(block);
    }
  }

  int? quote;
  ScriptRefType? expected;
  final locals = <String, ScriptType?>{};
  final functions =
      <String, ({String label, bool hasArgs, ScriptType? result})>{};
  final literals = <ScriptRefType, Set<String>>{};
}
