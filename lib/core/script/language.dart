import 'dart:convert';
import 'dart:math' show min, max;

import '../engine/codec.dart';
import '../models/types.dart';
import '../tcte/budget.dart';
import '../tcte/nodes.dart';

part 'api.dart';
part 'blocks.dart';
part 'block_edit.dart';
part 'block_scope.dart';
part 'parser.dart';
part 'check.dart';
part 'machine.dart';
part 'order_hints.dart';
part 'symbols.dart';

/// Source is the only portable representation. AST nodes are always rebuilt
/// locally. There is no bytecode loading, dynamic dispatch or host evaluation.
final class ScriptProblem implements Exception {
  const ScriptProblem(this.offset, this.message);
  final int offset;
  final String message;

  ({int line, int column}) position(String source) =>
      scriptPosition(source, offset);

  @override
  String toString() => 'Script at $offset: $message';
}

({int line, int column}) scriptPosition(String source, int offset) {
  final text = source.substring(0, offset.clamp(0, source.length));
  return (
    line: '\n'.allMatches(text).length + 1,
    column: text.substring(text.lastIndexOf('\n') + 1).runes.length + 1,
  );
}

/// Only this small interface is available to a running card. All mutable
/// operations ultimately run inside the same GameEngine action transaction.
abstract interface class ScriptHost {
  void step(int offset);
  bool get stopped;
  Object? read(String name);
  Object? property(Object? value, String name);
  Object? call(String name, List<Object?> args);
  bool equal(Object? left, Object? right);
  void note(int offset, String operation, Object? result);
}

enum ScriptRefType { keyword, card, unit, state, signal }

final class ScriptReference {
  const ScriptReference(this.type, this.id, this.offset);
  final ScriptRefType type;
  final String id;
  final int offset;
}

final class ScriptHandler {
  const ScriptHandler._(
    this.event,
    this.signal,
    this.offset,
    this._when,
    this._body,
  );
  final String event;
  final String signal;
  final int offset;
  final _Expr? _when;
  final List<_Stmt> _body;
  bool get conditional => _when != null;
}

final class CardScript {
  CardScript._(
    this.source,
    this.handlers,
    this._functions,
    this.target,
    this._filter,
    this.problem,
    this.references,
    this.calls,
  );
  static const maxBytes = 32768;
  static const maxTokens = 4096;
  static const maxDepth = 36;
  static const maxIterations = 64;
  static const maxInt = 999999;

  static final empty = CardScript._(
    '',
    const [],
    const {},
    null,
    null,
    null,
    const [],
    const {},
  );

  static void _checkSize(String source) {
    if (source.length > maxBytes || utf8.encode(source).length > maxBytes) {
      throw const ScriptProblem(0, '单份脚本最多 32 KiB。');
    }
  }

  static CardScript compile(String source) {
    if (source.isEmpty) return empty;
    try {
      _checkSize(source);
      final parser = _Parser(source)..parse();
      final checker = _Check(parser)..check();
      return CardScript._(
        source,
        List.unmodifiable(parser.handlers),
        Map.unmodifiable(parser.functions),
        parser.target,
        parser.filter,
        null,
        List.unmodifiable(checker.references),
        Set.unmodifiable(checker.calls),
      );
    } on ScriptProblem catch (problem) {
      return CardScript._(
        source,
        const [],
        const {},
        null,
        null,
        problem,
        const [],
        const {},
      );
    }
  }

  final String source;
  final List<ScriptHandler> handlers;
  final Map<String, _Function> _functions;
  final Selector? target;
  final _Expr? _filter;
  final ScriptProblem? problem;
  final List<ScriptReference> references;
  final Set<String> calls;

  /// A static description for aiming. Evaluating a script here would run
  /// user code before play and could reveal private information.
  late final List<({Effect effect, bool uncertain})> orderHints =
      List.unmodifiable(_orderHints(this));
  bool get filtered => _filter != null;
  bool get valid => problem == null;
  bool handles(String event) => handlers.any((h) => h.event == event);
  Iterable<String> get keywords =>
      references.where((r) => r.type == ScriptRefType.keyword).map((r) => r.id);
  Iterable<String> get cards => references
      .where(
        (r) => r.type == ScriptRefType.card || r.type == ScriptRefType.unit,
      )
      .map((r) => r.id);
  Iterable<String> get counters =>
      references.where((r) => r.type == ScriptRefType.state).map((r) => r.id);

  /// Copies retain self-referential card calls without rewriting comments,
  /// state keys, or unrelated text literals which happen to share the id.
  String replaceCard(String previous, String next) =>
      _replace(previous, next, const {ScriptRefType.card, ScriptRefType.unit});
  String replaceKeyword(String previous, String next) =>
      _replace(previous, next, const {ScriptRefType.keyword});
  String _replace(String previous, String next, Set<ScriptRefType> types) {
    if (previous == next || previous.isEmpty || problem != null) return source;
    final offsets = [
      for (final ref in references)
        if (types.contains(ref.type) && ref.id == previous) ref.offset,
    ]..sort();
    var result = source;
    for (final start in offsets.reversed) {
      var end = start + 1;
      while (source[end] != '"') {
        if (source[end] == '\\') end++;
        end++;
      }
      result = result.replaceRange(start, end + 1, jsonEncode(next));
    }
    return result;
  }

