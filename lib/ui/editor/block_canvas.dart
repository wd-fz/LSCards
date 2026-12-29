part of 'block_studio.dart';

class _Dots extends CustomPainter {
  const _Dots();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x3c77a699);
    for (var y = 9.0; y < size.height; y += 19) {
      for (var x = 9.0; x < size.width; x += 19) {
        canvas.drawCircle(Offset(x, y), .88, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots oldDelegate) => false;
}

/// A cap starts an event or function. Each statement has a matching tab and
/// notch. Containers carry the same color down into their child stacks.
class _Jigsaw extends CustomPainter {
  const _Jigsaw(this.color, this.cap);
  final Color color;
  final bool cap;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(0, 7)
      ..quadraticBezierTo(0, 0, 7, 0);
    if (w > 78) {
      if (cap) {
        path
          ..lineTo(16, 0)
          ..quadraticBezierTo(40, -12, 70, 0);
      } else {
        path
          ..lineTo(19, 0)
          ..lineTo(24, 5)
          ..lineTo(42, 5)
          ..lineTo(47, 0);
      }
    }
    path
      ..lineTo(w - 7, 0)
      ..quadraticBezierTo(w, 0, w, 7)
      ..lineTo(w, h - 7)
      ..quadraticBezierTo(w, h, w - 7, h);
    if (w > 78) {
      path
        ..lineTo(47, h)
        ..lineTo(42, h + 5)
        ..lineTo(24, h + 5)
        ..lineTo(19, h);
    }
    path
      ..lineTo(7, h)
      ..quadraticBezierTo(0, h, 0, h - 7)
      ..close();
    canvas.drawPath(
      path.shift(const Offset(0, 2)),
      Paint()..color = Colors.black45,
    );
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white24
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Jigsaw oldDelegate) =>
      oldDelegate.color != color || oldDelegate.cap != cap;
}

class _Socket extends CustomPainter {
  const _Socket(this.color, this.border, this.flag);
  final Color color, border;
  final bool flag;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = flag
        ? (Path()
            ..moveTo(0, h / 2)
            ..lineTo(11, 0)
            ..lineTo(w - 11, 0)
            ..lineTo(w, h / 2)
            ..lineTo(w - 11, h)
            ..lineTo(11, h)
            ..close())
        : (Path()..addRRect(
            RRect.fromRectAndRadius(
              Offset.zero & size,
              Radius.circular(math.min(17, h * .5)),
            ),
          ));
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = border,
    );
  }

  @override
  bool shouldRepaint(_Socket old) =>
      old.color != color || old.border != border || old.flag != flag;
}

extension _Workspace on BlockStudioState {
  static const _bold = TextStyle(
    color: Colors.white,
    fontWeight: FontWeight.bold,
    fontSize: 14,
    height: 1.3,
  );

  BlockGroup _group(ScriptBlock block) => switch (block.kind) {
    BlockKind.event || BlockKind.target => BlockGroup.event,
    BlockKind.function => BlockGroup.function,
    BlockKind.comment => BlockGroup.note,
    BlockKind.call => BlockCatalog.groupOf(block.value),
    BlockKind.evaluate => _group(block.inputs.single),
    BlockKind.assign ||
    BlockKind.bind ||
    BlockKind.number ||
    BlockKind.text ||
    BlockKind.member ||
    BlockKind.variable => BlockGroup.data,
    BlockKind.unary || BlockKind.binary || BlockKind.flag => BlockGroup.logic,
    _ => BlockGroup.flow,
  };

