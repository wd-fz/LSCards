import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/card_draft.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';
import 'script_editor.dart';

part 'keyword_form.dart';
part 'keyword_bindings.dart';

typedef _Edits = ({
  List<ScriptKeyword>? definitions,
  CardDef? card,
  Map<String, CardDef> bindings,
});

Future<_Edits?> _openLibrary(
  BuildContext context,
  KPack pack, {
  CardDraft? draft,
}) => showDialog<_Edits>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Library(pack, draft),
);

Future<KPack?> manageKeywords(BuildContext context, KPack pack) async {
  final edits = await _openLibrary(context, pack);
  return edits?.definitions == null
      ? null
      : pack.withKeywords(edits!.definitions!, bindings: edits.bindings);
}

Future<void> assignKeywords(
  BuildContext context,
  KPack pack,
  CardDraft draft,
  ValueChanged<CardDraft> change,
) async {
  final edits = await _openLibrary(context, pack, draft: draft);
  if (edits == null || !context.mounted) return;
  var result = draft.copyWith(
    card: edits.card,
    definitions: edits.definitions,
    text: KeywordLibrary.rebindText(
      draft.card,
      edits.card ?? draft.card,
      draft.text,
    ),
  );
  if (draft.hasStarter &&
      result
          .book(pack)
          .programs(result.card)
          .any(
            (b) => b.code.handlers.any(
              (h) => !ScriptApi.queries.contains(h.event),
            ),
          )) {
    result = result.copyWith(card: result.card.copyWith(abilities: const []));
  }
  change(result);
}

/// The library can be opened from the mod overview or from a working card.
/// Changes stay in this transaction until Apply, including cross-card edits.
class _Library extends StatefulWidget {
  const _Library(this.pack, this.draft);
  final KPack pack;
  final CardDraft? draft;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  late CardDef? _card = widget.draft?.card;
  late final Map<String, ScriptKeyword> _definitions = {
    for (final k
        in widget.draft?.definitions ?? widget.pack.rules.definitions.values)
      k.id: k,
  };
  late RuleBook _book;
  final _changes = <String, CardDef>{};
  late Map<String, Set<String>> _used;
  final _search = TextEditingController();
  bool _changed = false, _confirming = false;
  bool get _dirty => _changed || _card != widget.draft?.card;
  String name(CardDef card) =>
      card.id == _card?.id ? widget.draft!.title : widget.pack.name(card.id);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _refresh() {
    _book = widget.pack.rules.editing(
      card: _card,
      library: _definitions.values,
      changes: _changes,
    );
    _used = {for (final d in _book.keywords.values) d.id: <String>{}};
    for (final c in _book.cards.values) {
      for (final k in _book.closure(c)) {
        _used[k]?.add(c.id);
      }
    }
  }

  Future<void> _close() async {
    if (_confirming) return;
    if (_dirty) {
      _confirming = true;
      final ok = await ask(
        context,
        '放弃词条库修改？',
        '本次未应用的定义和卡牌层数都会丢失。',
        confirm: context.tr('source.drop'),
      );
      _confirming = false;
      if (!ok || !mounted) return;
    }
    Navigator.pop(context);
  }

  void _bind(ScriptKeyword k, int level) {
    final current = _card!;
    if (level > 0 &&
        !current.keywordLevels.containsKey(k.id) &&
        current.keywordLevels.length >= KeywordLibrary.maxBindings) {
      notice(context, context.tr('lint.keyword.binding'));
      return;
    }
    setState(() {
      _card = current.withKeyword(k.id, level.clamp(0, k.maxStacks));
      _refresh();
    });
  }