  /// Check kind restrictions and external references without doing any work
  /// on the board. This is shared by the editor, imports and scripts on cards.
  ScriptProblem? validate({
    required bool keyword,
    required bool Function(String) knownKeyword,
    required CardKind? Function(String) cardKind,
    CardKind? kind,
  }) {
    if (problem != null) return problem;
    if (target != null &&
        (keyword ||
            kind == CardKind.counter ||
            kind == CardKind.headquarters)) {
      return const ScriptProblem(0, '手选目标只能在单位牌或指令牌的脚本中声明。');
    }
    for (final ref in references) {
      switch (ref.type) {
        case ScriptRefType.keyword:
          if (!knownKeyword(ref.id)) {
            return ScriptProblem(ref.offset, '找不到词条「${ref.id}」。请先在词条库定义它。');
          }
        case ScriptRefType.unit || ScriptRefType.card:
          final k = cardKind(ref.id);
          if (k == null ||
              k == CardKind.headquarters ||
              ref.type == ScriptRefType.unit && !k.isUnit) {
            return ScriptProblem(ref.offset, '找不到符合要求的卡牌「${ref.id}」。');
          }
        case ScriptRefType.state || ScriptRefType.signal:
          break;
      }
    }
    for (final h in handlers) {
      if (ScriptApi.keywordEvents.contains(h.event) && !keyword) {
        return ScriptProblem(h.offset, '${h.event} 只用于词条定义。');
      }
      if (kind != null && !allows(kind, h.event)) {
        return ScriptProblem(h.offset, '${kind.name} 不能响应 ${h.event}。');
      }
    }
    return null;
  }

  static bool allows(CardKind kind, String event) {
    if (event == 'price') {
      return kind != CardKind.headquarters && kind != CardKind.counter;
    }
    if (event == 'entry' || event == 'activate') return kind.isUnit;
    if (event == 'incoming' || event == 'signal' || event == 'stacksChanged') {
      return kind.isUnit || kind == CardKind.headquarters;
    }
    final trigger = Trigger.values.byName(event);
    if (kind == CardKind.counter) return trigger.counterEvent;
    if (kind == CardKind.order) return trigger == Trigger.deploy;
    if (kind == CardKind.headquarters &&
        const {
          Trigger.deploy,
          Trigger.enterFront,
          Trigger.beforeAttack,
          Trigger.afterAttack,
          Trigger.capture,
          Trigger.death,
          Trigger.recalled,
          Trigger.smokeLifted,
        }.contains(trigger)) {
      return false;
    }
    return !trigger.isReaction &&
        trigger != Trigger.beforeHqHurt &&
        trigger != Trigger.passive &&
        trigger != Trigger.refill;
  }

  bool matchesTarget(ScriptHost host) =>
      _filter == null || _Machine(this, host).eval(_filter) == true;

  bool accepts(ScriptHandler handler, ScriptHost host) =>
      handler._when == null || _Machine(this, host).eval(handler._when) == true;

  Object? run(ScriptHandler handler, ScriptHost host) =>
      _Machine(this, host).run(handler);
}

/// A stable id is referenced by cards and script literals. The display name
/// can therefore be changed without replacing strings inside user programs.
final class ScriptKeyword {
  ScriptKeyword({
    required this.id,
    required this.name,
    this.description = '',
    this.maxStacks = 1,
    this.source = '',
  });
  final String id, name, description, source;
  final int maxStacks;
  late final CardScript program = CardScript.compile(source);
  bool get numbered => maxStacks > 1;

  static final identifier = RegExp(
    r'^[a-zA-Z_\u3400-\u9fff][a-zA-Z0-9_\u3400-\u9fff]{0,31}$',
  );
  static bool validName(String name) =>
      name.trim() == name &&
      name.isNotEmpty &&
      name.length <= 20 &&
      !_unsafe.hasMatch(name);
  static final _unsafe = RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]');

  static const resistanceId = 'resistance';
  static final resistance = ScriptKeyword(
    id: resistanceId,
    name: '抵抗',
    maxStacks: 99,
    description: '入场时，若已有其他抵抗友军，获得 {n} 防御。否则自身受到 {n} 点伤害，无视重甲。',
    source: '''on entry {
  for ally in others {
    if has(ally, "resistance") {
      return level;
    }
  }
  return -level;
}''',
  );

  String label(int level) => numbered ? '$name $level' : name;
  String explain(int level) => description.replaceAll('{n}', '$level');

  ScriptKeyword copyWith({
    String? id,
    String? name,
    String? description,
    String? source,
    int? maxStacks,
  }) => ScriptKeyword(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    maxStacks: maxStacks ?? this.maxStacks,
    source: source ?? this.source,
  );

  factory ScriptKeyword.fromJson(Json j) => ScriptKeyword(
    id: j['id'] as String,
    name: j['name'] as String,
    description: j['description'] as String? ?? '',
    maxStacks: j['maxStacks'] as int? ?? 1,
    source: j['source'] as String? ?? '',
  );

  Json toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'maxStacks': maxStacks,
    'source': source,
  };
}

/// Mark-only keywords can label any card. Eventful keywords can only be
/// attached to cards for which every handler has a meaningful event.
bool allowsKeyword(CardKind kind, ScriptKeyword definition) =>
    (definition.id != ScriptKeyword.resistanceId || kind.isUnit) &&
    definition.program.handlers.every((h) => CardScript.allows(kind, h.event));
