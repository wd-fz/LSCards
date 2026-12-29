part of 'script_editor.dart';

const _mono = TextStyle(
  fontFamily: 'NotoMono',
  fontFamilyFallback: ['HarborSans'],
  fontSize: 15,
  height: 1.55,
  letterSpacing: 0,
  color: Color(0xffe5eee8),
);

class _ProgramText extends TextEditingController {
  _ProgramText({super.text});
  ScriptProblem? problem;
  static final _words = RegExp(
    r'//[^\r\n]*|#[^\r\n]*|"(?:[^"\\\r\n]|\\.)*"?|[a-zA-Z_\u3400-\u9fff][a-zA-Z_0-9\u3400-\u9fff]*|\d+|[{}();,.[\]]',
  );
  static const _keywords = {
    'on',
    'when',
    'fn',
    'var',
    'let',
    'for',
    'in',
    'if',
    'else',
    'repeat',
    'return',
    'continue',
    'break',
    'where',
    'target',
  };

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // Keep the native composition underline for IMEs, including Android Pinyin.
    if (text.length > CardScript.maxBytes ||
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
    var end = 0;
    for (final m in _words.allMatches(text)) {
      if (m.start > end) {
        spans.add(TextSpan(text: text.substring(end, m.start)));
      }
      final s = m[0]!;
      final color = switch (s) {
        _ when s.startsWith('/') || s.startsWith('#') => const Color(
          0xff8aa59d,
        ),
        _ when s.startsWith('"') => const Color(0xffb2df90),
        _ when _keywords.contains(s) => const Color(0xffffac8c),
        _ when ScriptApi.names.contains(s) => Tone.mint,
        _ when ScriptApi.functions.containsKey(s) => Tone.cyan,
        _ when ScriptApi.variables.containsKey(s) => const Color(0xffd4beff),
        'true' || 'false' => Tone.gold,
        _ when s.codeUnitAt(0) >= 48 && s.codeUnitAt(0) <= 57 => Tone.gold,
        _ => null,
      };
      final mark = problem?.offset;
      final error = mark != null && mark >= m.start && mark < m.end;
      spans.add(
        TextSpan(
          text: s,
          style: TextStyle(
            color: color,
            decoration: error ? TextDecoration.underline : null,
            decorationColor: Tone.red,
            decorationStyle: TextDecorationStyle.wavy,
          ),
        ),
      );
      end = m.end;
      if (spans.length >= 3000) break;
    }
    if (end < text.length) spans.add(TextSpan(text: text.substring(end)));
    return TextSpan(style: style, children: spans);
  }
}

/// Limit painting to visible line numbers. An editable source with hundreds of
/// lines should not build an independent Text widget for each of them.
class _LineNumbers extends CustomPainter {
  _LineNumbers(
    this.scroll,
    this.total,
    this.current,
    this.error,
    this.height,
    this.scaler,
  ) : super(repaint: scroll);
  final ScrollController scroll;
  final int total, current;
  final int? error;
  final double height;
  final TextScaler scaler;
  @override
  void paint(Canvas canvas, Size size) {
    final dy = scroll.hasClients ? scroll.offset : 0.0;
    final start = math.max(0, (dy / height).floor());
    final stop = math.min(total, ((dy + size.height) / height).ceil());
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    for (var i = start; i < stop; i++) {
      final y = i * height - dy;
      if (i + 1 == current || i + 1 == error) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, 2, height),
          Paint()..color = i + 1 == error ? Tone.red : Tone.mint,
        );
      }
      painter.text = TextSpan(
        text: '${i + 1}',
        style: _mono.copyWith(
          fontSize: 12,
          color: i + 1 == error
              ? Tone.red
              : i + 1 == current
              ? Tone.mint
              : Tone.dim,
        ),
      );
      painter.layout();
      painter.paint(
        canvas,
        Offset(
          size.width - painter.width - 9,
          y + (height - painter.height) / 2,
        ),
      );
    }
    painter.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LineNumbers old) =>
      old.scroll != scroll ||
      old.total != total ||
      old.current != current ||
      old.error != error ||
      old.height != height ||
      old.scaler != scaler;
}

