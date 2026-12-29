part of 'language.dart';

/// Suggestions are tolerant of unfinished programs. The compiler remains the
/// authority for all validation, including transitive effects of functions.
typedef BlockBinding = ({
  ScriptBlock declaration,
  ScriptType type,
  bool writable,
});

final class BlockScope {
  BlockScope._(this.locals, this.header, this.inLoop, this.guard);
  final Map<String, BlockBinding> locals;
  final ScriptBlock? header;
  final bool inLoop, guard;
  bool get pure =>
      guard ||
      header?.kind == BlockKind.target ||
      header?.kind == BlockKind.event &&
          ScriptApi.queries.contains(header?.value);
  ScriptType get result => header?.kind == BlockKind.function
      ? header!.result
      : header?.kind == BlockKind.event &&
            ScriptApi.queries.contains(header?.value)
      ? _i
      : _v;
  Iterable<String> get writable =>
      locals.keys.where((key) => locals[key]!.writable);
  ScriptType typeOf(String symbol) =>
      locals[symbol]?.type ?? ScriptApi.variables[symbol] ?? ScriptType.any;
}

extension BlockTypes on ScriptBlocks {
  /// Walk only enclosing stacks. A variable declared in the other arm of an
  /// if, after this gap, or inside a finished loop is never suggested here.
  BlockScope scope(BlockSlot slot) {
    final path = <BlockSlot>[slot];
    while (true) {
      final parent = location(path.last.parent);
      if (parent == null) break;
      path.add(parent);
    }
    ScriptBlock? header;
    final locals = <String, BlockBinding>{};
    var loop = false, guard = false;
    for (final position in path.reversed) {
      final owner = position.parent;
      if (owner.kind.declaration) {
        header = owner;
        guard = position.input;
        for (final p in owner.parameters) {
          locals[p.name] = (declaration: owner, type: p.type, writable: true);
        }
      }
      if (position.input) continue;
      if (owner.kind == BlockKind.each) {
        locals[owner.name] = (declaration: owner, type: _u, writable: true);
        loop = true;
      }
      if (owner.kind == BlockKind.repeat) loop = true;
      for (final b in position.siblings.take(position.index)) {
        if (b.kind == BlockKind.bind) {
          locals[b.name] = (
            declaration: b,
            type: _type(b.inputs.single, locals),
            writable: b.value == 'var',
          );
        }
      }
    }
    return BlockScope._(locals, header, loop, guard);
  }

  ScriptType _type(ScriptBlock b, Map<String, BlockBinding> locals) {
    final value = b.value;
    return switch (b.kind) {
      BlockKind.number => _i,
      BlockKind.flag => _b,
      BlockKind.text => _s,
      BlockKind.variable =>
        locals[value]?.type ?? ScriptApi.variables[value] ?? ScriptType.any,
      BlockKind.member =>
        ScriptApi.properties[_type(b.inputs.first, locals)]?[value] ??
            ScriptType.any,
      BlockKind.call =>
        functions[value]?.result ??
            ScriptApi.functions[value]?.result ??
            ScriptType.any,
      BlockKind.unary => value == '!' ? _b : _i,
      BlockKind.binary => (_Parser._priority[value] ?? 0) < 5 ? _b : _i,
      _ => _v,
    };
  }

  ScriptType output(ScriptBlock block, [BlockScope? context]) => _type(
    block,
    context?.locals ??
        (location(block) == null ? const {} : scope(location(block)!).locals),
  );

  ScriptRefType? reference(BlockSlot slot) {
    if (!slot.input || slot.parent.kind != BlockKind.call) return null;
    final api = ScriptApi.functions[slot.parent.value];
    return api?.refIndex == slot.index ? api?.ref : null;
  }

