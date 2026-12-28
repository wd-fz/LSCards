part of 'keyword_manager.dart';

class _KeywordForm extends StatefulWidget {
  const _KeywordForm({
    required this.pack,
    required this.book,
    this.original,
    this.copy,
    this.draft,
    this.resistance = false,
  });
  final KPack pack;
  final RuleBook book;
  final ScriptKeyword? original, copy;
  final CardDraft? draft;
  final bool resistance;
  @override
  State<_KeywordForm> createState() => _KeywordFormState();
}

class _KeywordFormState extends State<_KeywordForm> {
  late final _seed =
      widget.original ??
      (widget.resistance
          ? ScriptKeyword.resistance
          : widget.copy?.copyWith(id: '', name: '') ??
                ScriptKeyword(id: '', name: ''));
  late ScriptKeyword _value = _seed;
  late final _affected = widget.book.affectedBy(_seed.id);
  bool _manualId = false, _confirming = false;
  bool get _locked => widget.original != null || widget.resistance;
  bool get _dirty =>
      canonicalJson(_seed.toJson()) != canonicalJson(_value.toJson());
  bool get _copy => widget.copy != null;
  String get _title => widget.original != null
      ? '编辑词条'
      : _copy
      ? '复制词条'
      : '新建词条';

  String? get _nameError {
    if (!_locked && widget.book.keywords.containsKey(_value.id)) {
      return '当前模组里已有相同的编号。';
    }
    return widget.book.checkDefinition(_value);
  }

  RuleBook _with(ScriptKeyword k) => widget.book.editing(
    library: {...widget.book.definitions, k.id: k}.values,
  );

  String? get _issue {
    final error = _nameError;
    if (error != null) return error;
    final book = _with(_value);
    final problem = book.checkScript(_value.program);
    if (problem != null) {
      final pos = problem.position(_value.source);
      return '脚本 ${pos.line}:${pos.column}  ${problem.message}';
    }
    if (!CardKind.values.any((k) => allowsKeyword(k, _value))) {
      return '没有牌型能同时响应该组事件。请拆分不同牌型的触发逻辑。';
    }
    for (final c in _affected) {
      final n = c.keywordLevels[_value.id];
      if (n == null) continue;
      final name = widget.draft?.card.id == c.id
          ? widget.draft!.title
          : widget.pack.name(c.id);
      if (n > _value.maxStacks) return '「$name」已绑定 $n 层。请先调整卡牌层数。';
      if (!allowsKeyword(c.kind, _value)) return '「$name」的牌型不能使用这个事件。';
    }
    return null;
  }

  void _identifier(String next, {String? name}) {
    final id = _value.id.isEmpty ? widget.copy?.id : _value.id;
    final source = id == null || next.isEmpty
        ? _value.source
        : _value.program.replaceKeyword(id, next);
    _value = _value.copyWith(id: next, name: name, source: source);
  }

  Future<void> _close() async {
    if (_confirming) return;
    if (_dirty) {
      _confirming = true;
      final drop = await ask(
        context,
        '放弃编辑？',
        '本次对词条的修改会丢失。',
        confirm: context.tr('source.drop'),
      );
      _confirming = false;
      if (!mounted || !drop) return;
    }
    Navigator.pop(context);
  }

