part of 'keyword_manager.dart';

/// Stage one keyword across any number of cards. The parent keeps changes to
/// other keywords. Reverting a row leaves its original object untouched.
class _Bindings extends StatefulWidget {
  const _Bindings({
    required this.pack,
    required this.book,
    required this.keyword,
  });
  final KPack pack;
  final RuleBook book;
  final ScriptKeyword keyword;
  @override
  State<_Bindings> createState() => _BindingsState();
}

class _BindingsState extends State<_Bindings> {
  final _changed = <String, CardDef>{};
  final _query = TextEditingController();
  bool _boundOnly = false;
  String? _error;
  ScriptKeyword get k => widget.keyword;
  late final _pool = [
    for (final c in widget.book.cards.values)
      if (allowsKeyword(c.kind, k)) c,
  ];
  int _level(CardDef c) => (_changed[c.id] ?? c).keywordLevels[k.id] ?? 0;
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _write(CardDef c, int n) {
    final level = n.clamp(0, k.maxStacks);
    _error = null;
    if (level == (c.keywordLevels[k.id] ?? 0)) {
      _changed.remove(c.id);
    } else {
      _changed[c.id] = c.withKeyword(k.id, level);
    }
  }

  void _save() {
    final book = widget.book.editing(changes: _changed);
    for (final c in _changed.values) {
      final issue = const CardLinter()
          .inspect(c, book)
          .where((d) => d.isError)
          .firstOrNull;
      if (issue != null) {
        setState(
          () => _error =
              '${widget.pack.name(c.id)}  ${context.tr('lint.${issue.code}')}',
        );
        return;
      }
    }
    Navigator.pop(context, _changed);
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final rows = _pool
        .where(
          (c) =>
              (!_boundOnly || _level(c) > 0) &&
              (q.isEmpty ||
                  [
                    c.id,
                    widget.pack.name(c.id),
                    widget.pack.name(c.faction),
                    context.tr('kind.${c.kind.name}'),
                  ].join(' ').toLowerCase().contains(q)),
        )
        .toList();
    final selected = rows.where((c) => _level(c) > 0).length;
    final all = selected == rows.length;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 730),
        child: LayoutBuilder(
          builder: (context, box) {
            final head = box.maxHeight > 300, foot = box.maxHeight > 172;
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (head) ...[
                    Text(
                      '分配「${k.name}」',
                      style: heading(18),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (box.maxHeight > 100)
                    TextField(
                      controller: _query,
                      key: const ValueKey('binding-query'),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: '搜索卡名、编号、阵营或类型',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: q.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清空搜索',
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(_query.clear),
                              ),
                      ),
                    ),
                  if (box.maxHeight > 234)
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            key: const ValueKey('binding-all'),
                            onPressed: rows.isEmpty
                                ? null
                                : () => setState(() {
                                    for (final c in rows) {
                                      _write(
                                        c,
                                        all
                                            ? 0
                                            : _level(c).clamp(1, k.maxStacks),
                                      );
                                    }
                                  }),
                            child: FittedBox(
                              child: Text(
                                all
                                    ? '移除筛选结果（$selected）'
                                    : '全选筛选结果（${rows.length}）',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          key: const ValueKey('binding-only'),
                          label: const Text('已绑定'),
                          selected: _boundOnly,
                          onSelected: (v) => setState(() => _boundOnly = v),
                        ),
                      ],
                    ),
                  Expanded(
                    child: rows.isEmpty
                        ? const Center(child: Text('没有符合条件的卡牌'))
                        : ListView.separated(
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (c, i) {
                              final card = rows[i], n = _level(card);
                              final enabled = n > 0;
                              void toggle() =>
                                  setState(() => _write(card, enabled ? 0 : 1));
                              return Row(
                                key: ValueKey('binding-row-${card.id}'),
                                children: [
                                  Checkbox(
                                    key: ValueKey('bind-${card.id}'),
                                    value: enabled,
                                    onChanged: (_) => toggle(),
                                  ),
                                  Expanded(
                                    child: InkWell(
                                      onTap: toggle,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 9,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              widget.pack.name(card.id),
                                              style: heading(
                                                14,
                                                spacing: 0,
                                                color: enabled
                                                    ? Tone.mint
                                                    : Tone.paper,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              '${c.tr('kind.${card.kind.name}')} · ${card.id}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Tone.dim,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (enabled && k.numbered) ...[
                                    IconButton(
                                      key: ValueKey('bind-minus-${card.id}'),
                                      tooltip: '减少一层',
                                      icon: const Icon(Icons.remove, size: 18),
                                      onPressed: n <= 1
                                          ? null
                                          : () => setState(
                                              () => _write(card, n - 1),
                                            ),
                                    ),
                                    Text(
                                      '$n',
                                      style: figures(20, color: Tone.gold),
                                    ),
                                    IconButton(
                                      key: ValueKey('bind-plus-${card.id}'),
                                      tooltip: '增加一层',
                                      icon: const Icon(Icons.add, size: 18),
                                      onPressed: n >= k.maxStacks
                                          ? null
                                          : () => setState(
                                              () => _write(card, n + 1),
                                            ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                  ),
                  if (foot) ...[
                    if (_error != null)
                      Text(
                        _error!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Tone.red),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '已改 ${_changed.length} 张',
                            style: const TextStyle(
                              color: Tone.dim,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(context.tr('cancel')),
                        ),
                        const SizedBox(width: 4),
                        FilledButton(
                          key: const ValueKey('binding-apply'),
                          onPressed: _changed.isEmpty ? null : _save,
                          child: const Text('应用分配'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
