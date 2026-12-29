part of 'block_studio.dart';

Future<String?> _nameDialog(
  BuildContext context,
  String title,
  String seed, {
  String? Function(String)? validate,
  List<String> options = const [],
  bool comment = false,
}) => _modal<String>(
  context,
  title,
  _NameInput(
    seed: seed,
    validate: validate,
    options: options,
    comment: comment,
  ),
  width: 425,
  height: options.isEmpty ? 194 : 315,
);

class _NameInput extends StatefulWidget {
  const _NameInput({
    required this.seed,
    required this.validate,
    required this.options,
    required this.comment,
  });
  final String seed;
  final bool comment;
  final String? Function(String)? validate;
  final List<String> options;
  @override
  State<_NameInput> createState() => _NameInputState();
}

class _NameInputState extends State<_NameInput> {
  late final _value = TextEditingController(
    text: widget.seed,
  )..selection = TextSelection(baseOffset: 0, extentOffset: widget.seed.length);
  String? _error;
  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void submit() {
    final next = widget.comment ? _value.text : _value.text.trim();
    final error = widget.validate?.call(next);
    if (error != null) {
      setState(() => _error = error);
    } else {
      Navigator.pop(context, next);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(14),
    children: [
      TextField(
        key: const ValueKey('block-name'),
        controller: _value,
        autofocus: true,
        maxLength: widget.comment ? null : 64,
        decoration: InputDecoration(
          errorText: _error,
          counterText: '',
          labelText: widget.comment ? '注释内容' : '名称',
        ),
        onSubmitted: (_) => submit(),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const ValueKey('block-confirm'),
        onPressed: submit,
        child: const Text('确定'),
      ),
      if (widget.options.isNotEmpty) ...[
        const SizedBox(height: 9),
        Wrap(
          spacing: 6,
          children: [
            for (final s in widget.options)
              ActionChip(
                label: Text(s),
                onPressed: () {
                  _value.text = s;
                  submit();
                },
              ),
          ],
        ),
      ],
    ],
  );
}

extension _Forms on BlockStudioState {
  Future<String?> _name(ScriptBlock b) {
    final comment = b.kind == BlockKind.comment;
    final signal = b.kind == BlockKind.event;
    final seed = comment ? b.value.trim() : b.name;
    return _nameDialog(
      context,
      comment
          ? '编辑注释'
          : signal
          ? '信号名称'
          : b.kind == BlockKind.each
          ? '循环中的单位名称'
          : b.value == 'let'
          ? '常量名称'
          : '变量名称',
      seed,
      comment: comment,
      options: signal
          ? catalog.references(ScriptRefType.signal, '').toList()
          : const [],
      validate: (value) {
        if (comment) return null;
        if (signal) {
          return ScriptKeyword.validName(value) ? null : '信号名称需要 1 至 20 个字符。';
        }
        if (!BlockTypes.usableName(value) || doc.functions.containsKey(value)) {
          return '请使用未占用的中文或英文名称，可含数字和下划线。';
        }
        return null;
      },
    );
  }

  Future<void> _nameNew(BlockSlot gap, ScriptBlock b) async {
    final name = await _name(b);
    if (name == null || !mounted) return;
    _insert(
      gap,
      b.kind == BlockKind.comment
          ? b.copyWith(value: ' $name')
          : b.copyWith(name: name),
    );
  }

