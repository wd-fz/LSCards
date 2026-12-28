part of 'script_editor.dart';

class _ScriptReference extends StatelessWidget {
  const _ScriptReference({
    required this.section,
    required this.index,
    required this.search,
    required this.change,
    required this.insert,
    required this.close,
  });
  final ScriptSection section;
  final List<ScriptHint> index;
  final TextEditingController search;
  final ValueChanged<ScriptSection> change;
  final ValueChanged<ScriptHint> insert;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) => Material(
    color: Tone.panel,
    child: LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 340;
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: search,
          builder: (context, value, _) {
            final q = value.text.trim().toLowerCase();
            final items = index
                .where((s) => q.isEmpty ? s.section == section : s.matches(q))
                .toList();
            final chips = [
              for (final category in ScriptSection.values)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TextButton(
                    key: ValueKey('guide-${category.name}'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(40, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: q.isEmpty && section == category
                          ? Tone.high
                          : null,
                      foregroundColor: q.isEmpty && section == category
                          ? Tone.mint
                          : Tone.secondary,
                    ),
                    onPressed: () {
                      search.clear();
                      change(category);
                    },
                    child: Text(
                      category.nameZh,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 5, 0),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.menu_book_outlined,
                          color: Tone.mint,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text('编程参考', style: heading(16))),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: close,
                          tooltip: '收起参考',
                        ),
                      ],
                    ),
                  ),
                if (box.maxHeight > 102)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      10,
                      compact ? 4 : 2,
                      compact ? 0 : 10,
                      2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('guide-search'),
                            controller: search,
                            style: const TextStyle(fontSize: 14),
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: '搜索名称、编号或功能',
                              isDense: true,
                              filled: true,
                              fillColor: Tone.deep,
                              prefixIcon: const Icon(Icons.search, size: 18),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 38,
                              ),
                              suffixIconConstraints: const BoxConstraints(
                                maxHeight: 38,
                                maxWidth: 40,
                              ),
                              suffixIcon: q.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      tooltip: '清空搜索',
                                      onPressed: search.clear,
                                    ),
                            ),
                          ),
                        ),
                        if (compact)
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: close,
                            tooltip: '收起参考',
                          ),
                      ],
                    ),
                  ),
                if (box.maxHeight > 160)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: chips),
                    ),
                  ),
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 3, 12, 10),
                    child: Text(
                      q.isEmpty ? '点一项插入到光标处' : '${items.length} 项匹配 · 轻点插入',
                      style: const TextStyle(fontSize: 12, color: Tone.dim),
                    ),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: items.isEmpty
                      ? const Center(child: Text('没有符合条件的条目'))
                      : ListView.separated(
                          key: ValueKey('guide-${section.name}-$q'),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final h = items[i];
                            return InkWell(
                              key: ValueKey(
                                'insert-${h.section.name}-${h.symbol}-$i',
                              ),
                              onTap: () => insert(h),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            h.label,
                                            style: _mono.copyWith(
                                              fontSize: 13.5,
                                              color: Tone.cyan,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.add_circle_outline,
                                          size: 17,
                                          color: Tone.dim,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      h.detail,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.42,
                                        color: Tone.secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
