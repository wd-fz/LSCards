part of 'block_studio.dart';

extension _Controls on BlockStudioState {
  Widget _tools(bool wide, bool short, bool canInspect) {
    Widget action(String key, String tip, IconData icon, VoidCallback? run) =>
        Tooltip(
          message: tip,
          excludeFromSemantics: true,
          child: IconButton(
            key: ValueKey(key),
            icon: Icon(icon, size: 19, semanticLabel: tip),
            onPressed: run,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        );
    return Container(
      height: short ? 38 : 46,
      color: Tone.ground,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (!wide)
              TextButton.icon(
                key: const ValueKey('block-library'),
                onPressed: () => _add(_slot),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('积木库'),
              ),
            action('script-undo', '撤销', Icons.undo, widget.undo),
            action('script-redo', '重做', Icons.redo, widget.redo),
            const VerticalDivider(width: 10, indent: 10, endIndent: 10),
            action(
              'block-zoom-out',
              '缩小',
              Icons.remove,
              _zoom > .61 ? () => _refresh(() => _zoom -= .1) : null,
            ),
            TextButton(
              key: const ValueKey('block-zoom-reset'),
              onPressed: () => _refresh(() => _zoom = 1),
              style: TextButton.styleFrom(
                minimumSize: const Size(45, 36),
                padding: const EdgeInsets.all(2),
              ),
              child: Text(
                '${(_zoom * 100).round()}%',
                style: figures(14, color: Tone.paper),
              ),
            ),
            action(
              'block-zoom-in',
              '放大',
              Icons.add,
              _zoom < 1.49 ? () => _refresh(() => _zoom += .1) : null,
            ),
            action('script-find', '查找积木', Icons.search, findBlock),
            action(
              'block-collapse',
              _closed.isEmpty ? '折叠全部' : '展开全部',
              _closed.isEmpty ? Icons.unfold_less : Icons.unfold_more,
              () => _refresh(() {
                if (_closed.isEmpty) {
                  _closed.addAll(
                    doc.declarations.where((b) => b.kind.container),
                  );
                } else {
                  _closed.clear();
                }
              }),
            ),
            if (canInspect)
              action(
                'block-preview',
                _inspect ? '收起代码预览' : '显示代码预览',
                _inspect ? Icons.view_sidebar : Icons.view_sidebar_outlined,
                () => _refresh(() => _inspect = !_inspect),
              ),
            widget.files,
            action('block-help', '积木操作说明', Icons.help_outline, _help),
            if (wide) ...[
              const VerticalDivider(width: 14, indent: 10, endIndent: 10),
              Text(
                '${doc.declarations.where((b) => b.kind == BlockKind.event).length} 个事件  ·  ${doc.root.walk.length - 1} 块',
                style: const TextStyle(fontSize: 12, color: Tone.secondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _help() => _modal<void>(
    context,
    '积木操作',
    ListView(
      padding: const EdgeInsets.all(18),
      children: [
        for (final (name, text) in const [
          ('事件与动作', '选择事件或函数，点「添加动作」。依次接上操作，或把积木从左侧拖进任一插入缝。'),
          ('圆形数值与菱形条件', '点击插槽，可以改数值、选变量、读属性、嵌套函数或运算。长按一个参数再拖到另一个兼容的插槽会交换两者。'),
          ('整理执行顺序', '拖动左边的六点手柄可移动整段，含所有分支。也可以用下方的上移、下移、复制、粘贴。'),
          (
            '键盘操作',
            '选中积木后，Ctrl 或 ⌘ 配合 C、V 可复制、粘贴，配合 D 创建副本。用 Alt + ↑ / ↓ 调整顺序，按 Delete 删除选中的语句。',
          ),
          ('自定义函数', '添加参数并指定返回类型。调用积木自动跟随参数顺序。查询事件的每条路径都要有返回值。'),
          ('验证与试算', '点下方错误或试算轨迹会跳到对应积木。切到代码可以看完整脚本。改动可以撤销，点击应用才会更新草稿。'),
        ]) ...[
          Text(name, style: heading(16, color: Tone.gold)),
          const SizedBox(height: 4),
          Text(text, style: const TextStyle(height: 1.6, color: Tone.paper)),
          const SizedBox(height: 16),
        ],
      ],
    ),
    height: 485,
  );

  void _chooseValue() {
    bool socket(ScriptBlock b) =>
        b.kind.expression && doc.location(b)!.parent.kind != BlockKind.evaluate;
    final value =
        _selected?.walk.where(socket).firstOrNull ??
        doc.root.walk.where(socket).firstOrNull;
    if (value == null) {
      notice(context, '先添加带参数的动作或条件。');
      return;
    }
    _refresh(() {
      _choose(value);
      _values = true;
    });
    _reveal(value);
  }

  Widget _library() {
    final slot = _slot;
    final value =
        _values &&
            _selected?.kind.expression == true &&
            doc.location(_selected!)?.parent.kind != BlockKind.evaluate
        ? _selected
        : null;
    final input = value == null ? null : doc.location(value)!;
    final catalogItems = input != null
        ? catalog.values(input)
        : slot.top
        ? catalog.headers()
        : catalog.statements(slot);
    final title = input != null
        ? '${doc.expected(input).caption} · 拖到插槽或点选替换'
        : slot.top
        ? '添加事件、目标或函数'
        : '${_title(slot.parent)}${slot.part == BlockPart.alternate ? " · 否则" : ""}';
    return ColoredBox(
      color: Tone.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 9, 7),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('积木库', style: heading(17)),
                  ),
                ),
                _Tab(
                  id: 'headers',
                  label: '事件',
                  onTap: () => _refresh(() {
                    _headers = true;
                    _values = false;
                  }),
                  active: input == null && slot.top,
                ),
                const SizedBox(width: 4),
                _Tab(
                  id: 'actions',
                  label: '动作',
                  onTap: () {
                    if (_cursor?.top == false) {
                      _refresh(() {
                        _headers = false;
                        _values = false;
                      });
                    } else {
                      final first = doc.declarations
                          .where((b) => b.kind.container)
                          .firstOrNull;
                      if (first == null) {
                        notice(context, '先添加事件或函数，再接上动作。');
                      } else {
                        _refresh(() => _choose(first));
                      }
                    }
                  },
                  active: input == null && !slot.top,
                ),
                const SizedBox(width: 4),
                _Tab(
                  id: 'values',
                  label: '参数',
                  onTap: _chooseValue,
                  active: input != null,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Text(
              title,
              style: const TextStyle(fontSize: 12, color: Tone.secondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: _Palette(
              key: ValueKey((slot.top, input != null)),
              choices: catalogItems.toList(),
              drag: _drag,
              pick: (choice) {
                if (input == null) {
                  _pick(slot, choice.block);
                } else {
                  _replace(input.siblings[input.index], choice.block);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _canPaste(BlockSlot slot, ScriptBlock b) =>
      slot.accepts(b) &&
      !doc.declarations.any(
        (item) =>
            item.kind == b.kind &&
            (b.kind == BlockKind.target ||
                b.kind == BlockKind.event &&
                    item.value == b.value &&
                    ScriptApi.queries.contains(b.value)),
      );

  Future<void> _add(BlockSlot gap, {bool events = false}) async {
    final list = gap.top ? catalog.headers() : catalog.statements(gap);
    final choices = [
      if (_clipboard != null &&
          (!events || _clipboard!.kind == BlockKind.event) &&
          _canPaste(gap, _clipboard!))
        BlockChoice(
          'paste',
          '粘贴 · ${_title(_clipboard!)}',
          _group(_clipboard!),
          _clipboard!,
          '将副本插入此处',
        ),
      ...list.where((c) => !events || c.block.kind == BlockKind.event),
    ];
    _refresh(() {
      _cursor = gap;
      _values = false;
      _headers = gap.top;
      _selected = gap.top ? null : gap.parent;
    });
    final choice = await _modal<BlockChoice>(
      context,
      events
          ? '选择触发事件'
          : gap.top
          ? '添加声明'
          : '添加动作',
      Builder(
        builder: (ctx) => _Palette(
          choices: choices,
          pick: (choice) => Navigator.pop(ctx, choice),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice.id == 'paste') {
      _duplicate(choice.block, gap);
    } else {
      _pick(gap, choice.block);
    }
  }

  void _pick(BlockSlot gap, ScriptBlock b) {
    if (b.kind == BlockKind.function) {
      _newFunction(gap);
    } else if (b.kind == BlockKind.target) {
      _addTarget();
    } else if (b.kind == BlockKind.comment ||
        b.kind == BlockKind.bind ||
        b.kind == BlockKind.each ||
        b.kind == BlockKind.event && b.value == 'signal') {
      _nameNew(gap, b);
    } else {
      _insert(gap, b);
    }
  }

  BlockSlot? _pastePoint(ScriptBlock? selected, ScriptBlock? copy) {
    if (copy == null) return null;
    if (!copy.kind.expression) {
      final gap = copy.kind.declaration ? _end : _slot;
      return _canPaste(gap, copy) ? gap : null;
    }
    if (selected == null || !selected.kind.expression) return null;
    final slot = doc.location(selected)!;
    if (slot.parent.kind == BlockKind.evaluate ||
        doc.reference(slot) != null && copy.kind != BlockKind.text ||
        !doc.expected(slot).accepts(doc.output(copy, doc.scope(slot)))) {
      return null;
    }
    return slot;
  }

  void _moveOne(ScriptBlock b, bool up) {
    final point = doc.location(b)!;
    final offset = point.index + (up ? -1 : 2);
    if (offset < 0 || offset > point.siblings.length) return;
    _edit(() => doc.move(b, point.at(offset)), focus: b);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.widget is EditableText ||
        focused?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final command = keyboard.isMetaPressed || keyboard.isControlPressed;
    final k = event.logicalKey;
    final b = _selected;
    if (command && k == LogicalKeyboardKey.keyV) {
      final slot = _pastePoint(b, _clipboard);
      if (slot == null) return KeyEventResult.ignored;
      _duplicate(_clipboard!, slot);
    } else if (b == null) {
      return KeyEventResult.ignored;
    } else if (command && k == LogicalKeyboardKey.keyC) {
      _refresh(() => _clipboard = b);
    } else if (b.kind.expression) {
      return KeyEventResult.ignored;
    } else if (command && k == LogicalKeyboardKey.keyD) {
      final slot = doc.location(b)!.after;
      if (_canPaste(slot, b)) _duplicate(b, slot);
    } else if (!command && k == LogicalKeyboardKey.delete) {
      _delete(b);
    } else if (keyboard.isAltPressed &&
        (k == LogicalKeyboardKey.arrowUp ||
            k == LogicalKeyboardKey.arrowDown)) {
      _moveOne(b, k == LogicalKeyboardKey.arrowUp);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _actions(ScriptBlock selected) {
    final b = _statement(doc, selected);
    final point = doc.location(b)!;
    final members = point.siblings;
    Widget action(
      String id,
      String title,
      IconData icon,
      VoidCallback? tap, {
      Color? color,
    }) => TextButton.icon(
      key: ValueKey('block-$id'),
      onPressed: tap,
      style: TextButton.styleFrom(
        foregroundColor: color ?? Tone.paper,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      icon: Icon(icon, size: 16),
      label: Text(title, style: const TextStyle(fontSize: 13)),
    );
    final terminal =
        b.kind == BlockKind.stop ||
        b.kind == BlockKind.next ||
        b.kind == BlockKind.result;
    final copy = _clipboard;
    final paste = _pastePoint(selected, copy);
    return Container(
      height: 45,
      decoration: const BoxDecoration(
        color: Tone.panel,
        border: Border(top: thin),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            action(
              'edit',
              '编辑',
              Icons.tune,
              () => _settings(selected),
              color: Tone.mint,
            ),
            if (selected.kind.expression)
              action(
                'parent',
                '选上一级',
                Icons.subdirectory_arrow_left,
                () => _refresh(() => _choose(doc.location(selected)!.parent)),
              ),
            action(
              'insert',
              b.kind.container
                  ? '加入动作'
                  : terminal
                  ? '在上方插入'
                  : '在下方插入',
              Icons.add,
              () => _add(terminal ? point : _next(doc, b)),
              color: Tone.gold,
            ),
            if (b.kind == BlockKind.branch ||
                b.kind == BlockKind.target ||
                b.kind == BlockKind.event)
              action(
                'condition',
                b.kind == BlockKind.branch
                    ? (b.hasElse ? '移除否则' : '添加否则')
                    : (b.inputs.isEmpty ? '添加条件' : '移除条件'),
                Icons.alt_route,
                () => _condition(b),
              ),
            action(
              'up',
              '上移',
              Icons.arrow_upward,
              point.index > 0 ? () => _moveOne(b, true) : null,
            ),
            action(
              'down',
              '下移',
              Icons.arrow_downward,
              point.index + 1 < members.length
                  ? () => _moveOne(b, false)
                  : null,
            ),
            action(
              'copy',
              copy == selected ? '已复制' : '复制',
              copy == selected ? Icons.check : Icons.copy_outlined,
              () => _refresh(() => _clipboard = selected),
              color: copy == selected ? Tone.mint : null,
            ),
            if (paste != null && copy != null)
              action('paste', '粘贴', Icons.paste, () => _duplicate(copy, paste)),
            if (b.kind != BlockKind.target &&
                !(b.kind == BlockKind.event &&
                    ScriptApi.queries.contains(b.value)))
              action(
                'duplicate',
                '创建副本',
                Icons.control_point_duplicate_outlined,
                () => _duplicate(b, point.after),
              ),
            action(
              'remove',
              selected.kind.expression ? '删除整块' : '删除',
              Icons.delete_outline,
              () => _delete(b),
              color: Tone.red,
            ),
          ],
        ),
      ),
    );
  }

  void _duplicate(ScriptBlock original, BlockSlot slot) {
    var next = original.duplicate();
    if (next.kind == BlockKind.function) {
      next = next.copyWith(value: catalog.unique('函数副本'));
    } else if (next.kind == BlockKind.bind) {
      next = next.copyWith(name: catalog.unique('变量副本'));
    }
    _insert(slot, next);
  }

  Future<void> _delete(ScriptBlock b) async {
    if ((b.body.isNotEmpty || b.alternate.isNotEmpty) &&
        !await ask(
          context,
          '删除这组积木？',
          '「${_title(b)}」和其内部动作会一起删除。可以撤销。',
          confirm: '删除',
        )) {
      return;
    }
    if (!mounted) return;
    final parent = doc.location(b)!.parent;
    _edit(
      () => doc.change(remove: b),
      focus: parent != doc.root ? parent : null,
      near: doc.span(b).start,
    );
  }

  Future<void> _condition(ScriptBlock b) async {
    if (b.kind == BlockKind.branch) {
      if (b.alternate.isNotEmpty &&
          !await ask(context, '移除否则分支？', '这会同时移除该分支里的动作。', confirm: '移除')) {
        return;
      }
      if (mounted) {
        _replace(b, b.copyWith(hasElse: !b.hasElse, alternate: const []));
      }
    } else if (b.inputs.isEmpty) {
      _replace(b, b.copyWith(inputs: [ScriptBlock(BlockKind.flag, 'true')]));
    } else {
      _replace(b, b.copyWith(inputs: const []));
    }
  }

  Future<void> _changeAction(ScriptBlock statement) async {
    final gap = doc.location(statement)!;
    final choices = catalog
        .statements(gap)
        .where((c) => c.block.kind == BlockKind.evaluate)
        .toList();
    final next = await _modal<BlockChoice>(
      context,
      '替换动作',
      Builder(
        builder: (ctx) => _Palette(
          choices: choices,
          pick: (choice) => Navigator.pop(ctx, choice),
        ),
      ),
    );
    if (!mounted || next == null) return;
    final old = statement.inputs.single;
    final replacement = next.block.inputs.single;
    final args = replacement.inputs;
    final api = ScriptApi.functions[replacement.value];
    final current = ScriptApi.functions[old.value];
    _replace(
      statement,
      next.block.copyWith(
        inputs: [
          replacement.copyWith(
            inputs: [
              for (final (i, arg) in args.indexed)
                if (i < old.inputs.length &&
                    doc.output(old.inputs[i]) == doc.output(arg) &&
                    api?.ref == current?.ref)
                  old.inputs[i]
                else
                  arg,
            ],
          ),
        ],
      ),
    );
  }
}