  ScriptType expected(BlockSlot slot) {
    final parent = slot.parent;
    final op = parent.value;
    final i = slot.index;
    if (!slot.input) return _v;
    switch (parent.kind) {
      case BlockKind.event || BlockKind.target || BlockKind.branch:
        return _b;
      case BlockKind.call:
        final fn = functions[op];
        final api = ScriptApi.functions[op];
        if (fn != null && i < fn.parameters.length) {
          return fn.parameters[i].type;
        }
        if (api != null && i < api.parameters.length) return api.parameters[i];
        return ScriptType.any;
      case BlockKind.binary:
        if (op == '==' || op == '!=') {
          return i == 1 ? output(parent.inputs.first) : ScriptType.any;
        }
        return op == '&&' || op == '||' ? _b : _i;
      case BlockKind.unary:
        return op == '!' ? _b : _i;
      case BlockKind.assign:
        return op == '=' ? scope(slot).typeOf(parent.name) : _i;
      case BlockKind.result:
        return scope(slot).result;
      case BlockKind.each:
        return _g;
      case BlockKind.repeat:
        return _i;
      case BlockKind.member:
        final receivers = ScriptApi.properties.entries.where(
          (e) => e.value.containsKey(op),
        );
        if (receivers.length == 1) return receivers.single.key;
        final actual = output(parent.inputs.first);
        return receivers.any((r) => r.key == actual) ? actual : _owner;
      default:
        return ScriptType.any;
    }
  }

  /// Local and parameter renames follow bindings, not literal spelling.
  /// Other functions, comments and string keys remain byte-for-byte intact.
  ScriptBlocks renameLocal(ScriptBlock owner, String previous, String name) {
    if (name == previous) return this;
    if (!usableName(name) || functions.containsKey(name)) {
      throw ScriptProblem(span(owner).start, '名称已被占用，或包含不支持的字符。');
    }
    return change(
      transform: (original, b) {
        if (original == owner) {
          return owner.kind == BlockKind.function
              ? b.copyWith(
                  parameters: [
                    for (final p in b.parameters)
                      (name: p.name == previous ? name : p.name, type: p.type),
                  ],
                )
              : b.copyWith(name: name);
        }
        final variable = b.kind == BlockKind.variable && b.value == previous;
        final assignment = b.kind == BlockKind.assign && b.name == previous;
        if ((variable || assignment) &&
            scope(location(original)!).locals[previous]?.declaration == owner) {
          return variable ? b.copyWith(value: name) : b.copyWith(name: name);
        }
        return b;
      },
    );
  }

  /// Signature edits also update all dedicated call blocks. The parameter
  /// indices explicitly identify which arguments to retain when reordered.
  ScriptBlocks signature(
    ScriptBlock owner, {
    required String name,
    required ScriptType result,
    required List<BlockParam> parameters,
    required List<int?> previous,
    required ScriptBlock Function(ScriptType) fill,
  }) {
    if (!usableName(name) ||
        functions.containsKey(name) && owner.value != name) {
      throw ScriptProblem(span(owner).start, '这个函数名不能使用。');
    }
    final retained = previous.whereType<int>();
    if (owner.kind != BlockKind.function ||
        retained.any((i) => i < 0 || i >= owner.parameters.length) ||
        retained.length != retained.toSet().length ||
        parameters.length != previous.length ||
        parameters.length > 12 ||
        parameters.map((p) => p.name).toSet().length != parameters.length ||
        parameters.any(
          (p) =>
              !usableName(p.name) ||
              functions.containsKey(p.name) ||
              p.name == name,
        )) {
      throw ScriptProblem(span(owner).start, '请使用不重复的参数名，最多 12 个参数。');
    }
    final changes = <String, String>{
      for (final (i, old) in previous.indexed)
        if (old != null) owner.parameters[old].name: parameters[i].name,
    };
    return change(
      transform: (original, b) {
        if (original == owner) {
          return b.copyWith(
            value: name,
            parameters: parameters,
            result: result,
          );
        }
        if (b.kind == BlockKind.call && b.value == owner.value) {
          return b.copyWith(
            value: name,
            inputs: [
              for (final (i, old) in previous.indexed)
                if (old != null && old < b.inputs.length)
                  b.inputs[old]
                else
                  fill(parameters[i].type),
            ],
          );
        }
        if (b.kind == BlockKind.assign || b.kind == BlockKind.variable) {
          final key = b.kind == BlockKind.assign ? b.name : b.value;
          if (changes[key] != null &&
              changes[key] != key &&
              scope(location(original)!).locals[key]?.declaration == owner) {
            return b.kind == BlockKind.assign
                ? b.copyWith(name: changes[key])
                : b.copyWith(value: changes[key]);
          }
        }
        return b;
      },
    );
  }

  static bool usableName(String name) =>
      name.length <= 64 &&
      _word.matchAsPrefix(name, 0)?.end == name.length &&
      !_Check.reserved.contains(name) &&
      !ScriptApi.variables.containsKey(name) &&
      !ScriptApi.functions.containsKey(name);
}