  Future<String?> _chooseSymbol(
    String title,
    Map<String, String> options, {
    String? current,
  }) => _modal<String>(
    context,
    title,
    Builder(
      builder: (ctx) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          for (final e in options.entries)
            ListTile(
              key: ValueKey('symbol-${e.key}'),
              selected: e.key == current,
              title: Text(e.value),
              trailing: e.key == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, e.key),
            ),
        ],
      ),
    ),
    height: math.min(580, 72 + options.length * 57.0),
    width: 425,
  );

  Future<void> _addTarget([ScriptBlock? old]) async {
    final mode = await _chooseSymbol(
      '手选范围',
      BlockCatalog.targets,
      current: old?.value,
    );
    if (mode == null || !mounted) return;
    if (old == null) {
      _insert(_end.at(0), ScriptBlock(BlockKind.target, mode));
    } else {
      _replace(old, old.copyWith(value: mode));
    }
  }

  Future<void> _settings(ScriptBlock b) async {
    if (b.kind.expression) return _editInput(b);
    switch (b.kind) {
      case BlockKind.target:
        await _addTarget(b);
      case BlockKind.function:
        await _function(b);
      case BlockKind.evaluate:
        await _changeAction(b);
      case BlockKind.event:
        final key = await _chooseSymbol('触发事件', {
          if (b.value == 'signal') 'edit-signal': '修改信号名「${b.name}」',
          for (final event in catalog.events)
            if (event == b.value ||
                !ScriptApi.queries.contains(event) ||
                !doc.declarations.any(
                  (h) => h.kind == BlockKind.event && h.value == event,
                ))
              event: catalog.eventTitle(event),
        }, current: b.value);
        if (!mounted || key == null) return;
        final name = key == 'edit-signal' || key == 'signal'
            ? await _name(b.value == 'signal' ? b : catalog.event('signal'))
            : '';
        if (!mounted || name == null) return;
        final event = key == 'edit-signal' ? 'signal' : key;
        _replace(
          b,
          b.copyWith(
            value: event,
            name: name,
            body: b.body.isEmpty ? catalog.event(event).body : b.body,
          ),
        );
      case BlockKind.assign:
        final vars = doc.scope(doc.location(b)!);
        final key = await _chooseSymbol('修改赋值', {
          for (final target in vars.writable) 'var-$target': '变量 · $target',
          for (final e in BlockCatalog.assignments.entries)
            if (e.key == '=' || vars.typeOf(b.name) == ScriptType.number)
              e.key: e.value,
        }, current: b.value);
        if (!mounted || key == null) return;
        if (key.startsWith('var-')) {
          final name = key.substring(4);
          _replace(
            b,
            b.copyWith(
              name: name,
              value: vars.typeOf(name) == ScriptType.number ? b.value : '=',
            ),
          );
        } else {
          _replace(b, b.copyWith(value: key));
        }
      case BlockKind.bind || BlockKind.each || BlockKind.comment:
        if (b.kind == BlockKind.bind) {
          final option = await _chooseSymbol('局部值「${b.name}」', {
            'name': '重命名并更新引用',
            'value': '修改初始值',
            'mode': b.value == 'var' ? '改为只读常量' : '改为可修改变量',
          });
          if (!mounted || option == null) return;
          if (option == 'mode') {
            _replace(b, b.copyWith(value: b.value == 'var' ? 'let' : 'var'));
            return;
          }
          if (option == 'value') return _editInput(b.inputs.single);
        }
        final name = await _name(b);
        if (!mounted || name == null) return;
        if (b.kind == BlockKind.comment) {
          _replace(b, b.copyWith(value: ' $name'));
        } else {
          _edit(
            () => doc.renameLocal(b, b.name, name),
            near: doc.span(b).start,
          );
        }
      case BlockKind.stop || BlockKind.next:
        final op = await _chooseSymbol('循环控制', {
          'break': '退出循环',
          'continue': '跳过本轮',
        });
        if (mounted && op != null) {
          _replace(
            b,
            ScriptBlock(op == 'break' ? BlockKind.stop : BlockKind.next),
          );
        }
      case BlockKind.result:
        final scope = doc.scope(doc.location(b)!);
        if (scope.result == ScriptType.nothing && b.inputs.isNotEmpty) {
          _replace(b, b.copyWith(inputs: []));
        } else if (b.inputs.isEmpty && scope.result != ScriptType.nothing) {
          _replace(b, b.copyWith(inputs: [catalog.defaultValue(scope.result)]));
        } else if (b.inputs.isNotEmpty) {
          await _editInput(b.inputs.single);
        } else {
          _refresh(() => _choose(b));
        }
      default:
        if (b.inputs.isNotEmpty) await _editInput(b.inputs.first);
    }
  }

  Future<void> _newFunction([BlockSlot? slot]) => _function(
    ScriptBlock(BlockKind.function, catalog.unique('新函数')),
    position: slot ?? _end,
  );

  Future<void> _function(ScriptBlock b, {BlockSlot? position}) async {
    final change = await _modal<_Signature>(
      context,
      position == null ? '编辑函数' : '定义函数',
      _FunctionForm(block: b, doc: doc),
      height: 492,
      width: 535,
    );
    if (change == null || !mounted) return;
    final (:name, :result, :parameters, :previous) = change;
    if (position != null) {
      _insert(
        position,
        b.copyWith(
          value: name,
          parameters: parameters,
          result: result,
          body: [
            if (result != ScriptType.nothing)
              ScriptBlock(BlockKind.result, '', [catalog.defaultValue(result)]),
          ],
        ),
      );
    } else {
      _edit(
        () => doc.signature(
          b,
          name: name,
          result: result,
          parameters: parameters,
          previous: previous,
          fill: catalog.defaultValue,
        ),
        near: doc.span(b).start,
      );
    }
  }

  Future<void> _editInput(ScriptBlock b) async {
    final slot = doc.location(b)!;
    if (slot.parent.kind == BlockKind.evaluate) {
      return _changeAction(slot.parent);
    }
    _refresh(() => _choose(b));
    final next = await _modal<ScriptBlock>(
      context,
      '编辑参数 · ${doc.expected(slot).caption}',
      _InputForm(
        catalog: catalog,
        slot: slot,
        clipboard: _clipboard,
        onCopy: () {
          _refresh(() => _clipboard = b);
        },
        title: _title,
      ),
    );
    if (next != null && mounted && doc.contains(b)) _replace(b, next);
  }
}

