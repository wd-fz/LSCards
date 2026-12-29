part of 'block_studio.dart';

extension _GroupStyle on BlockGroup {
  Color get color => switch (this) {
    BlockGroup.event => const Color(0xffad5919),
    BlockGroup.flow => const Color(0xff6951a1),
    BlockGroup.combat => const Color(0xffad4035),
    BlockGroup.supply => const Color(0xff226599),
    BlockGroup.keyword => const Color(0xff16745c),
    BlockGroup.data => const Color(0xff256c78),
    BlockGroup.logic => const Color(0xff516b2a),
    BlockGroup.function => const Color(0xff8f437b),
    BlockGroup.note => const Color(0xff4a555a),
  };
  Color get accent => Color.lerp(color, Colors.white, .47)!;
  IconData get icon => switch (this) {
    BlockGroup.event => Icons.bolt_rounded,
    BlockGroup.flow => Icons.account_tree_outlined,
    BlockGroup.combat => Icons.gps_fixed,
    BlockGroup.supply => Icons.layers_outlined,
    BlockGroup.keyword => Icons.local_offer_outlined,
    BlockGroup.data => Icons.data_object_rounded,
    BlockGroup.logic => Icons.calculate_outlined,
    BlockGroup.function => Icons.functions,
    BlockGroup.note => Icons.notes_rounded,
  };
}

Widget _ghost(String label, BlockGroup group) => Material(
  type: MaterialType.transparency,
  child: FractionalTranslation(
    translation: const Offset(.03, -.65),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: group.color,
        borderRadius: corners,
        border: Border.all(color: group.accent),
        boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black45)],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 210),
          child: Text(
            label,
            style: heading(14, color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    ),
  ),
);

Future<T?> _modal<T>(
  BuildContext context,
  String title,
  Widget child, {
  double width = 520,
  double height = 630,
}) => showDialog<T>(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: Tone.panel,
    insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: thin,
    ),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: width,
      height: height,
      child: LayoutBuilder(
        builder: (context, c) => Column(
          children: [
            if (c.maxHeight >= 132)
              Container(
                height: 46,
                padding: const EdgeInsets.only(left: 16),
                color: Tone.high,
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        container: true,
                        header: true,
                        child: Text(
                          title,
                          style: heading(16),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      key: const ValueKey('block-dismiss'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  ),
);

class _Palette extends StatefulWidget {
  const _Palette({
    super.key,
    required this.choices,
    required this.pick,
    this.drag,
    this.hint = '搜索名称或作用',
  });
  final List<BlockChoice> choices;
  final ValueChanged<BlockChoice> pick;
  final ValueChanged<bool>? drag;
  final String hint;
  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  BlockGroup? _group;

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _filter(BlockGroup? group, {bool clear = false}) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      if (clear) _search.clear();
      _group = group;
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.choices;
    final available = {for (final c in list) c.group};
    final groups = BlockGroup.values.where(available.contains).toList();
    final filtered = list
        .where(
          (c) =>
              (_group == null ||
                  _group == c.group ||
                  !available.contains(_group)) &&
              c.matches(_search.text),
        )
        .toList();
    return LayoutBuilder(
      builder: (context, c) {
        final short = c.maxHeight < 250;
        final drag = widget.drag;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c.maxHeight > 97)
              Padding(
                padding: EdgeInsets.fromLTRB(10, short ? 4 : 10, 10, 6),
                child: _SearchField(
                  controller: _search,
                  hint: widget.hint,
                  onChanged: () => _filter(null),
                ),
              ),
            if (!short && groups.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 5,
                  children: [
                    for (final g in [null, ...groups])
                      _Tab(
                        label: g?.title ?? '全部',
                        id: 'group-${g?.name ?? "all"}',
                        onTap: () => _filter(g, clear: true),
                        active: _group == g,
                        color: g?.accent ?? Tone.mint,
                      ),
                  ],
                ),
              ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        '找不到匹配的积木',
                        style: TextStyle(color: Tone.secondary),
                      ),
                    )
                  : Scrollbar(
                      controller: _scroll,
                      thumbVisibility: drag != null,
                      child: ListView.builder(
                        controller: _scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(10, 4, 11, 10),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final group = item.group;
                          final tile = Material(
                            color: group.color,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                              side: BorderSide(
                                color: group.accent.withValues(alpha: .55),
                              ),
                            ),
                            child: InkWell(
                              key: ValueKey('choice-${item.id}'),
                              borderRadius: corners,
                              onTap: () => widget.pick(item),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: short ? 8 : 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      drag == null
                                          ? group.icon
                                          : Icons.drag_indicator,
                                      size: 17,
                                      color: Colors.white70,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.add_rounded,
                                      size: 18,
                                      color: Colors.white70,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Tooltip(
                              message: item.help,
                              excludeFromSemantics: item.title == item.help,
                              waitDuration: const Duration(milliseconds: 380),
                              child: drag == null
                                  ? tile
                                  : Draggable<_Cargo>(
                                      affinity: Axis.horizontal,
                                      data: (
                                        block: item.block,
                                        choice: item.id,
                                      ),
                                      onDragStarted: () => drag(true),
                                      onDragEnd: (_) => drag(false),
                                      feedback: _ghost(item.title, group),
                                      child: tile,
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.id,
    required this.label,
    required this.onTap,
    required this.active,
    this.color = Tone.mint,
  });
  final String id, label;
  final VoidCallback onTap;
  final bool active;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
    color: active ? color : Tone.ground,
    borderRadius: corners,
    child: InkWell(
      key: ValueKey('block-$id'),
      onTap: onTap,
      borderRadius: corners,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Tone.deep : color,
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });
  final TextEditingController controller;
  final String hint;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: TextField(
      key: const ValueKey('block-search'),
      controller: controller,
      onChanged: (_) => onChanged(),
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空',
                icon: const Icon(Icons.close, size: 17),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              ),
        hintText: hint,
        prefixIcon: const Icon(Icons.search, size: 18),
        prefixIconConstraints: const BoxConstraints(minWidth: 35),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      ),
    ),
  );
}

class _Locator extends StatefulWidget {
  const _Locator({
    required this.doc,
    required this.blocks,
    required this.label,
  });
  final ScriptBlocks doc;
  final List<ScriptBlock> blocks;
  final String Function(ScriptBlock) label;
  @override
  State<_Locator> createState() => _LocatorState();
}

class _LocatorState extends State<_Locator> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.toLowerCase();
    final matches = widget.blocks
        .where(
          (b) => '${widget.label(b)} ${b.value} ${b.name}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          _SearchField(
            controller: _search,
            hint: '查找事件、动作或数值',
            onChanged: () => setState(() {}),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: matches.length,
              itemBuilder: (context, i) {
                final b = matches[i];
                return ListTile(
                  title: Text(
                    widget.label(b),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Text(
                    '第 ${scriptPosition(widget.doc.source, widget.doc.span(b).start).line} 行',
                  ),
                  onTap: () => Navigator.pop(context, b),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
