part of 'abilities.dart';

class _PatternLibrary extends StatefulWidget {
  const _PatternLibrary(this.pack, this.card);
  final KPack pack;
  final CardDef card;
  @override
  State<_PatternLibrary> createState() => _PatternState();
}

class _PatternState extends State<_PatternLibrary> {
  var query = '', section = 'all';
  var reuseCount = 32;
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    final card = widget.card;
    final items = recipes(pack, card, context.tr).toList();
    final words = RuleText(context.tr, pack.name);
    final sections = {'all', for (final item in items) item.category, 'reuse'};
    final visible = items.where((item) {
      if (section != 'all' && section != item.category) return false;
      if (query.isEmpty) return true;
      return [
        context.tr('advanced.${item.id}'),
        context.tr('advanced.${item.id}Hint'),
        ...item.rules.map(words.ability),
      ].join(' ').toLowerCase().contains(query);
    }).toList();
    final labels = card.abilities.length;
    final reuse = section == 'reuse';
    final short = MediaQuery.sizeOf(context).height < 470;

    Widget sectionButton(String id) {
      final picked = section == id;
      return Padding(
        padding: const EdgeInsets.only(right: 7),
        child: ChoiceChip(
          key: ValueKey('patterns-$id'),
          label: Text(context.tr('advanced.group.$id')),
          selected: picked,
          selectedColor: Tone.mint,
          labelStyle: TextStyle(color: picked ? Tone.deep : Tone.paper),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          showCheckmark: false,
          onSelected: (_) => setState(() {
            section = picked ? 'all' : id;
            reuseCount = 32;
          }),
        ),
      );
    }