  Future<void> _trial(
    BuildContext context,
    String source,
    ValueChanged<int> locate,
  ) async {
    final def = _value.copyWith(source: source);
    final book = _with(def);
    final targets = [
      for (final c in book.cards.values)
        if (c.keywordLevels.containsKey(def.id) && allowsKeyword(c.kind, def))
          c,
    ];
    var sample = widget.draft;
    if (sample == null || !allowsKeyword(sample.card.kind, def)) {
      if (targets.isNotEmpty) {
        var id = targets.first.id;
        if (targets.length > 1) {
          final selected = await showDialog<String>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('选择试算卡牌'),
              content: SizedBox(
                width: 420,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final target in targets)
                      ListTile(
                        title: Text(widget.pack.name(target.id)),
                        subtitle: Text(
                          '${target.id} · ${def.label(target.keywordLevels[def.id]!)}',
                        ),
                        onTap: () => Navigator.pop(c, target.id),
                      ),
                  ],
                ),
              ),
            ),
          );
          if (selected == null || !context.mounted) return;
          id = selected;
        }
        sample = CardDraft.load(widget.pack, id);
      } else {
        final kind = [
          CardKind.infantry,
          CardKind.order,
          CardKind.counter,
          CardKind.headquarters,
        ].where((k) => allowsKeyword(k, def)).firstOrNull;
        if (kind == null) {
          notice(context, '找不到可以使用这些事件的牌型');
          return;
        }
        sample = kind == CardKind.headquarters
            ? CardDraft.load(widget.pack, widget.book.mainFactions.first.hq)
            : CardDraft.newUnit(widget.pack, '${def.name} · 试算').kind(kind);
      }
    }
    final card = sample.card;
    final n = (card.keywordLevels[def.id] ?? 1).clamp(1, def.maxStacks);
    final trial = sample.copyWith(
      card: card
          .withKeyword(def.id, n)
          .copyWith(abilities: sample.hasStarter ? const [] : card.abilities),
      definitions: book.definitions.values,
    );
    await trialDraft(
      context,
      widget.pack,
      trial,
      locate: locate,
      keyword: def.id,
    );
  }

  Future<void> _script() async {
    final next = await editScript(
      context,
      book: _with(_value),
      pack: widget.pack,
      name: '${_value.name} · ${_value.id}',
      source: _value.source,
      trial: _trial,
    );
    if (mounted && next != null) {
      setState(() => _value = _value.copyWith(source: next));
    }
  }

  @override
  Widget build(BuildContext context) {
    final issue = _issue;
    final number = _affected.length;
    final events = _value.program.handlers
        .map((e) => e.event)
        .toSet()
        .join(' · ');
    return PopScope<ScriptKeyword>(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        scrollable: true,
        title: Text(_title, style: heading(20)),
        contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (number > 0) ...[
                Text(
                  '修改会同时影响 $number 张牌。',
                  style: heading(14, color: Tone.gold),
                ),
                const SizedBox(height: 14),
              ],
              BoundText(
                id: 'keyword-name',
                label: '显示名称',
                maxLength: 20,
                value: _value.name,
                onChanged: (s) => setState(() {
                  if (!_locked && !_manualId) {
                    _identifier(
                      s.replaceAll(RegExp(r'[^a-zA-Z0-9_\u3400-\u9fff]'), ''),
                      name: s,
                    );
                  } else {
                    _value = _value.copyWith(name: s);
                  }
                }),
              ),
              gutter,
              if (_locked)
                SelectableText(
                  '固定编号  ${_value.id}',
                  style: const TextStyle(color: Tone.cyan, fontSize: 14),
                )
              else
                BoundText(
                  id: 'keyword-id',
                  label: '引用编号',
                  maxLength: 32,
                  value: _value.id,
                  onChanged: (v) => setState(() {
                    _manualId = true;
                    _identifier(v);
                  }),
                ),
              const SizedBox(height: 5),
              const Text(
                '脚本通过编号引用词条。创建后可以改名，编号保持不变。',
                style: TextStyle(fontSize: 12, color: Tone.dim, height: 1.5),
              ),
              const SizedBox(height: 10),
              StatField(
                id: 'keyword-level',
                label: '层数上限',
                value: _value.maxStacks,
                onChanged: (n) =>
                    setState(() => _value = _value.copyWith(maxStacks: n)),
              ),
              gutter,
              BoundText(
                id: 'keyword-description',
                label: '详情说明',
                hint: '用 {n} 代入实际层数',
                value: _value.description,
                lines: 4,
                maxLength: 512,
                onChanged: (v) =>
                    setState(() => _value = _value.copyWith(description: v)),
              ),
              const SizedBox(height: 6),
              const Text(
                '详情用 {n} 显示实际层数。卡面只显示词条名和层数。',
                style: TextStyle(color: Tone.secondary, fontSize: 12),
              ),
              gutter,
              OutlinedButton.icon(
                key: const ValueKey('keyword-script'),
                onPressed: _nameError == null ? _script : null,
                icon: const Icon(Icons.code_rounded),
                label: Text(_value.source.isEmpty ? '编写脚本' : '编辑脚本'),
              ),
              const SizedBox(height: 6),
              Text(
                events.isEmpty ? '空脚本可以用作标记，供其他卡牌查询。' : events,
                style: TextStyle(
                  color: events.isEmpty ? Tone.dim : Tone.mint,
                  fontSize: 13,
                ),
              ),
              if (issue != null &&
                  (_value.name.isNotEmpty || _value.id.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    issue,
                    key: const ValueKey('keyword-error'),
                    style: const TextStyle(color: Tone.red, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _close, child: Text(context.tr('cancel'))),
          FilledButton(
            key: const ValueKey('keyword-confirm'),
            onPressed: issue != null
                ? null
                : () => Navigator.pop(context, _value),
            child: Text(_locked && !widget.resistance ? '更新定义' : '创建词条'),
          ),
        ],
      ),
    );
  }
}
