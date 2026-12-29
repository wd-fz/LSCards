import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/card_draft.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../../pack/script_help.dart';
import '../../state/sandbox.dart';
import '../../state/workshop_files.dart';
import '../style.dart';
import '../words.dart';
import 'block_studio.dart';
import 'rule_lab.dart';

part 'script_field.dart';
part 'script_reference.dart';

typedef ScriptTrial = Future<void> Function(
  BuildContext context,
  String source,
  ValueChanged<int> locate,
);

/// The preview goes through exactly the same pack validation and game engine as
/// Save. It never changes the workbench, selected mod, current match or vault.
Future<void> trialDraft(
  BuildContext context,
  KPack pack,
  CardDraft draft, {
  required ValueChanged<int> locate,
  String keyword = '',
}) async {
  final base = Words.of(context).base;
  final issues = draft.inspect(pack, replacing: draft.card.id);
  final problem = issues.where((d) => d.isError).firstOrNull;
  if (problem != null) {
    notice(
      context,
      '${problem.id}  ${problem.path}  ${context.tr('lint.${problem.code}')}',
    );
    return;
  }
  try {
    final candidate = draft.apply(
      pack,
      RuleText(context.tr, pack.name).card(draft.card),
    );
    final trial = trialBoard(candidate, draft.card.id, base);
    await showDialog<void>(
      context: context,
      builder: (_) => RuleLabDialog(
        source: candidate,
        testId: draft.card.id,
        board: trial,
        fallback: base,
        locate: locate,
        scriptKeyword: keyword,
      ),
    );
  } on FormatException catch (e) {
    if (context.mounted) notice(context, e.message);
  }
}

Future<String?> editScript(
  BuildContext context, {
  required RuleBook book,
  required KPack pack,
  required String name,
  required String source,
  CardKind? kind,
  ScriptTrial? trial,
}) => showDialog<String>(
  context: context,
  useSafeArea: false,
  barrierDismissible: false,
  builder: (_) => ScriptEditor(
    pack: pack,
    book: book,
    name: name,
    initial: source,
    kind: kind,
    trial: trial,
  ),
);

class ScriptEditor extends StatefulWidget {
  const ScriptEditor({
    super.key,
    required this.pack,
    required this.book,
    required this.name,
    required this.initial,
    required this.kind,
    this.trial,
  });
  final KPack pack;
  final RuleBook book;
  final String name, initial;
  final CardKind? kind;
  final ScriptTrial? trial;

  @override
  State<ScriptEditor> createState() => _ScriptEditorState();
}

class _ScriptEditorState extends State<ScriptEditor> {
  late final _code = _ProgramText(text: widget.initial)
    ..selection = const TextSelection.collapsed(offset: 0);
  final _studio = GlobalKey<BlockStudioState>();
  ScriptBlocks? _blocks;
  final _past = <TextEditingValue>[], _future = <TextEditingValue>[];
  late TextEditingValue _previous;
  bool _restoring = false;
  bool get _visual => _blocks != null;
  final _focus = FocusNode(debugLabel: 'script');
  final _scroll = ScrollController();
  final _horizontal = ScrollController();
  final _find = TextEditingController();
  final _searchReference = TextEditingController();
  final _findFocus = FocusNode();
  ScriptSection _section = ScriptSection.events;
  bool _confirming = false,
      _running = false,
      _completing = false,
      _finding = false;
  bool _showHelp = false;
  bool _initialized = false;
  String? _lastText;
  late List<ScriptHint> _index;
  late CardScript _program;
  ScriptProblem? _issue;
  late List<int> _starts;
  double _width = 0;
  bool get _dirty => _code.text != widget.initial;
  int get _caret => _code.selection.extentOffset.clamp(0, _code.text.length);