    Widget tile(Recipe item) {
      final key = item.id;
      final enabled = labels + item.rules.length <= 16;
      final color = switch (item.category) {
        'event' => Tone.cyan,
        'combat' => Tone.orange,
        'pile' => Tone.gold,
        'passive' => Tone.paper,
        _ => Tone.mint,
      };
      final icon = switch (key) {
        'choice' => Icons.alt_route,
        'generate' => Icons.style_outlined,
        'random' => Icons.shuffle,
        'formation' => Icons.group_outlined,
        'accumulate' => Icons.add_chart,
        'new' => Icons.edit_outlined,
        'front' => Icons.trending_up,
        'seek' => Icons.search,
        'watch' => Icons.visibility_outlined,
        'react' || 'pursuit' => Icons.bolt,
        'long' => Icons.all_inclusive,
        'ward' || 'intercept' => Icons.shield_outlined,
        'develop' => Icons.lightbulb_outline,
        'refit' => Icons.tune,
        'reserve' => Icons.replay,
        'support' => Icons.sell_outlined,
        'trophy' => Icons.star_outline,
        'supply' => Icons.trending_up,
        'inherit' => Icons.account_tree_outlined,
        'balance' => Icons.compare_arrows,
        _ => Icons.gps_fixed,
      };
      return Material(
        color: Tone.ground,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: BorderSide(color: enabled ? Tone.stroke : Tone.high),
        ),
        child: InkWell(
          key: ValueKey('pattern-$key'),
          borderRadius: corners,
          onTap: enabled ? () => Navigator.pop(context, item.rules) : null,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: enabled ? color : Tone.dim, size: 19),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        context.tr('advanced.$key'),
                        style: heading(
                          15,
                          color: enabled ? Tone.paper : Tone.dim,
                          spacing: .2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Icon(
                      enabled ? Icons.add : Icons.lock_outline,
                      color: Tone.secondary,
                      size: 17,
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Note(
                  enabled
                      ? context.tr('advanced.${key}Hint')
                      : context.tr('lint.tree.large'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: 780,
        height: 650,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, short ? 4 : 12, 6, 4),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_tree_outlined,
                    color: Tone.gold,
                    size: 21,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.tr('editor.patterns'),
                      style: heading(18),
                    ),
                  ),
                  Text(
                    '$labels / 16',
                    style: figures(15, color: Tone.secondary),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    tooltip: context.tr('cancel'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                key: const ValueKey('recipe-query'),
                controller: search,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            search.clear();
                            query = '';
                          }),
                        ),
                  hintText: context.tr(
                    reuse ? 'advanced.reuseSearch' : 'advanced.search',
                  ),
                ),
                onChanged: (s) => setState(() {
                  query = s.trim().toLowerCase();
                  reuseCount = 32;
                }),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(
                16,
                short ? 4 : 10,
                10,
                short ? 5 : 11,
              ),
              child: Row(
                children: [for (final id in sections) sectionButton(id)],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey('recipe-list-$section-$query'),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                child: reuse
                    ? _reuse(words)
                    : LayoutBuilder(
                        builder: (c, bounds) {
                          final wide = bounds.maxWidth >= 572;
                          final width = wide
                              ? (bounds.maxWidth - 12) / 2
                              : bounds.maxWidth;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (visible.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 20,
                                  ),
                                  child: Note(c.tr('program.noResults')),
                                ),
                              Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                children: [
                                  for (final item in visible)
                                    SizedBox(width: width, child: tile(item)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextButton.icon(
                                key: const ValueKey('pattern-reuse'),
                                icon: const Icon(Icons.copy, size: 18),
                                label: Text(c.tr('advanced.reuse')),
                                onPressed: () => setState(() {
                                  section = 'reuse';
                                  search.clear();
                                  query = '';
                                }),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reuse(RuleText words) {
    final pack = widget.pack;
    final card = widget.card;
    final candidates = pack.rules.cards.values
        .where(
          (c) =>
              c.id != card.id &&
              (c.kind == card.kind || c.kind.isUnit && card.kind.isUnit) &&
              (c.abilities.isNotEmpty || c.maneuver != null) &&
              '${pack.name(c.id)} ${c.id} ${pack.description(c.id)}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Note(context.tr('advanced.reuseHint')),
        if (candidates.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Note(context.tr('program.noResults')),
          ),
        for (final c in candidates.take(reuseCount))
          ListTile(
            key: ValueKey('reuse-${c.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(pack.name(c.id)),
            subtitle: Text(
              pack.description(c.id),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Tone.secondary, fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final list = [
                ...?AdvancedRules.expand(c.maneuver),
                ...c.abilities,
              ];
              final result = await showDialog<List<Ability>>(
                context: context,
                builder: (cxt) {
                  final groups = <List<Ability>>[];
                  for (final a in list) {
                    if (a.branch == Branch.fallback && groups.isNotEmpty) {
                      groups.last.add(a);
                    } else if (a.branch == Branch.random ||
                        a.branch == Branch.choice) {
                      final earlier = groups
                          .where((g) => g.first.branch == a.branch)
                          .firstOrNull;
                      if (earlier == null) {
                        groups.add([a]);
                      } else {
                        earlier.add(a);
                      }
                    } else {
                      groups.add([a]);
                    }
                  }
                  final selected = {...groups};
                  return StatefulBuilder(
                    builder: (cxt, update) {
                      final rules = list
                          .where((a) => selected.any((g) => g.contains(a)))
                          .toList();
                      return BlockDialog(
                        title: pack.name(c.id),
                        fields: [
                          for (final (i, group) in groups.indexed)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              key: ValueKey('reuse-group-$i'),
                              value: selected.contains(group),
                              title: Text(
                                group.map(words.ability).join('\n'),
                                style: const TextStyle(fontSize: 14),
                              ),
                              onChanged: (v) => update(() {
                                if (v == true) {
                                  selected.add(group);
                                } else {
                                  selected.remove(group);
                                }
                              }),
                            ),
                        ],
                        onApply:
                            rules.isEmpty ||
                                rules.length + card.abilities.length > 16
                            ? null
                            : () => Navigator.pop(
                                cxt,
                                rules
                                    .map((a) => Ability.fromJson(a.toJson()))
                                    .toList(),
                              ),
                      );
                    },
                  );
                },
              );
              if (mounted && result != null) Navigator.pop(context, result);
            },
          ),
        if (candidates.length > reuseCount)
          OutlinedButton.icon(
            key: const ValueKey('reuse-more'),
            onPressed: () => setState(() => reuseCount += 32),
            label: Text(
              context.tr('advanced.more', reuseCount, candidates.length),
            ),
            icon: const Icon(Icons.expand_more),
          ),
      ],
    );
  }
}
