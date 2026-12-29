part of 'language.dart';

/// A gap before [index] in a statement stack, or an existing input socket.
final class BlockSlot {
  const BlockSlot(this.parent, this.part, this.index);
  final ScriptBlock parent;
  final BlockPart part;
  final int index;
  List<ScriptBlock> get siblings => parent.children(part);
  bool get input => part == BlockPart.inputs;
  bool get top => parent.kind == BlockKind.program;
  BlockSlot at(int index) => BlockSlot(parent, part, index);
  BlockSlot get after => at(index + 1);

  bool accepts(ScriptBlock block) {
    if (index < 0 ||
        index > siblings.length ||
        block.kind == BlockKind.program) {
      return false;
    }
    if (input) return index < siblings.length && block.kind.expression;
    if (!parent.kind.container ||
        part == BlockPart.alternate && parent.kind != BlockKind.branch) {
      return false;
    }
    return block.kind == BlockKind.comment ||
        (!block.kind.expression && top == block.kind.declaration);
  }
}

final class ScriptBlocks {
  ScriptBlocks._(this.root, this.source, this._positions);

  /// Syntax errors throw [ScriptProblem]. Unresolved names and incomplete
  /// control flow remain editable. Only [CardScript.compile] can admit them
  /// to play, after the normal semantic and pack checks.
  factory ScriptBlocks.parse(String source) {
    CardScript._checkSize(source);
    return _BlockIndex(source).read();
  }

  factory ScriptBlocks.build(ScriptBlock root) {
    final writer = _BlockWriter();
    writer.write(root);
    final source = writer.out.toString();
    CardScript._checkSize(source);
    // Reject edits over any parser budget, even while the program has
    // transient type errors. A failed edit leaves the old tree untouched.
    _Parser(source, index: _BlockIndex(source)).parse();
    return ScriptBlocks._(root, source, writer.positions);
  }

  final ScriptBlock root;
  final String source;
  final Map<ScriptBlock, BlockSpan> _positions;
  List<ScriptBlock> get declarations => root.body;
  late final Map<String, ScriptBlock> functions = Map.unmodifiable({
    for (final f in declarations)
      if (f.kind == BlockKind.function) f.value: f,
  });
  late final _locations = <ScriptBlock, BlockSlot>{
    for (final node in root.walk)
      for (final part in BlockPart.values)
        for (final (i, block) in node.children(part).indexed)
          block: BlockSlot(node, part, i),
  };
  BlockSlot? location(ScriptBlock block) => _locations[block];
  BlockSpan span(ScriptBlock block) => _positions[block]!;
  bool contains(ScriptBlock block) => _positions.containsKey(block);

  /// Narrowest expression or statement at a compiler diagnostic / trace.
  ScriptBlock? at(int offset) {
    ScriptBlock? closest;
    var size = source.length + 1;
    for (final e in _positions.entries) {
      final (:start, :end) = e.value;
      if (e.key != root &&
          offset >= start &&
          offset < end &&
          end - start < size) {
        size = end - start;
        closest = e.key;
      }
    }
    return closest;
  }

  Iterable<ScriptBlock> ancestors(ScriptBlock block) sync* {
    var item = block;
    while (true) {
      final slot = location(item);
      if (slot == null) break;
      item = slot.parent;
      yield item;
    }
  }

  /// All locations are interpreted against the original tree. This also
  /// handles moving a statement past itself within one list, or lifting it
  /// from a nested branch to its parent.
  ScriptBlocks change({
    BlockSlot? slot,
    ScriptBlock? insert,
    ScriptBlock? remove,
    ScriptBlock? Function(ScriptBlock original, ScriptBlock updated)? transform,
  }) {
    if (slot != null &&
        (insert == null || !contains(slot.parent) || !slot.accepts(insert))) {
      throw const ScriptProblem(0, '积木与插槽不匹配。');
    }
    if (remove != null &&
        (location(remove) == null ||
            location(remove)!.input ||
            remove == slot?.parent ||
            slot != null && ancestors(slot.parent).contains(remove))) {
      throw const ScriptProblem(0, '不能在这里移动或删除这块积木。');
    }

    ScriptBlock visit(ScriptBlock block) {
      List<ScriptBlock>? rewrite(BlockPart part) {
        final before = block.children(part);
        final landing = slot?.parent == block && slot?.part == part
            ? slot
            : null;
        if (before.isEmpty && landing == null) return null;
        List<ScriptBlock>? after;
        for (var i = 0; i <= before.length; i++) {
          if (landing?.index == i) {
            (after ??= before.sublist(0, i)).add(insert!);
            if (part == BlockPart.inputs) continue;
          }
          if (i == before.length) break;
          final child = before[i];
          if (child == remove) {
            after ??= before.sublist(0, i);
            continue;
          }
          final result = visit(child);
          if (result != child) after ??= before.sublist(0, i);
          after?.add(result);
        }
        return after;
      }

      final inputs = rewrite(BlockPart.inputs);
      final body = rewrite(BlockPart.body);
      final alternate = rewrite(BlockPart.alternate);
      final next = inputs == null && body == null && alternate == null
          ? block
          : block.copyWith(inputs: inputs, body: body, alternate: alternate);
      return transform?.call(block, next) ?? next;
    }

    return ScriptBlocks.build(visit(root));
  }

