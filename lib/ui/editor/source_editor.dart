import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../../pack/rule_source.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

Future<List<Ability>?> editSource(
  BuildContext context,
  KPack pack,
  CardDef card, {
  RuleBook? rules,
}) => showDialog<List<Ability>>(
  context: context,
  builder: (_) => _SourceEditor(pack, card, rules ?? pack.rules),
);

// Keep the model plain text. Composing text needs Flutter's native IME
// underline and selection handling, and a large paste should remain editable.
class _RuleController extends TextEditingController {
  _RuleController({super.text});

  static final _syntax = RegExp(
    r'"(?:[^"\\\r\n]|\\.)*"(?:[ \t]*:)?|-?\b\d+\b|\b(?:true|false|null)\b',
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (text.length > 32768 ||
        withComposing &&
            value.isComposingRangeValid &&
            !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in _syntax.allMatches(text)) {
      final part = match[0]!;
      if (part.startsWith('"') && !part.endsWith(':')) continue;
      if (cursor < match.start) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final color = part.endsWith(':')
          ? Tone.mint
          : part == 'true' || part == 'false' || part == 'null'
          ? Tone.cyan
          : Tone.gold;
      spans.add(
        TextSpan(
          text: part,
          style: TextStyle(color: color),
        ),
      );
      cursor = match.end;
      if (spans.length > 1800) break;
    }
    if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
    return TextSpan(style: style, children: spans);
  }
}

class _SourceEditor extends StatefulWidget {
  const _SourceEditor(this.pack, this.card, this.rules);
  final RuleBook rules;
  final KPack pack;
  final CardDef card;
  @override
  State<_SourceEditor> createState() => _SourceEditorState();
}