  @override
  void initState() {
    super.initState();
    _previous = _code.value;
    _read();
    _code.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _showHelp = MediaQuery.sizeOf(context).width >= 920;
      _initialized = true;
    }
    _index = ScriptHelp.entries(
      widget.book,
      kind: widget.kind,
      name: widget.pack.name,
      translate: context.tr,
    ).toList(growable: false);
  }

  void _changed() {
    if (!mounted) return;
    final value = _code.value;
    if (_lastText != value.text) {
      if (!_restoring &&
          value.composing.isCollapsed &&
          _previous.text != value.text) {
        _past.add(_previous);
        if (_past.length > 120) _past.removeAt(0);
        _future.clear();
      }
      if (_blocks != null && _blocks!.source != value.text) {
        try {
          _blocks = ScriptBlocks.parse(value.text);
        } on ScriptProblem {
          // Imports and undo can restore unfinished text. Keep it editable.
          _blocks = null;
          _showHelp = false;
        }
      }
      _read();
    }
    if (value.composing.isCollapsed) _previous = value;
    setState(() {});
  }

  void _historyStep(bool undo) {
    final stack = undo ? _past : _future;
    if (stack.isEmpty || _running) return;
    _restoring = true;
    try {
      (undo ? _future : _past).add(_code.value);
      _code.value = stack.removeLast();
      _select(_caret);
    } finally {
      _restoring = false;
    }
  }

  void _toggleMode() {
    if (_visual) {
      final selected = _studio.currentState?.selectedOffset ?? _caret;
      setState(() => _blocks = null);
      _select(selected);
      return;
    }
    try {
      final next = ScriptBlocks.parse(_code.text);
      _focus.unfocus();
      setState(() {
        _blocks = next;
        _completing = _finding = false;
      });
    } on ScriptProblem catch (problem) {
      setState(() => _showHelp = false);
      _select(problem.offset.clamp(0, _code.text.length));
      notice(context, '请先修复这处语法，再切换到积木。${problem.message}');
    }
  }

  void _writeBlocks(ScriptBlocks next, int caret) {
    if (_running) return;
    _blocks = next;
    _code.value = TextEditingValue(
      text: next.source,
      selection: TextSelection.collapsed(offset: caret),
    );
    setState(() {});
  }

  void _read() {
    _lastText = _code.text;
    _program = CardScript.compile(_code.text);
    _issue = widget.book.checkScript(_program, kind: widget.kind);
    _code.problem = _issue;
    _starts = [0];
    var length = 0.0;
    _width = 0;
    for (var i = 0; i < _code.text.length; i++) {
      final ch = _code.text.codeUnitAt(i);
      if (ch == 10) {
        _starts.add(i + 1);
        length = 0;
      } else {
        length += ch == 9
            ? 4
            : ch > 255
            ? 1.75
            : 1;
        _width = math.max(_width, length);
      }
    }
  }

  void _select(int start, [int? end]) {
    if (_visual) {
      _code.selection = TextSelection.collapsed(offset: start);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _studio.currentState?.locate(start),
      );
      return;
    }
    _focus.requestFocus();
    _code.selection = TextSelection(
      baseOffset: start,
      extentOffset: end ?? start,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.context
          ?.findAncestorStateOfType<EditableTextState>()
          ?.bringIntoView(_code.selection.extent);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _insert(String input, {int? start, int? end}) {
    final selection = _code.selection;
    final from = start ?? (selection.isValid ? selection.start : _caret);
    final to = end ?? (selection.isValid ? selection.end : _caret);
    final before = _code.text.substring(0, from);
    final line = before.substring(before.lastIndexOf('\n') + 1);
    final prefix = RegExp(r'^\s*').firstMatch(line)![0]!;
    final insertion = input.replaceAll('\n', '\n$prefix');
    final mark = insertion.indexOf('¦');
    final text = mark < 0 ? insertion : insertion.replaceFirst('¦', '');
    final next = from + (mark < 0 ? text.length : mark);
    _completing = false;
    _code.value = TextEditingValue(
      text: _code.text.replaceRange(from, to, text),
      selection: TextSelection.collapsed(offset: next),
    );
    _select(next);
  }

  void _use(ScriptHint hint, {int? start}) {
    var input = hint.insert;
    final at =
        start ?? (_code.selection.isValid ? _code.selection.start : _caret);
    final left = _code.text.substring(0, at);
    if (hint.section == ScriptSection.events &&
        RegExp(r'\bon\s+$').hasMatch(left)) {
      input = input.substring(3);
    }
    if (hint.symbol.startsWith('.') && left.endsWith('.')) {
      input = input.substring(1);
    }
    if (start != null &&
        _caret < _code.text.length &&
        _code.text[_caret] == '(' &&
        hint.section == ScriptSection.calls) {
      input = hint.symbol;
    }
    if (left.endsWith('"') && input.startsWith('"')) {
      input = input.substring(1);
      if (_caret < _code.text.length && _code.text[_caret] == '"') {
        input = input.substring(0, input.length - 1);
      }
    }
    _insert(input, start: start, end: start != null ? _caret : null);
  }

  void _findNext({bool reverse = false}) {
    final query = _find.text;
    if (query.isEmpty) return;
    final text = _code.text;
    int match;
    if (reverse) {
      final prior = _code.selection.start - 1;
      match = prior < 0 ? -1 : text.lastIndexOf(query, prior);
      if (match < 0) match = text.lastIndexOf(query);
    } else {
      match = text.indexOf(query, _caret);
      if (match < 0) match = text.indexOf(query);
    }
    if (match < 0) {
      notice(context, '未找到匹配的内容');
      return;
    }
    _select(match, match + query.length);
  }

  void _hideFind() {
    setState(() => _finding = false);
    _focus.requestFocus();
  }

  void _showFind() {
    setState(() {
      _finding = true;
      _completing = false;
    });
    _findFocus.requestFocus();
  }

  void _complete() {
    setState(() {
      _completing = !_completing;
      _finding = false;
    });
    _focus.requestFocus();
  }

  Future<void> _close() async {
    if (_confirming || _running) return;
    if (_dirty) {
      _confirming = true;
      final drop = await ask(
        context,
        '放弃脚本修改？',
        '尚未应用的代码会丢失，其他草稿内容会保留。',
        confirm: context.tr('source.drop'),
      );
      _confirming = false;
      if (!mounted || !drop) return;
    }
    Navigator.pop(context);
  }

  Future<void> _file(String action) async {
    if (_running) return;
    _focus.unfocus();
    setState(() => _running = true);
    final files = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(workshopFilesProvider);
    try {
      if (action == 'open') {
        final bytes = await files.pick(WorkshopFile.script);
        if (bytes == null || !mounted) return;
        if (bytes.length > CardScript.maxBytes) {
          notice(context, '脚本文件不能超过 32 KiB。');
          return;
        }
        final text = utf8
            .decode(bytes)
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n');
        if (text == _code.text) return;
        if (_code.text.trim().isNotEmpty &&
            !await ask(
              context,
              '替换当前代码？',
              '只替换编辑区里的脚本。点击应用后才会写入草稿。',
              confirm: '替换',
            )) {
          return;
        }
        if (!mounted) return;
        _code.value = TextEditingValue(
          text: text,
          selection: const TextSelection.collapsed(offset: 0),
        );
        _select(0);
      } else {
        // An unfinished file is still useful outside the editor. Save exact
        // UTF-8 text without an envelope, generated code or binary snapshots.
        final stem = widget.name.replaceAll(
          RegExp(r'[^a-zA-Z0-9_\u3400-\u9fff-]+'),
          '-',
        );
        final path = stem.isEmpty ? 'script.ls' : '$stem.ls';
        final saved = await files.save(path, utf8.encode(_code.text));
        if (saved && mounted) notice(context, '已导出 $path');
      }
    } on FormatException {
      if (mounted) notice(context, '请选择有效的 UTF-8 脚本文件。');
    } on Exception {
      if (mounted) notice(context, context.tr('editor.fileFail'));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  void _apply() {
    if (_running) return;
    if (_issue != null) {
      _select(_issue!.offset);
      return;
    }
    Navigator.pop(context, _code.text);
  }

  Future<void> _test() async {
    if (_running || widget.trial == null) return;
    if (_issue != null) {
      _select(_issue!.offset);
      return;
    }
    _focus.unfocus();
    setState(() => _running = true);
    try {
      int? line;
      await widget.trial!(context, _code.text, (offset) => line = offset);
      if (mounted && line != null) _select(line!.clamp(0, _code.text.length));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Widget _switchButton(bool blocks) {
    final current = _visual == blocks;
    return Semantics(
      selected: current,
      child: TextButton.icon(
        key: ValueKey(blocks ? 'script-blocks' : 'script-source'),
        onPressed: _running || current ? null : _toggleMode,
        icon: Icon(blocks ? Icons.extension_outlined : Icons.code, size: 18),
        label: Text(blocks ? '积木' : '代码'),
        style: TextButton.styleFrom(
          backgroundColor: current ? Tone.high : Colors.transparent,
          foregroundColor: Tone.paper,
          disabledForegroundColor: current ? Tone.mint : Tone.dim,
          disabledBackgroundColor: current ? Tone.high : null,
          minimumSize: const Size(66, 38),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _code.removeListener(_changed);
    _code.dispose();
    _focus.dispose();
    _scroll.dispose();
    _horizontal.dispose();
    _find.dispose();
    _searchReference.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final narrow = media.size.width < 760;
    final compact = media.size.width < 520;
    final visual = _visual;
    // The IME may consume almost all vertical space on landscape phones.
    final tiny =
        media.size.height - media.viewInsets.bottom - media.padding.vertical <
        244;
    final status = _issue?.position(_code.text);
    final loc = scriptPosition(_code.text, _caret);
    final issue = _issue;
    final ok = issue == null;
    final shortcuts = <ShortcutActivator, VoidCallback>{
      for (final meta in [false, true]) ...{
        SingleActivator(LogicalKeyboardKey.keyS, control: !meta, meta: meta):
            _apply,
        SingleActivator(LogicalKeyboardKey.keyF, control: !meta, meta: meta):
            visual ? () => _studio.currentState?.findBlock() : _showFind,
        SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: !meta,
          meta: meta,
        ): () =>
            _historyStep(true),
        SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: !meta,
          meta: meta,
          shift: true,
        ): () =>
            _historyStep(false),
        SingleActivator(
          LogicalKeyboardKey.keyY,
          control: !meta,
          meta: meta,
        ): () =>
            _historyStep(false),
        SingleActivator(LogicalKeyboardKey.enter, control: !meta, meta: meta):
            _test,
      },
      if (!visual)
        const SingleActivator(LogicalKeyboardKey.space, control: true):
            _complete,
      if (!visual)
        const SingleActivator(LogicalKeyboardKey.tab): () => _insert('  '),
      if (_completing || _finding)
        const SingleActivator(LogicalKeyboardKey.escape): () {
          setState(() {
            _finding = false;
            _completing = false;
          });
          _focus.requestFocus();
        },
    };
    final primary = Row(
      children: [
        IconButton(
          key: const ValueKey('script-close'),
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _close,
        ),
        if (!compact)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.kind == null ? '词条脚本' : '高级编辑器',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: heading(compact ? 15 : 18),
                ),
                if (!tiny && !compact)
                  Text(
                    '${widget.name}${_dirty ? ' · 尚未应用' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Tone.secondary, fontSize: 12),
                  ),
              ],
            ),
          ),
        if (compact)
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: media.size.width < 360 && !visual
                    ? _switchButton(true)
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [_switchButton(false), _switchButton(true)],
                      ),
              ),
            ),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: Tone.deep,
              border: Border.all(color: Tone.stroke),
              borderRadius: corners,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [_switchButton(false), _switchButton(true)],
            ),
          ),
        if (!visual)
          IconButton(
            key: const ValueKey('script-help'),
            tooltip: '编程参考',
            color: _showHelp ? Tone.mint : Tone.paper,
            icon: const Icon(Icons.menu_book_outlined, size: 21),
            onPressed: () {
              _focus.unfocus();
              setState(() => _showHelp = !_showHelp);
            },
          ),
        if (widget.trial != null)
          TextButton(
            key: const ValueKey('script-trial'),
            onPressed: ok && !_running ? _test : null,
            child: const Text('试算'),
          ),
        const SizedBox(width: 4),
        FilledButton(
          key: const ValueKey('script-apply'),
          onPressed: ok && !_running ? _apply : null,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: const Text('应用'),
        ),
        const SizedBox(width: 10),
      ],
    );
    final ref = _ScriptReference(
      section: _section,
      index: _index,
      search: _searchReference,
      change: (s) => setState(() => _section = s),
      insert: (hint) {
        if (narrow) setState(() => _showHelp = false);
        _use(hint);
      },
      close: () => setState(() => _showHelp = false),
    );
    return PopScope<String>(
      canPop: !_dirty && !_running,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        backgroundColor: Tone.deep,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final head = box.maxHeight > 145;
              final tools = box.maxHeight > 185;
              return Column(
                children: [
                  if (head)
                    Container(
                      color: Tone.panel,
                      height: tiny ? 44 : 58,
                      child: primary,
                    ),
                  const Divider(height: 1),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (visual || !_showHelp || !narrow)
                          Expanded(
                            child: CallbackShortcuts(
                              bindings: shortcuts,
                              child: Column(
                                children: [
                                  if (visual)
                                    Expanded(
                                      child: AbsorbPointer(
                                        absorbing: _running,
                                        child: BlockStudio(
                                          key: _studio,
                                          doc: _blocks!,
                                          book: widget.book,
                                          pack: widget.pack,
                                          kind: widget.kind,
                                          issue: issue,
                                          initialOffset: _caret,
                                          change: _writeBlocks,
                                          undo: _past.isEmpty
                                              ? null
                                              : () => _historyStep(true),
                                          redo: _future.isEmpty
                                              ? null
                                              : () => _historyStep(false),
                                          files: _fileMenu(),
                                        ),
                                      ),
                                    )
                                  else ...[
                                    if (tools) _toolbar(compact),
                                    if ((_finding || _completing) &&
                                        tools &&
                                        (!tiny || !head))
                                      SizedBox(
                                        height: 42,
                                        child: _finding
                                            ? _findBar()
                                            : _completion(),
                                      ),
                                    Expanded(child: _field(context, loc.line)),
                                  ],
                                  if (box.maxHeight > 89)
                                    Material(
                                      color: ok
                                          ? Tone.panel
                                          : const Color(0xff472b27),
                                      child: InkWell(
                                        key: const ValueKey('script-status'),
                                        onTap: issue == null
                                            ? null
                                            : () => _select(issue.offset),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 7,
                                            horizontal: 10,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                ok
                                                    ? Icons.check_circle_outline
                                                    : Icons.error_outline,
                                                size: 16,
                                                color: ok
                                                    ? Tone.mint
                                                    : Tone.red,
                                              ),
                                              const SizedBox(width: 7),
                                              Expanded(
                                                child: Text(
                                                  issue != null
                                                      ? '${status!.line}:${status.column}  ${issue.message}'
                                                      : _code.text
                                                            .trim()
                                                            .isEmpty
                                                      ? (widget.kind == null
                                                            ? '空脚本可用作标记'
                                                            : '尚未编写脚本')
                                                      : '已通过 · ${_program.handlers.length} 个事件',
                                                  style: TextStyle(
                                                    color: ok
                                                        ? Tone.mint
                                                        : Tone.paper,
                                                    fontSize: 12.5,
                                                  ),
                                                  maxLines: tiny ? 1 : 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (!compact)
                                                Text(
                                                  '${utf8.encode(_code.text).length} / ${CardScript.maxBytes} B   ',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Tone.secondary,
                                                  ),
                                                ),
                                              Text(
                                                '${loc.line}:${loc.column}',
                                                style: _mono.copyWith(
                                                  fontSize: 12,
                                                  color: Tone.paper,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        if (_showHelp && !visual) ...[
                          if (!narrow) const VerticalDivider(width: 1),
                          SizedBox(
                            width: narrow ? box.maxWidth : 318,
                            child: ref,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
