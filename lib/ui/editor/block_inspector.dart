part of 'block_studio.dart';

/// A read-only view of the actual script, including unedited whitespace.
/// Visible lines only. It never creates another editable text controller.
class _BlockInspector extends StatefulWidget {
  const _BlockInspector({
    required this.doc,
    required this.selection,
    required this.title,
    required this.locate,
    required this.close,
  });
  final ScriptBlocks doc;
  final ScriptBlock? selection;
  final String title;
  final ValueChanged<int> locate;
  final VoidCallback close;

  @override
  State<_BlockInspector> createState() => _BlockInspectorState();
}

class _BlockInspectorState extends State<_BlockInspector> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  late List<int> _starts;
  late double _width;
  static const _style = TextStyle(
    fontFamily: 'NotoMono',
    fontFamilyFallback: ['HarborSans'],
    fontSize: 13,
    height: 1.5,
    letterSpacing: 0,
    color: Tone.secondary,
  );
  BlockSpan? get _span =>
      widget.selection == null ? null : widget.doc.span(widget.selection!);

  @override
  void initState() {
    super.initState();
    _lines();
    _reveal();
  }

  @override
  void didUpdateWidget(_BlockInspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.doc != oldWidget.doc) _lines();
    if (widget.doc != oldWidget.doc ||
        widget.selection != oldWidget.selection) {
      _reveal();
    }
  }

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _lines() {
    _starts = [0];
    var length = 0, widest = 0;
    for (final (i, c) in widget.doc.source.codeUnits.indexed) {
      if (c == 10) {
        _starts.add(i + 1);
        length = 0;
      } else {
        length += c == 9
            ? 8
            : c < 128
            ? 1
            : 2;
        widest = math.max(widest, length);
      }
    }
    _width = 64 + widest * 8.0;
  }

  double get _scale => MediaQuery.textScalerOf(context).scale(13) / 13;
  double get _height => 24 * _scale;

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_vertical.hasClients) return;
      final offset = _span?.start ?? 0;
      final row = _starts.lastIndexWhere((i) => i <= offset);
      final v = _vertical.position, y = row * _height;
      if (y < v.pixels || y + _height > v.pixels + v.viewportDimension) {
        _vertical.jumpTo(
          (y - v.viewportDimension * .25).clamp(0.0, v.maxScrollExtent),
        );
      }
      if (!_horizontal.hasClients) return;
      final h = _horizontal.position;
      final prefix = widget.doc.source.substring(_starts[row], offset);
      final x =
          44 +
          prefix.codeUnits.fold(0, (n, c) => n + (c < 128 ? 1 : 2)) *
              8 *
              _scale;
      if (x < h.pixels || x + 36 > h.pixels + h.viewportDimension) {
        _horizontal.jumpTo(
          (x - h.viewportDimension * .45).clamp(0.0, h.maxScrollExtent),
        );
      }
    });
  }

  String _help() {
    var b = widget.selection;
    if (b == null) return '选择一块积木查看用途，点代码行可跳到对应积木。';
    if (b.kind == BlockKind.evaluate) b = b.inputs.first;
    final key = b.value;
    return switch (b.kind) {
      BlockKind.event =>
        ScriptApi.specialEvents[key] ?? '事件发生时，从上到下执行其中的动作。可添加额外触发条件。',
      BlockKind.target => '选择手动指定目标的范围。加入条件可以继续筛选可选目标。',
      BlockKind.function => '参数仅在函数体内可用。可从其他事件或函数调用这段积木。',
      BlockKind.bind =>
        key == 'let' ? '常量只赋值一次，在同一段和内层积木中可用。' : '变量可以在后续动作中读取和修改。',
      BlockKind.branch => '根据菱形条件的结果执行其中一条分支。',
      BlockKind.each => '依次取出列表里的每个单位，执行内部动作。',
      BlockKind.repeat => '重复指定次数，退出循环可提前停止。',
      BlockKind.comment => '注释方便记录设计思路，不影响战斗。',
      BlockKind.call => ScriptApi.functions[key]?.help ?? '调用自定义函数「$key」。',
      BlockKind.variable => ScriptHelp.names[key] ?? '读取当前范围中的变量。',
      BlockKind.member => ScriptHelp.properties[key] ?? '读取对象属性。',
      _ when b.kind.expression => '点参数修改或嵌套表达式。长按后拖动可以交换类型匹配的参数。',
      _ => '选择积木进行编辑，拖动左侧手柄改变执行顺序。',
    };
  }

  Widget _line(BuildContext context, int i) {
    final source = widget.doc.source;
    final start = _starts[i];
    final end = i + 1 < _starts.length ? _starts[i + 1] - 1 : source.length;
    final line = source.substring(start, end);
    final span = _span;
    final active = span != null && span.start < end && span.end > start;
    final a = active ? math.max(start, span.start) - start : 0;
    final b = active ? math.min(end, span.end) - start : 0;
    return InkWell(
      key: ValueKey('block-code-line-$i'),
      onTap: line.trim().isEmpty
          ? null
          : () => widget.locate(start + line.length - line.trimLeft().length),
      child: ColoredBox(
        color: active ? Tone.high : Colors.transparent,
        child: Row(
          children: [
            SizedBox(
              width: 42 * _scale,
              child: Text(
                '${i + 1}',
                textAlign: TextAlign.right,
                style: _style.copyWith(
                  fontSize: 11,
                  color: active ? Tone.gold : Tone.outline,
                ),
              ),
            ),
            SizedBox(width: 9 * _scale),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: _style,
                  children: [
                    TextSpan(text: line.substring(0, a)),
                    if (active)
                      TextSpan(
                        text: line.substring(a, b),
                        style: const TextStyle(
                          color: Tone.mint,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    TextSpan(text: line.substring(b)),
                  ],
                ),
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selection;
    return Material(
      color: Tone.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: Row(
              children: [
                const Icon(Icons.code, size: 18, color: Tone.mint),
                const SizedBox(width: 8),
                Expanded(child: Text('代码预览', style: heading(15))),
                IconButton(
                  key: const ValueKey('block-preview-close'),
                  tooltip: '收起预览',
                  onPressed: widget.close,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => Scrollbar(
                controller: _vertical,
                child: SingleChildScrollView(
                  controller: _horizontal,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: math.max(c.maxWidth, _width * _scale),
                    child: ListView.builder(
                      controller: _vertical,
                      itemCount: _starts.length,
                      itemExtent: _height,
                      itemBuilder: _line,
                      padding: const EdgeInsets.symmetric(vertical: 5),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 148),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: heading(15, color: Tone.gold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (selected != null && selected.kind.expression)
                    Text(
                      '输出 · ${widget.doc.output(selected).caption}',
                      style: const TextStyle(color: Tone.mint, fontSize: 12),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    _help(),
                    style: const TextStyle(
                      color: Tone.secondary,
                      fontSize: 13,
                      height: 1.5,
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
}