  String _title(ScriptBlock block) {
    final value = block.value;
    return switch (block.kind) {
      BlockKind.program => '全部积木',
      BlockKind.event =>
        '当 ${catalog.eventTitle(value)}${value == "signal" ? "「${block.name}」" : ""}',
      BlockKind.target => '手选目标',
      BlockKind.function => '定义 ${block.value}',
      BlockKind.comment =>
        block.value.trim().isEmpty ? '备注' : block.value.trim(),
      BlockKind.each => '遍历单位',
      BlockKind.branch => '如果',
      BlockKind.repeat => '重复',
      BlockKind.next => '跳过本轮',
      BlockKind.stop => '退出循环',
      BlockKind.result => block.inputs.isEmpty ? '提前结束' : '返回',
      BlockKind.evaluate => _title(block.inputs.single),
      BlockKind.bind => value == 'let' ? '定义常量' : '定义变量',
      BlockKind.assign => BlockCatalog.assignments[value] ?? value,
      BlockKind.number => value,
      BlockKind.text => _literal(block),
      BlockKind.variable => BlockCatalog.variables[value] ?? value,
      BlockKind.flag => value == 'true' ? '真' : '假',
      BlockKind.unary => value == '!' ? '非' : '−',
      BlockKind.binary => BlockCatalog.operators[value] ?? value,
      BlockKind.call => BlockCatalog.calls[value] ?? value,
      BlockKind.member => catalog.property(
        value,
        doc.output(block.inputs.single),
      ),
    };
  }

  String _literal(ScriptBlock block) {
    final where = doc.location(block);
    final ref = where == null ? null : doc.reference(where);
    return ref != null
        ? catalog.referenceTitle(ref, block.value)
        : '“${block.value}”';
  }

