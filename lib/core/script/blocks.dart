part of 'language.dart';

/// Editable projection of the compiler tree. No block IDs, positions or
/// editor-only data enter packs, match hashes, saves or the interpreter.
enum BlockKind {
  program,
  event,
  function,
  target,
  comment,
  bind,
  assign,
  branch,
  each,
  repeat,
  evaluate,
  stop,
  next,
  result,
  number,
  flag,
  text,
  variable,
  member,
  call,
  binary,
  unary;

  bool get expression => index >= number.index;
  bool get declaration => this == event || this == target || this == function;
  bool get container =>
      this == program ||
      this == event ||
      this == function ||
      this == branch ||
      this == each ||
      this == repeat;
}

enum BlockPart { inputs, body, alternate }

typedef BlockParam = ({String name, ScriptType type});
typedef BlockSpan = ({int start, int end});

/// Each occurrence is a distinct block. Moving it preserves its identity;
/// duplicating it makes a new subtree. A call used as a statement is held
/// in a [BlockKind.evaluate] block, just as it is in the language.
final class ScriptBlock {
  ScriptBlock(
    BlockKind kind, [
    String value = '',
    List<ScriptBlock> inputs = const [],
  ]) : this.full(kind, value: value, inputs: inputs);

  ScriptBlock.full(
    this.kind, {
    this.value = '',
    this.name = '',
    List<ScriptBlock> inputs = const [],
    List<ScriptBlock> body = const [],
    List<ScriptBlock> alternate = const [],
    bool hasElse = false,
    this.result = _v,
    List<BlockParam> parameters = const [],
  }) : inputs = List.unmodifiable(inputs),
       body = List.unmodifiable(body),
       alternate = List.unmodifiable(alternate),
       hasElse = hasElse || alternate.isNotEmpty,
       parameters = List.unmodifiable(parameters);

  final BlockKind kind;

  /// Symbol, operator or decoded literal. [name] carries a second editable
  /// field such as the signal name, loop variable or assignment destination.
  final String value, name;
  final List<ScriptBlock> inputs, body, alternate;
  final bool hasElse;
  final ScriptType result;
  final List<BlockParam> parameters;

  List<ScriptBlock> children(BlockPart part) => switch (part) {
    BlockPart.inputs => inputs,
    BlockPart.body => body,
    BlockPart.alternate => alternate,
  };

  ScriptBlock copyWith({
    String? name,
    String? value,
    List<ScriptBlock>? inputs,
    List<ScriptBlock>? body,
    List<ScriptBlock>? alternate,
    bool? hasElse,
    List<BlockParam>? parameters,
    ScriptType? result,
  }) => ScriptBlock.full(
    kind,
    value: value ?? this.value,
    name: name ?? this.name,
    inputs: inputs ?? this.inputs,
    body: body ?? this.body,
    alternate: alternate ?? this.alternate,
    hasElse: hasElse ?? this.hasElse,
    result: result ?? this.result,
    parameters: parameters ?? this.parameters,
  );

  ScriptBlock duplicate() => copyWith(
    inputs: [for (final child in inputs) child.duplicate()],
    body: [for (final child in body) child.duplicate()],
    alternate: [for (final child in alternate) child.duplicate()],
  );

  Iterable<ScriptBlock> get walk sync* {
    yield this;
    for (final part in BlockPart.values) {
      for (final child in children(part)) {
        yield* child.walk;
      }
    }
  }
}

/// The scanner records comments separately, and the real parser marks
/// extents, only while opening the block editor. No second grammar.
final class _BlockIndex {
  final spans = Map<Object, BlockSpan>.identity();
  final comments = <ScriptBlock>[];
  final claimed = <ScriptBlock>{};
  final String source;
  _BlockIndex(this.source);

  void mark(Object item, int start, int cursor, List<_Token> tokens) {
    final last = tokens[cursor - 1];
    var end = last.offset + last.word.length;
    if (last.kind == _TokenKind.text) {
      end = last.offset + 1;
      while (source[end] != '"') {
        if (source[end] == '\\') end++;
        end++;
      }
      end++;
    }
    spans[item] = (start: start, end: end);
  }