typedef _Signature = ({
  String name,
  ScriptType result,
  List<BlockParam> parameters,
  List<int?> previous,
});

class _ParameterRow {
  _ParameterRow(String name, this.type, this.previous)
    : text = TextEditingController(text: name);
  final TextEditingController text;
  final int? previous;
  ScriptType type;
}

class _FunctionForm extends StatefulWidget {
  const _FunctionForm({required this.block, required this.doc});
  final ScriptBlock block;
  final ScriptBlocks doc;
  @override
  State<_FunctionForm> createState() => _FunctionFormState();
}

class _FunctionFormState extends State<_FunctionForm> {
  late final _name = TextEditingController(text: widget.block.value);
  late ScriptType _result = widget.block.result;
  late final List<_ParameterRow> _params = [
    for (final (i, p) in widget.block.parameters.indexed)
      _ParameterRow(p.name, p.type, i),
  ];
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    for (final p in _params) {
      p.text.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final params = [
      for (final p in _params) (name: p.text.text.trim(), type: p.type),
    ];
    final functions = widget.doc.functions;
    final invalid =
        params.any(
          (p) =>
              p.name == name ||
              !BlockTypes.usableName(p.name) ||
              functions.containsKey(p.name),
        ) ||
        params.map((p) => p.name).toSet().length != params.length;
    if (!BlockTypes.usableName(name) ||
        functions.containsKey(name) && functions[name] != widget.block ||
        invalid) {
      setState(() => _error = '请检查函数和参数名，不能重复、留空或使用内置名称。');
      return;
    }
    Navigator.pop<_Signature>(context, (
      name: name,
      result: _result,
      parameters: params,
      previous: [for (final p in _params) p.previous],
    ));
  }