  ScriptBlocks replace(ScriptBlock block, ScriptBlock replacement) {
    final slot = location(block);
    if (slot == null || !slot.accepts(replacement)) {
      throw const ScriptProblem(0, '积木与当前位置不匹配。');
    }
    return change(transform: (_, b) => b == block ? replacement : b);
  }

  ScriptBlocks move(ScriptBlock block, BlockSlot slot) =>
      change(slot: slot, insert: block, remove: block);

  ScriptBlocks swap(ScriptBlock first, ScriptBlock second) {
    if (!first.kind.expression ||
        !second.kind.expression ||
        !contains(first) ||
        !contains(second) ||
        ancestors(first).contains(second) ||
        ancestors(second).contains(first)) {
      throw const ScriptProblem(0, '请选择两个独立的参数。');
    }
    return change(
      transform: (_, b) => b == first
          ? second
          : b == second
          ? first
          : b,
    );
  }
}

final class _BlockWriter {
  final out = StringBuffer();
  final positions = <ScriptBlock, BlockSpan>{};

  void _identifier(String text) {
    if (_word.matchAsPrefix(text, 0)?.end != text.length) {
      throw const ScriptProblem(0, '名称请用中文、字母、数字或下划线，不能以数字开头。');
    }
    out.write(text);
  }

  void write(ScriptBlock block, [int depth = 0, int minimum = 0]) {
    final start = out.length;
    final args = block.inputs;
    final value = block.value;
    void arg([int i = 0, int precedence = 0]) =>
        write(args[i], depth, precedence);
    void body(List<ScriptBlock> items) {
      out.writeln(' {');
      for (final item in items) {
        out.write('  ' * (depth + 1));
        write(item, depth + 1);
        out.writeln();
      }
      out.write('${'  ' * depth}}');
    }

    void suffix(String prefix) {
      if (args.isNotEmpty) {
        out.write(prefix);
        arg();
      }
    }

    switch (block.kind) {
      case BlockKind.program:
        for (final (i, item) in block.body.indexed) {
          if (i > 0) {
            out.writeln();
            if (item.kind.declaration && block.body[i - 1].kind.declaration) {
              out.writeln();
            }
          }
          write(item);
        }
      case BlockKind.comment:
        if (value.contains('\n')) throw ScriptProblem(start, '每块注释只写一行。');
        out.write('${block.name == '#' ? '#' : '//'}$value');
      case BlockKind.target:
        out.write('target ');
        _identifier(value);
        suffix(' where ');
        out.write(';');
      case BlockKind.function:
        out.write('fn ');
        _identifier(value);
        out.write('(');
        for (final (i, p) in block.parameters.indexed) {
          if (i > 0) out.write(', ');
          _identifier(p.name);
          out.write(': ${p.type.label}');
        }
        out.write(')');
        if (block.result != _v) out.write(' -> ${block.result.label}');
        body(block.body);
      case BlockKind.event:
        out.write('on ');
        _identifier(value);
        if (value == 'signal') out.write('(${jsonEncode(block.name)})');
        suffix(' when ');
        body(block.body);
      case BlockKind.branch:
        out.write('if ');
        arg();
        body(block.body);
        if (block.hasElse) {
          out.write(' else');
          if (block.alternate.length == 1 &&
              block.alternate.single.kind == BlockKind.branch) {
            out.write(' ');
            write(block.alternate.single, depth);
          } else {
            body(block.alternate);
          }
        }
      case BlockKind.repeat || BlockKind.each:
        if (block.kind == BlockKind.each) {
          out.write('for ');
          _identifier(block.name);
          out.write(' in ');
        } else {
          out.write('repeat ');
        }
        arg();
        body(block.body);
      case BlockKind.bind || BlockKind.assign:
        final bind = block.kind == BlockKind.bind;
        if (bind) out.write('$value ');
        _identifier(block.name);
        out.write(bind ? ' = ' : ' $value ');
        arg();
        out.write(';');
      case BlockKind.evaluate || BlockKind.result:
        if (block.kind == BlockKind.result) {
          out.write('return');
          suffix(' ');
        } else {
          arg();
        }
        out.write(';');
      case BlockKind.stop:
        out.write('break;');
      case BlockKind.next:
        out.write('continue;');
      case BlockKind.number || BlockKind.flag:
        out.write(value);
      case BlockKind.text:
        out.write(jsonEncode(value));
      case BlockKind.variable:
        _identifier(value);
      case BlockKind.member:
        arg(0, 8);
        out.write('.');
        _identifier(value);
      case BlockKind.unary:
        if (minimum > 7) out.write('(');
        out.write(value);
        arg(0, 7);
        if (minimum > 7) out.write(')');
      case BlockKind.binary:
        final priority = _Parser._priority[value]!;
        if (priority < minimum) out.write('(');
        arg(0, priority);
        out.write(' $value ');
        arg(1, priority + 1);
        if (priority < minimum) out.write(')');
      case BlockKind.call:
        if (value == 'at' && args.length == 2) {
          arg(0, 8);
          out.write('[');
          arg(1);
          out.write(']');
        } else {
          _identifier(value);
          out.write('(');
          for (var i = 0; i < args.length; i++) {
            if (i > 0) out.write(', ');
            arg(i);
          }
          out.write(')');
        }
    }
    if (positions.containsKey(block)) {
      throw ScriptProblem(start, '请复制后再插入同一块积木。');
    }
    positions[block] = (start: start, end: out.length);
  }
}