  void comment(String code, int start, int end) {
    final marker = code[start] == '#' ? '#' : '//';
    final block = ScriptBlock.full(
      BlockKind.comment,
      name: marker,
      value: code.substring(start + marker.length, end).trimRight(),
    );
    comments.add(block);
    spans[block] = (start: start, end: end);
  }

  ScriptBlocks read() {
    final parser = _Parser(source, index: this)..parse();
    final positions = <ScriptBlock, BlockSpan>{};
    ScriptBlock located(Object raw, ScriptBlock block) {
      positions[block] = spans[raw]!;
      return block;
    }

    ScriptBlock expression(_Expr e) {
      final kind = switch (e.form) {
        _Form.literal => switch (e.token.kind) {
          _TokenKind.text => BlockKind.text,
          _TokenKind.number => BlockKind.number,
          _ => BlockKind.flag,
        },
        _Form.variable => BlockKind.variable,
        _Form.call => BlockKind.call,
        _Form.member => BlockKind.member,
        _Form.unary => BlockKind.unary,
        _Form.binary => BlockKind.binary,
      };
      return located(
        e,
        ScriptBlock(kind, e.name, e.args.map(expression).toList()),
      );
    }

    // Descendants claim their comments first. Inline comments become notes
    // next to the containing statement on the first structural edit.
    List<ScriptBlock> annotated(List<ScriptBlock> list, BlockSpan? area) {
      if (area != null && comments.isNotEmpty) {
        for (final c in comments) {
          final start = spans[c]!.start;
          if (start >= area.end) break;
          if (start >= area.start && claimed.add(c)) list.add(located(c, c));
        }
      }
      return list
        ..sort((a, b) => positions[a]!.start.compareTo(positions[b]!.start));
    }

    List<ScriptBlock> suite(List<_Stmt> lines) {
      final blocks = <ScriptBlock>[];
      for (final line in lines) {
        final kind = switch (line.op) {
          _Op.bind => BlockKind.bind,
          _Op.assign => BlockKind.assign,
          _Op.branch => BlockKind.branch,
          _Op.each => BlockKind.each,
          _Op.repeat => BlockKind.repeat,
          _Op.evaluate => BlockKind.evaluate,
          _Op.stop => BlockKind.stop,
          _Op.next => BlockKind.next,
          _Op.result => BlockKind.result,
        };
        blocks.add(
          located(
            line,
            ScriptBlock.full(
              kind,
              value: kind == BlockKind.bind || kind == BlockKind.assign
                  ? line.token.word
                  : '',
              name: line.name?.word ?? '',
              inputs: [if (line.expression case final e?) expression(e)],
              body: kind.container ? suite(line.thenDo) : const [],
              alternate: kind == BlockKind.branch
                  ? suite(line.otherwise)
                  : const [],
              hasElse: spans.containsKey(line.otherwise),
            ),
          ),
        );
      }
      return annotated(blocks, spans[lines]);
    }

    final range = (start: 0, end: source.length);
    final root = ScriptBlock.full(
      BlockKind.program,
      body: annotated([
        if (parser.target case final target?)
          located(
            target,
            ScriptBlock(
              BlockKind.target,
              ScriptApi.targets.entries
                  .firstWhere((e) => identical(target, e.value))
                  .key,
              [if (parser.filter case final e?) expression(e)],
            ),
          ),
        for (final h in parser.handlers)
          located(
            h,
            ScriptBlock.full(
              BlockKind.event,
              value: h.event,
              name: h.signal,
              inputs: [if (h._when case final e?) expression(e)],
              body: suite(h._body),
            ),
          ),
        for (final f in parser.functions.values)
          located(
            f,
            ScriptBlock.full(
              BlockKind.function,
              value: f.name.word,
              parameters: [
                for (final a in f.parameters) (name: a.$1.word, type: a.$2),
              ],
              result: f.result,
              body: suite(f.body),
            ),
          ),
      ], range),
    );
    positions[root] = range;
    return ScriptBlocks._(root, source, positions);
  }
}