  Widget _type(
    String id,
    ScriptType type,
    ValueChanged<ScriptType> update, {
    bool result = false,
  }) => DropdownButton<ScriptType>(
    key: ValueKey(id),
    value: type,
    isDense: true,
    items: [
      for (final t in [if (result) ScriptType.nothing, ...BlockCatalog.types])
        DropdownMenuItem(
          value: t,
          child: Text(t.caption, style: const TextStyle(fontSize: 14)),
        ),
    ],
    onChanged: (v) {
      if (v != null) setState(() => update(v));
    },
  );

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(14),
    children: [
      TextField(
        key: const ValueKey('function-name'),
        controller: _name,
        decoration: const InputDecoration(labelText: '函数名称'),
      ),
      const SizedBox(height: 13),
      Row(
        children: [
          const Text('返回类型'),
          const SizedBox(width: 12),
          _type('function-result', _result, (v) => _result = v, result: true),
        ],
      ),
      const Divider(height: 26),
      for (final (i, p) in _params.indexed)
        Padding(
          key: ObjectKey(p),
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('param-$i'),
                  controller: p.text,
                  decoration: InputDecoration(
                    labelText: '参数 ${i + 1}',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              _type('param-type-$i', p.type, (v) => p.type = v),
              IconButton(
                tooltip: '向前移动',
                visualDensity: VisualDensity.compact,
                onPressed: i == 0
                    ? null
                    : () => setState(() {
                        _params.removeAt(i);
                        _params.insert(i - 1, p);
                      }),
                icon: const Icon(Icons.arrow_upward, size: 16),
              ),
              IconButton(
                tooltip: '删除参数',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _params.removeAt(i);
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => p.text.dispose(),
                  );
                }),
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ),
        ),
      OutlinedButton.icon(
        key: const ValueKey('param-add'),
        onPressed: _params.length >= 12
            ? null
            : () => setState(() {
                var n = _params.length + 1;
                while (_params.any((p) => p.text.text == '参数$n')) {
                  n++;
                }
                _params.add(_ParameterRow('参数$n', ScriptType.number, null));
              }),
        icon: const Icon(Icons.add, size: 17),
        label: const Text('添加参数'),
      ),
      if (_error != null)
        Text(_error!, style: const TextStyle(color: Tone.red)),
      const SizedBox(height: 10),
      FilledButton(
        key: const ValueKey('function-apply'),
        onPressed: _submit,
        child: const Text('确定'),
      ),
      const SizedBox(height: 8),
      const Text(
        '调用积木会跟随参数顺序和名称变化，删除参数会移除对应的实参。',
        style: TextStyle(fontSize: 12, color: Tone.secondary),
      ),
    ],
  );
}

class _InputForm extends StatefulWidget {
  const _InputForm({
    required this.catalog,
    required this.slot,
    required this.clipboard,
    required this.onCopy,
    required this.title,
  });
  final BlockCatalog catalog;
  final BlockSlot slot;
  final ScriptBlock? clipboard;
  final VoidCallback onCopy;
  final String Function(ScriptBlock) title;
  @override
  State<_InputForm> createState() => _InputFormState();
}

class _InputFormState extends State<_InputForm> {
  BlockSlot get slot => widget.slot;
  ScriptBlock get block => slot.siblings[slot.index];
  ScriptBlocks get doc => widget.catalog.doc;
  late final ref = doc.reference(slot);
  late final type = doc.expected(slot);
  late final _negative =
      block.kind == BlockKind.unary &&
      block.value == '-' &&
      block.inputs.single.kind == BlockKind.number;
  late bool _number =
      ref == null &&
      (block.kind == BlockKind.number ||
          _negative ||
          (type == ScriptType.number && block.kind != BlockKind.text));
  late final _text = TextEditingController(
    text: _negative
        ? '-${block.inputs.single.value}'
        : block.kind == BlockKind.text || block.kind == BlockKind.number
        ? block.value
        : '',
  );
  bool _all = false;
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _use(ScriptBlock value) => Navigator.pop(context, value);