class _SourceEditorState extends State<_SourceEditor> {
  late final _original = RuleSource.encode(widget.card.abilities);
  late final _source = _RuleController(text: _original)
    ..selection = const TextSelection.collapsed(offset: 0);
  final _history = UndoHistoryController();
  final _field = GlobalKey();
  bool _confirming = false;
  final _focus = FocusNode();
  final _positions = RuleLocations();
  int? _offset;
  late List<Ability> rules;
  List<Diagnostic> diagnostics = [];
  String? problem;
  String detail = '';
  bool preview = false;
  bool get valid => problem == null && !diagnostics.any((d) => d.isError);
  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    rules = [];
    problem = null;
    _offset = null;
    detail = '';
    diagnostics = [];
    try {
      rules = RuleSource.parse(_source.text, locations: _positions);
      diagnostics = RuleSource.check(widget.rules, widget.card, rules);
    } on FormatException catch (e) {
      _offset = e.offset;
      if (e.message.startsWith('source.')) {
        problem = e.message;
        detail = e.source?.toString() ?? '';
      } else if (e.offset != null) {
        final n = e.offset!.clamp(0, _source.text.length);
        detail = '${_source.text.substring(0, n).split('\n').length}';
        problem = 'source.line';
      } else {
        problem = 'source.invalid';
      }
    } on Object {
      // Type and enum errors are normal while editing partial JSON.
      problem = 'source.invalid';
    }
  }

  void _jump(int offset) {
    if (preview) setState(() => preview = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selection = TextSelection.collapsed(
        offset: offset.clamp(0, _source.text.length),
      );
      _focus.requestFocus();
      _source.selection = selection;
      _focus.context
          ?.findAncestorStateOfType<EditableTextState>()
          ?.bringIntoView(selection.extent);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _write(List<Ability> next) {
    final text = RuleSource.encode(next);
    if (text == _source.text) return;
    _source.value = TextEditingValue(
      text: text,
      selection: const TextSelection.collapsed(offset: 0),
    );
    setState(_read);
  }

  Future<void> _close() async {
    if (_confirming) return;
    if (_source.text != _original) {
      _confirming = true;
      final discard = await ask(
        context,
        context.tr('editor.discard'),
        context.tr('source.discard'),
        confirm: context.tr('source.drop'),
      );
      _confirming = false;
      if (!mounted || !discard) return;
    }
    Navigator.pop(context);
  }

  Widget _guard(Widget child) => PopScope<List<Ability>>(
    canPop: _source.text == _original,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _close();
    },
    child: child,
  );

  Widget _historyButtons({Widget? example}) =>
      ValueListenableBuilder<UndoHistoryValue>(
        valueListenable: _history,
        builder: (c, state, _) {
          if (example != null && !state.canUndo && !state.canRedo) {
            return example;
          }
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const ValueKey('source-undo'),
                tooltip: c.tr('editor.undo'),
                icon: const Icon(Icons.undo),
                onPressed: state.canUndo ? _history.undo : null,
              ),
              IconButton(
                key: const ValueKey('source-redo'),
                tooltip: c.tr('editor.redo'),
                icon: const Icon(Icons.redo),
                onPressed: state.canRedo ? _history.redo : null,
              ),
            ],
          );
        },
      );

  @override
  void dispose() {
    _focus.dispose();
    _history.dispose();
    _source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    final height =
        MediaQuery.sizeOf(c).height - MediaQuery.viewInsetsOf(c).bottom;
    final brief = height < 440;
    final compact = height < 210;
    final width = MediaQuery.sizeOf(c).width;
    final wide = !compact && width >= 820;
    final words = RuleText(c.tr, widget.pack.name);
    final small = width < 430;
    final editor = KeyedSubtree(
      key: _field,
      child: TextField(
        undoController: _history,
        controller: _source,
        focusNode: _focus,
        key: const ValueKey('source-input'),
        expands: true,
        maxLines: null,
        minLines: null,
        autocorrect: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        enableSuggestions: false,
        keyboardType: TextInputType.multiline,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(
          fontFamily: 'HarborSans',
          fontSize: 14,
          height: 1.45,
          color: Tone.paper,
        ),
        decoration: InputDecoration(
          filled: true,
          fillColor: Tone.deep,
          contentPadding: EdgeInsets.all(compact ? 4 : 12),
        ),
        onChanged: (_) => setState(_read),
      ),
    );
    final result = SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.tr('source.preview'), style: heading(15, color: Tone.mint)),
          gutter,
          if (problem != null)
            Text(
              c.tr(problem!, detail),
              style: const TextStyle(color: Tone.red),
            )
          else if (rules.isEmpty)
            Note(c.tr('source.hint')),
          if (valid)
            for (final (i, rule) in rules.indexed)
              InkWell(
                key: ValueKey('source-rule-$i'),
                onTap: () => _jump(_positions.locate('${i + 1}') ?? 0),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text(
                    '${i + 1}   ${words.ability(rule, order: widget.card.kind == CardKind.order)}',
                  ),
                ),
              ),
          for (final d in diagnostics)
            InkWell(
              onTap: _positions.locate(d.path) == null
                  ? null
                  : () => _jump(_positions.locate(d.path)!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(
                  '${d.path}  ${c.tr('lint.${d.code}')}',
                  style: TextStyle(color: d.isError ? Tone.red : Tone.gold),
                ),
              ),
            ),
        ],
      ),
    );
    final issue = diagnostics.where((d) => d.isError).firstOrNull;
    final jump =
        _offset ?? (issue == null ? null : _positions.locate(issue.path));
    final label = problem != null
        ? c.tr(problem!, detail)
        : issue != null
        ? '${issue.path}  ${c.tr('lint.${issue.code}')}'
        : c.tr('source.ready', rules.length);
    final example = _source.text.trim() != '[]'
        ? null
        : TextButton(
            key: const ValueKey('source-example'),
            onPressed: () => _write([
              Ability(
                widget.card.kind == CardKind.counter
                    ? Trigger.enemyAttack
                    : widget.card.kind == CardKind.headquarters
                    ? Trigger.turnStart
                    : Trigger.deploy,
                const [Effect(EffectType.draw)],
              ),
            ]),
            child: Text(c.tr('source.example')),
          );
    final footerAction = small ? _historyButtons(example: example) : example;
    return _guard(
      Dialog(
        insetPadding: EdgeInsets.all(compact ? 0 : 10),
        child: SizedBox(
          width: 960,
          height: 670,
          child: Padding(
            padding: EdgeInsets.all(
              compact
                  ? 2
                  : brief || width < 360
                  ? 8
                  : 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.tr('source.title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: heading(16),
                      ),
                    ),
                    if (width >= 560)
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _source,
                        builder: (_, edit, _) {
                          if (!edit.selection.isValid ||
                              edit.text.length > RuleSource.maxBytes) {
                            return const SizedBox.shrink();
                          }
                          final before = edit.text.substring(
                            0,
                            edit.selection.extentOffset,
                          );
                          final row = '\n'.allMatches(before).length + 1;
                          final column =
                              before
                                  .substring(before.lastIndexOf('\n') + 1)
                                  .runes
                                  .length +
                              1;
                          return Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: Text(
                              c.tr('source.cursor', row, column),
                              style: const TextStyle(
                                color: Tone.secondary,
                                fontSize: 12,
                              ),
                            ),
                          );
                        },
                      ),
                    if (!small) _historyButtons(),
                    if (!wide)
                      IconButton(
                        key: const ValueKey('source-preview'),
                        tooltip: c.tr(
                          preview ? 'source.title' : 'source.preview',
                        ),
                        icon: Icon(
                          preview ? Icons.code : Icons.preview_outlined,
                        ),
                        onPressed: () {
                          if (!preview) _focus.unfocus();
                          setState(() => preview = !preview);
                        },
                      ),
                    IconButton(
                      key: const ValueKey('source-format'),
                      tooltip: c.tr('source.format'),
                      icon: const Icon(Icons.format_align_left),
                      onPressed: problem == null ? () => _write(rules) : null,
                    ),
                    if (jump != null)
                      IconButton(
                        key: const ValueKey('source-jump'),
                        tooltip: c.tr('source.jump'),
                        onPressed: () => _jump(jump),
                        icon: const Icon(
                          Icons.my_location,
                          size: 20,
                          color: Tone.gold,
                        ),
                      )
                    else
                      IconButton(
                        key: const ValueKey('source.copyRules'),
                        tooltip: c.tr('source.copyRules'),
                        icon: const Icon(Icons.copy),
                        onPressed: !valid
                            ? null
                            : () async {
                                await Clipboard.setData(
                                  ClipboardData(text: RuleSource.encode(rules)),
                                );
                                if (c.mounted) notice(c, c.tr('source.copied'));
                              },
                      ),
                    IconButton(
                      tooltip: c.tr('cancel'),
                      icon: const Icon(Icons.close),
                      key: const ValueKey('source-close'),
                      onPressed: _close,
                    ),
                  ],
                ),
                if (!brief) ...[Note(c.tr('source.hint')), gutter],
                Expanded(
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 3, child: editor),
                            const SizedBox(width: 16),
                            Expanded(flex: 2, child: result),
                          ],
                        )
                      : IndexedStack(
                          index: preview ? 1 : 0,
                          sizing: StackFit.expand,
                          children: [editor, result],
                        ),
                ),
                if (!compact) const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(
                          label,
                          key: const ValueKey('source-status'),
                          maxLines: brief ? 1 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: valid ? Tone.mint : Tone.red,
                          ),
                        ),
                      ),
                    ),
                    if (!small) const SizedBox(width: 10),
                    ?footerAction,
                    FilledButton(
                      key: const ValueKey('source-apply'),
                      onPressed: valid ? () => Navigator.pop(c, rules) : null,
                      child: Text(c.tr('editor.apply')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