  Future<void> _edit({
    ScriptKeyword? original,
    ScriptKeyword? copy,
    bool resistance = false,
  }) async {
    if (original == null &&
        _definitions.length >= KeywordLibrary.maxDefinitions) {
      notice(context, context.tr('lint.keyword.limit'));
      return;
    }
    final source = _changes.isEmpty
        ? widget.pack
        : widget.pack.withKeywords(_definitions.values, bindings: _changes);
    final next = await showDialog<ScriptKeyword>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _KeywordForm(
        pack: source,
        book: _book,
        original: original,
        copy: copy,
        resistance: resistance,
        draft: widget.draft?.copyWith(
          card: _card,
          definitions: _definitions.values,
        ),
      ),
    );
    if (next == null || !mounted) return;
    setState(() {
      _definitions[next.id] = next;
      _changed = true;
      _search.clear();
      _refresh();
    });
  }

  Future<void> _references(ScriptKeyword k, {bool blocked = false}) async {
    final refs = _book.usesOf(k.id);
    final direct = {for (final c in refs.cards) c.id};
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(blocked ? '仍在使用，无法删除' : '引用「${k.name}」'),
        content: SizedBox(
          width: 410,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (blocked)
                const Text(
                  '先解除卡牌绑定并移除脚本中的引用，再删除词条。',
                  style: TextStyle(color: Tone.gold),
                ),
              if (_used[k.id]!.isEmpty && refs.keywords.isEmpty)
                const Text('暂时没有卡牌或其他词条引用它。'),
              for (final d in refs.keywords)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.label_outline),
                  title: Text(d.name),
                  subtitle: Text('词条脚本 · ${d.id}'),
                ),
              for (final id in _used[k.id]!)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.style_outlined),
                  title: Text(name(_book[id])),
                  subtitle: Text(
                    '$id · ${_book[id].keywordLevels.containsKey(k.id)
                        ? '已绑定 ${_book[id].keywordLevels[k.id]} 层'
                        : direct.contains(id)
                        ? '规则引用'
                        : '通过其他词条引用'}',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(ScriptKeyword k) async {
    final deps = _book.usesOf(k.id);
    if (deps.cards.isNotEmpty || deps.keywords.isNotEmpty) {
      await _references(k, blocked: true);
      return;
    }
    if (!await ask(
          context,
          '删除「${k.name}」？',
          '定义和脚本将从当前模组移除。',
          confirm: '删除',
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      _definitions.remove(k.id);
      _changed = true;
      _refresh();
    });
  }

  Future<void> _assign(ScriptKeyword k) async {
    final result = await showDialog<Map<String, CardDef>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Bindings(pack: widget.pack, book: _book, keyword: k),
    );
    if (!mounted || result == null || result.isEmpty) return;
    setState(() {
      _changes.addAll(result);
      _changed = true;
      _refresh();
    });
  }

  void _save() {
    Navigator.pop<_Edits>(context, (
      definitions: _changed
          ? List<ScriptKeyword>.unmodifiable(_definitions.values)
          : null,
      card: _card,
      bindings: Map<String, CardDef>.unmodifiable(_changes),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final results = _book.keywords.values
        .where(
          (k) =>
              q.isEmpty ||
              '${k.id} ${k.name} ${k.description} ${k.source}'
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
    final standalone = widget.draft == null;
    return PopScope<_Edits>(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 475;
              final tiny = box.maxHeight < 235;
              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: box.maxWidth < 415 ? 12 : 20,
                  vertical: compact ? 5 : 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!tiny)
                      Row(
                        children: [
                          Expanded(child: Text('词条库', style: heading(21))),
                          TextButton.icon(
                            key: const ValueKey('keyword-new'),
                            onPressed: () => _edit(),
                            icon: const Icon(Icons.add, size: 20),
                            label: const Text('新建词条'),
                          ),
                        ],
                      ),
                    if (!compact) ...[
                      Text(
                        standalone
                            ? '在本模组中统一定义名称、层数和程序。修改后，所有引用它的卡牌一起更新。'
                            : '给「${widget.draft!.title}」绑定词条。编辑定义会同时影响本模组内的其他引用。',
                        style: const TextStyle(
                          color: Tone.secondary,
                          height: 1.45,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!tiny || box.maxHeight > 144)
                      TextField(
                        key: const ValueKey('keyword-search'),
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.search),
                          hintText: '查找名称、编号或代码',
                          suffixIcon: q.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () => setState(_search.clear),
                                ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: ListView(
                        key: const ValueKey('keyword-list'),
                        children: [
                          if (results.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 24,
                                horizontal: 8,
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    q.isEmpty
                                        ? Icons.label_outline
                                        : Icons.search_off,
                                    size: 32,
                                    color: Tone.mint,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    q.isEmpty ? '还没有自创词条' : '没有匹配的词条',
                                    style: heading(16),
                                  ),
                                  if (q.isEmpty) ...[
                                    const SizedBox(height: 8),
                                    const Text(
                                      '创建一个可以复用的标记，或编写它在对局中的行为。',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Tone.secondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          for (final k in results) _item(k),
                          if (q.isEmpty &&
                              !_book.keywords.containsKey(
                                ScriptKeyword.resistanceId,
                              ))
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                key: const ValueKey('keyword-resistance'),
                                onPressed: () => _edit(resistance: true),
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  size: 17,
                                ),
                                label: const Text('添加可编辑的「抵抗」'),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!tiny) ...[
                      const Divider(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_book.keywords.length} 个词条',
                              style: const TextStyle(
                                color: Tone.dim,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          TextButton(
                            key: const ValueKey('keyword-back'),
                            onPressed: _close,
                            child: Text(context.tr('cancel')),
                          ),
                          const SizedBox(width: 5),
                          FilledButton(
                            key: const ValueKey('keyword-apply'),
                            onPressed: _dirty ? _save : null,
                            child: Text(standalone ? '保存词条库' : '应用到草稿'),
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
      ),
    );
  }

  Widget _item(ScriptKeyword k) {
    final n = _card?.keywordLevels[k.id] ?? 0;
    final count = _used[k.id]!.length;
    final compatible = _card == null || allowsKeyword(_card!.kind, k);
    final events = k.program.handlers.map((h) => h.event).toSet();
    return Container(
      key: ValueKey('keyword-row-${k.id}'),
      padding: const EdgeInsets.only(left: 12, top: 5, right: 5, bottom: 6),
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: n > 0 ? const Color(0xff203d38) : Tone.deep,
        borderRadius: corners,
        border: Border.all(color: n > 0 ? Tone.mint : Tone.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _edit(original: k),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k.name, style: heading(16, color: Tone.paper)),
                      Text(
                        '${k.id}  ·  ${k.numbered ? '最多 ${k.maxStacks} 层' : '标记'}',
                        style: const TextStyle(color: Tone.dim, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('keyword-edit-${k.id}'),
                tooltip: '编辑定义',
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () => _edit(original: k),
              ),
              PopupMenuButton<String>(
                key: ValueKey('keyword-menu-${k.id}'),
                onSelected: (value) {
                  switch (value) {
                    case 'duplicate':
                      _edit(copy: k);
                    case 'remove':
                      _delete(k);
                  }
                },
                itemBuilder: (c) => const [
                  PopupMenuItem(value: 'duplicate', child: Text('复制为新词条')),
                  PopupMenuItem(value: 'remove', child: Text('删除词条')),
                ],
              ),
            ],
          ),
          if (k.description.isNotEmpty)
            Text(
              k.explain(n > 0 ? n : 1),
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Tone.secondary,
              ),
            ),
          if (events.isNotEmpty)
            Text(
              events.map((e) => 'on $e').join('   '),
              style: const TextStyle(
                fontFamily: 'NotoMono',
                fontSize: 12,
                height: 1.65,
                color: Tone.cyan,
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                key: ValueKey('keyword-refs-${k.id}'),
                onPressed: () => _references(k),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: Text('$count 张牌引用'),
              ),
              if (_card == null)
                OutlinedButton.icon(
                  key: ValueKey('keyword-batch-${k.id}'),
                  onPressed: () => _assign(k),
                  icon: const Icon(Icons.style_outlined, size: 17),
                  label: const Text('分配卡牌'),
                )
              else if (n == 0)
                OutlinedButton(
                  key: ValueKey('keyword-bind-${k.id}'),
                  onPressed: compatible ? () => _bind(k, 1) : null,
                  child: Text(compatible ? '绑定' : '不适用'),
                )
              else if (!k.numbered)
                TextButton.icon(
                  key: ValueKey('keyword-unbind-${k.id}'),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('已绑定 · 移除'),
                  onPressed: () => _bind(k, 0),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: ValueKey('keyword-minus-${k.id}'),
                      tooltip: n == 1 ? '移除' : '减少一层',
                      onPressed: () => _bind(k, n - 1),
                      icon: Icon(
                        n == 1 ? Icons.remove_circle_outline : Icons.remove,
                      ),
                    ),
                    Text('$n 层', style: heading(14, color: Tone.mint)),
                    IconButton(
                      key: ValueKey('keyword-plus-${k.id}'),
                      tooltip: '增加一层',
                      onPressed: n < k.maxStacks ? () => _bind(k, n + 1) : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