  void _submit() {
    final text = _text.text;
    if (_number) {
      final n = int.tryParse(text, radix: 10);
      if (n == null || n.abs() > CardScript.maxInt) {
        setState(() => _error = '整数范围为 −999999 至 999999。');
        return;
      }
      final literal = ScriptBlock(BlockKind.number, n.abs().toString());
      _use(n < 0 ? ScriptBlock(BlockKind.unary, '-', [literal]) : literal);
    } else {
      if (text.length > 128 ||
          (ref == ScriptRefType.signal || ref == ScriptRefType.state) &&
              !ScriptKeyword.validName(text)) {
        setState(
          () => _error = ref != null ? '名称需要 1 至 20 个字符。' : '文字最多 128 个字符。',
        );
        return;
      }
      _use(ScriptBlock(BlockKind.text, text));
    }
  }

  Widget _entry() => Padding(
    padding: const EdgeInsets.fromLTRB(11, 9, 9, 4),
    child: Row(
      children: [
        if (type == ScriptType.any)
          TextButton(
            onPressed: () => setState(() {
              _number = !_number;
              _error = null;
              _text.clear();
            }),
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 38),
              padding: const EdgeInsets.all(5),
            ),
            child: Text(_number ? '整数' : '文字'),
          ),
        Expanded(
          child: TextField(
            key: const ValueKey('block-literal'),
            controller: _text,
            onSubmitted: (_) => _submit(),
            keyboardType: _number
                ? const TextInputType.numberWithOptions(signed: true)
                : TextInputType.text,
            inputFormatters: _number
                ? [FilteringTextInputFormatter.allow(RegExp('[0-9-]'))]
                : null,
            decoration: InputDecoration(
              labelText: switch (ref) {
                ScriptRefType.state => '计数名称',
                ScriptRefType.signal => '信号名称',
                ScriptRefType.card => '卡牌 ID',
                ScriptRefType.unit => '单位牌 ID',
                ScriptRefType.keyword => '词条 ID',
                _ => _number ? '固定数值' : '固定文字',
              },
              isDense: true,
              errorText: _error,
              errorMaxLines: 1,
            ),
          ),
        ),
        const SizedBox(width: 6),
        FilledButton(
          key: const ValueKey('block-value-apply'),
          onPressed: _submit,
          child: const Text('设为'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final accepting =
        type == ScriptType.any ||
        type == ScriptType.number ||
        type == ScriptType.text;
    final copy = widget.clipboard;
    final options = [
      if (copy != null &&
          copy.kind.expression &&
          type.accepts(doc.output(copy, doc.scope(slot))) &&
          (ref == null || copy.kind == BlockKind.text))
        BlockChoice(
          'paste',
          '粘贴 · ${widget.title(copy)}',
          BlockGroup.data,
          copy.duplicate(),
          '使用副本',
        ),
      if (ref == null)
        for (final (i, b) in block.inputs.indexed)
          if (type.accepts(doc.output(b)))
            BlockChoice(
              'unwrap-$i',
              '取出 · ${widget.title(b)}',
              BlockGroup.logic,
              b,
              '只保留这个参数',
            ),
      ...widget.catalog.values(slot, all: _all),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final compact = c.maxHeight < 320;
        final entry = accepting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 7, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '当前 · ${widget.title(block)}',
                        style: heading(14, color: Tone.gold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: '复制参数',
                      key: const ValueKey('block-copy-input'),
                      icon: const Icon(Icons.copy, size: 17),
                      onPressed: () {
                        widget.onCopy();
                        Navigator.pop(context);
                      },
                    ),
                    if (ref == null && type != ScriptType.any)
                      _Tab(
                        id: 'all-types',
                        label: _all ? '所有类型' : '匹配类型',
                        onTap: () => setState(() => _all = !_all),
                        active: !_all,
                      ),
                  ],
                ),
              ),
            if (entry)
              SizedBox(
                height: math.min(74.0, c.maxHeight),
                child: SingleChildScrollView(child: _entry()),
              ),
            if (c.maxHeight > (entry ? 120 : 36))
              Expanded(
                child: _Palette(
                  choices: options,
                  hint: ref == null ? '搜索变量、属性或运算' : '搜索名称或编号',
                  pick: (choice) => _use(choice.block),
                ),
              ),
          ],
        );
      },
    );
  }
}