  Widget _canvas() => CustomPaint(
    painter: const _Dots(),
    child: LayoutBuilder(
      builder: (context, c) {
        if (doc.declarations.isEmpty) return _empty(c);
        final world = math.max(c.maxWidth, _zoom * _minimumWidth);
        return Scrollbar(
          controller: _vertical,
          child: SingleChildScrollView(
            controller: _vertical,
            child: SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: world,
                child: FittedBox(
                  alignment: Alignment.topLeft,
                  fit: BoxFit.fitWidth,
                  child: SizedBox(
                    width: world / _zoom,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        c.maxWidth > 550 ? 27 : 10,
                        10,
                        c.maxWidth > 550 ? 25 : 10,
                        42,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _stack(doc.root, BlockPart.body),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _addEventButton(),
                              OutlinedButton.icon(
                                key: const ValueKey('block-function'),
                                onPressed: () => _newFunction(),
                                icon: const Icon(Icons.functions, size: 17),
                                label: const Text('定义函数'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _addEventButton() => FilledButton.tonalIcon(
    key: const ValueKey('block-event'),
    onPressed: () => _add(_end, events: true),
    icon: const Icon(Icons.add, size: 18),
    label: const Text('添加事件'),
  );

  Widget _empty(BoxConstraints c) {
    final wide = c.maxWidth > 400;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 490),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.extension_outlined,
                      size: wide ? 26 : 21,
                      color: Tone.gold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('从一个事件开始', style: heading(wide ? 23 : 19)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '先选触发时机，再往下接动作。点击圆形或菱形插槽，就能替换数值和条件。',
                  style: TextStyle(
                    color: Tone.secondary,
                    height: 1.65,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _addEventButton(),
                    OutlinedButton.icon(
                      key: const ValueKey('block-function'),
                      onPressed: _newFunction,
                      icon: const Icon(Icons.functions, size: 17),
                      label: const Text('定义函数'),
                    ),
                    if (widget.kind?.isUnit == true ||
                        widget.kind == CardKind.order)
                      OutlinedButton.icon(
                        key: const ValueKey('block-target'),
                        onPressed: () => _addTarget(),
                        icon: const Icon(Icons.gps_fixed, size: 16),
                        label: const Text('手选目标'),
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

  Widget _stack(ScriptBlock parent, BlockPart part) {
    final items = parent.children(part);
    final top = parent == doc.root;
    // Give long scripts a bounded widget footprint. The execution order and
    // insertion points are always absolute, including at the page boundary.
    const limit = BlockStudioState._pageSize;
    final page = _pages[(parent, part)] ?? 0;
    final first = page * limit;
    final end = math.min(first + limit, items.length);
    Widget jump(bool forward) {
      final pos = forward ? end : math.max(0, first - limit);
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: ValueKey(
            'page-${top ? 'root' : doc.span(parent).start}-${part.name}-$pos',
          ),
          onPressed: () {
            final b = items[pos];
            _refresh(() => _choose(b));
            _reveal(b);
          },
          icon: Icon(
            forward ? Icons.arrow_downward : Icons.arrow_upward,
            size: 16,
          ),
          label: Text(
            '${forward ? "下一段" : "上一段"}  ${pos + 1}–${math.min(items.length, pos + limit)} / ${items.length}',
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (first > 0) jump(false),
        for (var i = first; i <= end; i++) ...[
          _gap(BlockSlot(parent, part, i), top, items.isEmpty),
          if (i < end) _statementTile(items[i]),
        ],
        if (end < items.length) jump(true),
      ],
    );
  }

  Widget _gap(BlockSlot slot, bool top, bool empty) {
    final focus =
        _slot.parent == slot.parent &&
        _slot.part == slot.part &&
        _slot.index == slot.index;
    final last = slot.index == slot.siblings.length;
    final plus = !top && (last || empty || focus);
    return DragTarget<_Cargo>(
      onWillAcceptWithDetails: (d) => _canDrop(slot, d.data),
      onAcceptWithDetails: (d) => _drop(slot, d.data),
      hitTestBehavior: HitTestBehavior.opaque,
      builder: (context, candidates, _) {
        final over = candidates.isNotEmpty;
        final prominent = over || _dragging || plus;
        final color = over
            ? Tone.gold
            : focus
            ? Tone.mint
            : Tone.secondary;
        // Targets must stay in the same place as a drag begins and ends.
        final height = plus
            ? (empty ? 42.0 : 34.0)
            : top
            ? 23.0
            : 18.0;
        return GestureDetector(
          key: ValueKey(
            'gap-${top ? 'root' : doc.span(slot.parent).start}-${slot.part.name}-${slot.index}',
          ),
          onTap: () => _add(slot),
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: height,
            alignment: Alignment.centerLeft,
            margin: EdgeInsets.only(left: top ? 0 : 5),
            child: prominent
                ? Row(
                    children: [
                      Icon(
                        over ? Icons.south_rounded : Icons.add_circle_outline,
                        size: 16,
                        color: color,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          over
                              ? '放到这里'
                              : top
                              ? '添加声明'
                              : empty
                              ? '添加第一块动作'
                              : '添加动作',
                          style: TextStyle(
                            fontSize: 12,
                            color: color,
                            fontWeight: focus
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          maxLines: 1,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Divider(
                          color: color.withValues(alpha: over ? .95 : .26),
                          height: 1,
                        ),
                      ),
                    ],
                  )
                : null,
          ),
        );
      },
    );
  }

  Widget _statementTile(ScriptBlock b) {
    final group = _group(b);
    final selected =
        _selected == b || _selected != null && _statement(doc, _selected!) == b;
    final problem = _problem;
    final bad = problem != null && _statement(doc, problem) == b;
    final folded = _closed.contains(b);
    final color = selected
        ? Color.lerp(group.color, Colors.white, .095)!
        : group.color;
    final outline = bad
        ? Tone.red
        : selected
        ? Tone.gold
        : Colors.transparent;
    void select() => _refresh(() => _choose(b));
    return Container(
      key: _anchor(b),
      alignment: Alignment.topLeft,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: outline, width: 1.7),
      ),
      padding: const EdgeInsets.all(2.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(
            painter: _Jigsaw(color, b.kind.declaration),
            child: GestureDetector(
              key: ValueKey('block-${b.kind.name}-${doc.span(b).start}'),
              behavior: HitTestBehavior.opaque,
              onTap: select,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 5, 3, 4),
                child: Row(
                  children: [
                    Draggable<_Cargo>(
                      key: ValueKey('block-drag-${doc.span(b).start}'),
                      data: (block: b, choice: null),
                      feedback: _ghost(_title(b), group),
                      onDragStarted: () => _drag(true),
                      onDragEnd: (_) => _drag(false),
                      child: const SizedBox(
                        width: 26,
                        height: 35,
                        child: Icon(
                          Icons.drag_indicator,
                          size: 17,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Wrap(
                        spacing: 7,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: _header(b),
                      ),
                    ),
                    if (b.kind.container)
                      _small(
                        folded ? '展开' : '收起',
                        folded
                            ? Icons.chevron_right_rounded
                            : Icons.expand_more_rounded,
                        () => _refresh(() {
                          if (!_closed.remove(b)) _closed.add(b);
                        }),
                      ),
                    if (!b.kind.container)
                      _small('编辑积木', Icons.more_horiz, () => _settings(b)),
                  ],
                ),
              ),
            ),
          ),
          if (b.kind.container && !folded) ...[
            _body(b, BlockPart.body, color),
            if (b.kind == BlockKind.branch && b.hasElse) ...[
              Container(
                color: color,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                child: const Text('否则', style: _bold),
              ),
              _body(b, BlockPart.alternate, color),
            ],
            SizedBox(
              height: 11,
              child: CustomPaint(painter: _Jigsaw(color, false)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _small(String label, IconData icon, VoidCallback tap) => Semantics(
    label: label,
    button: true,
    child: GestureDetector(
      onTap: tap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 31,
        height: 33,
        child: Icon(icon, size: 18, color: Colors.white),
      ),
    ),
  );

  Widget _body(ScriptBlock b, BlockPart part, Color color) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(left: BorderSide(width: 8, color: color)),
      color: Tone.deep.withValues(alpha: .35),
    ),
    child: Padding(
      padding: const EdgeInsets.only(left: 15),
      child: _stack(b, part),
    ),
  );

  Widget _badge(String name, VoidCallback tap) => GestureDetector(
    onTap: tap,
    child: Container(
      decoration: BoxDecoration(color: Colors.black26, borderRadius: corners),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 9),
      child: Text(
        '$name ▾',
        style: _bold,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );

  List<Widget> _header(ScriptBlock b) {
    void settings() => _settings(b);
    Widget text(String s) => Text(s, style: _bold);
    final title = _title(b);
    final closed = _closed.contains(b);
    return [
      if (b.kind == BlockKind.event) ...[
        const Icon(Icons.bolt_rounded, color: Color(0xffffde86), size: 19),
        _badge(title, settings),
      ] else if (b.kind == BlockKind.evaluate) ...[
        if (b.inputs.single.kind == BlockKind.call)
          ..._call(b.inputs.single, top: true)
        else
          _socket(b.inputs.single),
      ] else if (b.kind == BlockKind.function) ...[
        _badge(title, settings),
        for (final p in b.parameters)
          _badge('${p.name} · ${p.type.caption}', settings),
        text('→ ${b.result.caption}'),
      ] else if (b.kind == BlockKind.assign) ...[
        _badge(b.name, settings),
        _badge(title, settings),
      ] else if (b.kind == BlockKind.comment)
        GestureDetector(
          onTap: settings,
          child: Text('﹟ $title', style: _bold),
        )
      else ...[
        text(title),
        if (b.kind == BlockKind.target)
          _badge(BlockCatalog.targets[b.value] ?? b.value, settings),
        if (b.kind == BlockKind.bind || b.kind == BlockKind.each) ...[
          _badge(b.name, settings),
          text(b.kind == BlockKind.bind ? '为' : '来自'),
        ],
      ],
      if (closed)
        text('· ${b.body.length + b.alternate.length} 块')
      else if (b.kind != BlockKind.evaluate) ...[
        if ((b.kind == BlockKind.target || b.kind == BlockKind.event)) ...[
          if (b.inputs.isEmpty)
            _badge(
              b.kind == BlockKind.target ? '+ 筛选' : '+ 条件',
              () => _condition(b),
            )
          else
            text(b.kind == BlockKind.target ? '满足' : '且'),
        ],
        for (final value in b.inputs) _socket(value),
        if (b.kind == BlockKind.repeat) text('次'),
        if (b.kind == BlockKind.branch && !b.hasElse)
          _badge('+ 否则', () => _replace(b, b.copyWith(hasElse: true))),
      ],
    ];
  }

  List<Widget> _call(ScriptBlock call, {bool top = false}) {
    final name = call.value;
    final api = ScriptApi.functions[name];
    final labels =
        doc.functions[name]?.parameters.map((p) => p.name).toList() ??
        BlockCatalog.arguments[name];
    final args = call.inputs;
    final title = Text(_title(call), style: _bold);
    return [
      if (top)
        GestureDetector(
          key: _anchor(call),
          onTap: () => _changeAction(doc.location(call)!.parent),
          child: Tooltip(message: api?.help ?? name, child: title),
        )
      else
        title,
      for (final (i, arg) in args.indexed) ...[
        if (labels != null && labels.length > i)
          Text(
            labels[i],
            style: const TextStyle(color: Color(0xffe1edf0), fontSize: 12),
          ),
        _socket(arg),
      ],
      if (api != null && api.optional > 0)
        if (args.length < api.parameters.length)
          _badge(
            '+ 层数',
            () => _replace(
              call,
              call.copyWith(
                inputs: [...args, ScriptBlock(BlockKind.number, '1')],
              ),
            ),
          )
        else
          _small(
            '省略层数',
            Icons.remove_circle_outline,
            () => _replace(
              call,
              call.copyWith(inputs: args.sublist(0, args.length - 1)),
            ),
          ),
    ];
  }

  Widget _socket(ScriptBlock b) {
    final slot = doc.location(b)!;
    final type = doc.output(b);
    final leaf = b.inputs.isEmpty && b.kind != BlockKind.call;
    final flag = type == ScriptType.flag;
    final ink = _group(b);
    final title = _title(b);
    Future<void> open() => _editInput(b);
    final bad = _problem == b;
    final active = _selected == b;
    final content = leaf
        ? Text(
            title,
            style: _bold.copyWith(color: Tone.deep),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          )
        : Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              if (b.kind == BlockKind.binary || b.kind == BlockKind.member)
                _socket(b.inputs.first),
              if (b.kind == BlockKind.call)
                ..._call(b)
              else
                Text(title, style: _bold),
              if (b.kind == BlockKind.binary || b.kind == BlockKind.unary)
                _socket(b.inputs.last),
            ],
          );
    return DragTarget<_Cargo>(
      key: _anchor(b),
      onWillAcceptWithDetails: (d) => _canDrop(slot, d.data),
      onAcceptWithDetails: (d) => _drop(slot, d.data),
      builder: (context, candidates, _) {
        final over = candidates.isNotEmpty;
        return LongPressDraggable<_Cargo>(
          data: (block: b, choice: null),
          feedback: _ghost(title, ink),
          delay: const Duration(milliseconds: 330),
          onDragStarted: () => _drag(true),
          onDragEnd: (_) => _drag(false),
          child: Semantics(
            button: true,
            label: '编辑${type.caption} · $title',
            excludeSemantics: leaf,
            onTap: open,
            child: GestureDetector(
              key: ValueKey('socket-${doc.span(b).start}'),
              behavior: HitTestBehavior.opaque,
              onTap: open,
              child: CustomPaint(
                painter: _Socket(
                  over
                      ? Tone.gold
                      : leaf
                      ? Tone.paper
                      : ink.color,
                  over || active
                      ? Tone.gold
                      : bad
                      ? Tone.red
                      : leaf
                      ? Colors.black38
                      : ink.accent,
                  flag,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: flag ? 15 : 11,
                    vertical: leaf ? 6 : 5,
                  ),
                  child: content,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