/// Preserve indentation after a physical or software Return. Paste, undo and
/// ongoing composition pass through unchanged.
class _Indent extends TextInputFormatter {
  const _Indent();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final pos = newValue.selection.extentOffset;
    final next = newValue.text;
    if (!newValue.composing.isCollapsed ||
        !oldValue.selection.isCollapsed ||
        next.length != oldValue.text.length + 1 ||
        pos < 1 ||
        next[pos - 1] != '\n') {
      return newValue;
    }
    final left = next.substring(0, pos - 1);
    final line = left.substring(left.lastIndexOf('\n') + 1);
    final leading = RegExp(r'^[ \t]*').firstMatch(line)![0]!;
    final opened = line.trimRight().endsWith('{');
    final indentation = leading + (opened ? '  ' : '');
    final trail = opened && next.substring(pos).startsWith('}')
        ? '\n$leading'
        : '';
    return TextEditingValue(
      text: next.replaceRange(pos, pos, '$indentation$trail'),
      selection: TextSelection.collapsed(offset: pos + indentation.length),
    );
  }
}

extension _ScriptField on _ScriptEditorState {
  Widget _field(BuildContext c, int line) {
    final scaler = MediaQuery.textScalerOf(c).clamp(maxScaleFactor: 1.35);
    final style = _mono.copyWith(fontSize: scaler.scale(15));
    final painter = TextPainter(
      text: TextSpan(text: 'M', style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final h = painter.height;
    final w = painter.width;
    painter.dispose();
    final gutter = math.max(40.0, 16.0 + _starts.length.toString().length * w);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: gutter,
            height: double.infinity,
            child: CustomPaint(
              painter: _LineNumbers(
                _scroll,
                _starts.length,
                line,
                _issue?.position(_code.text).line,
                h,
                scaler,
              ),
            ),
          ),
          const VerticalDivider(width: 1, color: Tone.stroke),
          const SizedBox(width: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final width = math.max(box.maxWidth, _width * w + 44);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Scrollbar(
                      controller: _horizontal,
                      notificationPredicate: (n) =>
                          n.metrics.axis == Axis.horizontal,
                      child: SingleChildScrollView(
                        controller: _horizontal,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: width,
                          height: box.maxHeight,
                          child: MediaQuery.withNoTextScaling(
                            child: TextField(
                              key: const ValueKey('script-code'),
                              controller: _code,
                              focusNode: _focus,
                              undoController: _history,
                              scrollController: _scroll,
                              maxLines: null,
                              minLines: null,
                              expands: true,
                              keyboardType: TextInputType.multiline,
                              keyboardAppearance: Brightness.dark,
                              autocorrect: false,
                              enableSuggestions: false,
                              smartQuotesType: SmartQuotesType.disabled,
                              smartDashesType: SmartDashesType.disabled,
                              enableIMEPersonalizedLearning: false,
                              textAlignVertical: TextAlignVertical.top,
                              style: style,
                              cursorColor: Tone.mint,
                              cursorWidth: 2,
                              strutStyle: StrutStyle.fromTextStyle(
                                style,
                                forceStrutHeight: true,
                              ),
                              inputFormatters: const [_Indent()],
                              decoration: null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_code.text.isEmpty)
                      IgnorePointer(
                        child: ExcludeSemantics(
                          child: SingleChildScrollView(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(3, 0, 16, 0),
                              child: Text(
                                widget.kind == null
                                    ? '// 定义词条响应的事件与行为\n// 用 level 读取层数\n// 留空可作为标记被其他代码读取'
                                    : '// 从这里编写卡牌脚本\n// on 声明事件，fn 定义函数\n// 打开「编程参考」查找可用接口',
                                style: style.copyWith(
                                  color: Tone.dim,
                                  fontSize: 13.5,
                                ),
                                textScaler: TextScaler.noScaling,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(bool compact) {
    Widget key(String id, String tip, IconData icon, VoidCallback? action) =>
        IconButton(
          key: ValueKey('script-$id'),
          tooltip: tip,
          icon: Icon(icon, size: 18),
          onPressed: action,
          constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
          visualDensity: VisualDensity.compact,
        );
    return Container(
      height: 43,
      decoration: const BoxDecoration(
        color: Color(0xff142729),
        border: Border(bottom: thin),
      ),
      child: Row(
        children: [
          ValueListenableBuilder<UndoHistoryValue>(
            valueListenable: _history,
            builder: (_, state, child) => Row(
              children: [
                key(
                  'undo',
                  '撤销',
                  Icons.undo,
                  state.canUndo ? _history.undo : null,
                ),
                key(
                  'redo',
                  '重做',
                  Icons.redo,
                  state.canRedo ? _history.redo : null,
                ),
              ],
            ),
          ),
          key('find', '查找', Icons.search, _showFind),
          key('copy', '复制代码', Icons.copy_outlined, () async {
            await Clipboard.setData(ClipboardData(text: _code.text));
            if (mounted) notice(context, '已复制脚本');
          }),
          key('complete', '补全 · Ctrl + 空格', Icons.auto_fix_high, _complete),
          PopupMenuButton<String>(
            key: const ValueKey('script-files'),
            tooltip: '脚本文件',
            onSelected: _file,
            enabled: !_running,
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'open',
                key: ValueKey('script-import'),
                child: Text('导入脚本'),
              ),
              PopupMenuItem(
                value: 'save',
                key: const ValueKey('script-export'),
                enabled: _code.text.isNotEmpty,
                child: const Text('导出脚本 · .ls'),
              ),
            ],
          ),
          const VerticalDivider(width: 8, indent: 10, endIndent: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in [
                    '⇥',
                    '{}',
                    '()',
                    '""',
                    ';',
                    ',',
                    '.',
                    '[]',
                    '=',
                    '+',
                    '-',
                    '!',
                    '<',
                    '>',
                    '&&',
                    '||',
                    '//',
                  ])
                    TextButton(
                      key: ValueKey('script-key-$s'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(36, 38),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => _insert(switch (s) {
                        '⇥' => '  ',
                        '{}' => '{¦}',
                        '()' => '(¦)',
                        '""' => '"¦"',
                        '[]' => '[¦]',
                        _ => s,
                      }),
                      child: s == '⇥'
                          ? const Icon(Icons.format_indent_increase, size: 18)
                          : Text(
                              s,
                              style: _mono.copyWith(
                                color: Tone.cyan,
                                fontSize: 14,
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _findBar() => Row(
    children: [
      const SizedBox(width: 8),
      Expanded(
        child: TextField(
          key: const ValueKey('script-query'),
          controller: _find,
          focusNode: _findFocus,
          decoration: const InputDecoration(
            hintText: '在代码中查找',
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          onSubmitted: (_) => _findNext(),
        ),
      ),
      IconButton(
        tooltip: '上一个',
        icon: const Icon(Icons.expand_less),
        onPressed: () => _findNext(reverse: true),
      ),
      IconButton(
        tooltip: '下一个',
        icon: const Icon(Icons.expand_more),
        onPressed: _findNext,
      ),
      IconButton(
        tooltip: '关闭查找',
        icon: const Icon(Icons.close),
        onPressed: () => _hideFind(),
      ),
    ],
  );

  Widget _completion() {
    final data = ScriptHelp.complete(_code.text, _caret, _index);
    return Row(
      children: [
        Expanded(
          child: data.hints.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(left: 12),
                  child: Text(
                    '没有匹配的符号',
                    style: TextStyle(color: Tone.secondary),
                  ),
                )
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: data.hints.length,
                  key: ValueKey('suggest-${data.start}'),
                  itemBuilder: (context, index) {
                    final h = data.hints[index];
                    return TextButton(
                      key: ValueKey('complete-${h.symbol}'),
                      onPressed: () => _use(h, start: data.start),
                      child: Text(
                        h.label,
                        style: _mono.copyWith(fontSize: 13, color: Tone.mint),
                      ),
                    );
                  },
                ),
        ),
        IconButton(
          tooltip: '关闭补全',
          icon: const Icon(Icons.close),
          onPressed: _complete,
        ),
      ],
    );
  }
}
