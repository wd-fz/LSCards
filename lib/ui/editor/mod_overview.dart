part of 'mod_workshop.dart';

class _ModOverview extends ConsumerStatefulWidget {
  const _ModOverview({required this.entry, required this.pack});
  final ModEntry entry;
  final KPack pack;
  @override
  ConsumerState<_ModOverview> createState() => _OverviewState();
}

class _OverviewState extends _Page<_ModOverview> {
  late ModEntry _entry = widget.entry;
  late KPack _pack = widget.pack;

  void _updated(ModEntry entry, KPack pack) {
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _pack = pack;
    });
  }

  Future<void> _save(KPack next) async {
    if (!await allowRuleChange(context, desk, _entry, _pack, next) ||
        !mounted) {
      return;
    }
    final entry = await desk.saveMod(_entry, next);
    _updated(entry, next);
    if (mounted) notice(context, context.tr('mod.saved'));
  }

  Future<void> _keywords() => run(() async {
    final edited = await manageKeywords(context, _pack);
    if (edited != null && mounted) await _save(edited);
  });

  Future<void> _profile() => run(() async {
    final changed = await modForm(context, builtInPack, original: _pack);
    if (changed != null && mounted) await _save(changed);
  });

  Future<void> _faction([Faction? f]) => run(() async {
    final changed = await factionForm(context, builtInPack, _pack, faction: f);
    if (changed != null && mounted) await _save(changed);
  });

  Future<void> _delete(Faction f) => run(() async {
    final count = _pack.rules.cards.values
        .where((card) => card.faction == f.id)
        .length;
    final confirmed = await ask(
      context,
      context.tr('mod.removeFaction'),
      context.tr('mod.removeBody', _pack.name(f.id), count),
      confirm: context.tr('delete'),
    );
    if (!confirmed || !mounted) return;
    await _save(_pack.withoutFaction(f.id));
  });

  void _cards([String? faction]) => push<void>(
    context,
    Workshop(
      entry: _entry,
      initial: _pack,
      faction: faction,
      onSaved: _updated,
    ),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(deskProvider);
    final active = data.repository.enabled.contains(_entry.slot);
    final mainCount = _pack.rules.mainFactions.length;
    final factions = _pack.rules.factions.values.toList().reversed;
    final enough = _pack.rules.mainFactions.any(
      (f) => Deck.starter(_pack.rules, f.id, '_').cards.length == deckSize,
    );
    final mainCards = _pack.rules.cards.values
        .where((c) => c.collectible)
        .length;
    return page(
      FieldPage(
        title: context.tr('mod.overview'),
        actions: [
          IconButton(
            key: const ValueKey('edit-mod'),
            tooltip: context.tr('mod.edit'),
            onPressed: _profile,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            key: const ValueKey('export-mod'),
            tooltip: context.tr('mod.export'),
            onPressed: () =>
                run(() => exportMod(_pack), error: 'editor.fileFail'),
            icon: const Icon(Icons.file_download_outlined, color: Tone.mint),
          ),
          const SizedBox(width: 4),
          if (!active)
            FilledButton(
              key: const ValueKey('enable-mod'),
              onPressed: () => use(_entry.slot),
              child: Text(context.tr('mod.activate')),
            )
          else
            OutlinedButton(
              key: const ValueKey('disable-mod'),
              onPressed: () => use(_entry.slot),
              child: Text(context.tr('mod.disable')),
            ),
        ],
        body: body(
          context,
          content: (compact) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Banner(
                pack: _pack,
                label:
                    '${context.tr(active ? 'mod.active' : 'mod.inactive')}   ·   v${_entry.profile.version}',
                footer: Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('edit-cards'),
                      onPressed: () => _cards(),
                      icon: const Icon(Icons.style_outlined, size: 19),
                      label: Text(context.tr('mod.cards')),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('mod-keywords'),
                      onPressed: _keywords,
                      icon: const Icon(Icons.label_outline_rounded, size: 19),
                      label: const Text('词条库'),
                    ),
                    Text(
                      context.tr('mod.collectible', mainCards),
                      style: const TextStyle(
                        color: Tone.secondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (!enough)
                Padding(
                  padding: const EdgeInsets.only(top: 13),
                  child: Text(
                    context.tr('mod.needDeck'),
                    style: const TextStyle(
                      color: Tone.gold,
                      height: 1.45,
                      fontSize: 13,
                    ),
                  ),
                ),
              const SizedBox(height: 19),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('mod.nations'), style: heading(18)),
                        const SizedBox(height: 4),
                        Text(
                          context.tr(
                            'mod.roles',
                            mainCount,
                            factions.length - mainCount,
                          ),
                          style: const TextStyle(
                            color: Tone.secondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('new-faction'),
                    onPressed: () => _faction(),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(context.tr('mod.addFaction')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth >= 930
                      ? 3
                      : box.maxWidth >= 580
                      ? 2
                      : 1;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final f in factions)
                        SizedBox(
                          width: (box.maxWidth - 12 * (cols - 1)) / cols,
                          child: _nation(f, mainCount),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nation(Faction f, int mainCount) {
    final id = f.id;
    final children = _pack.rules.cards.values.where((c) => c.faction == id);
    final cards = children.where((c) => c.collectible).length;
    final tint = factionColor(_pack, id);
    final theme = _pack.lookup('theme.$id') ?? '';
    final secondary = f.allyOnly
        ? context.tr('mod.eliteRule')
        : _pack.name(f.hq);
    return Material(
      color: Tone.panel,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(side: thin, borderRadius: corners),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: CardArt(
                  bytes: _pack.artwork(id),
                  look: _pack.style(id),
                  kind: CardKind.headquarters,
                  tint: tint,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xf00a181a), Color(0x680a181a)],
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                    ),
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: ValueKey('mod-cards-$id'),
                  onTap: () => _cards(id),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(15, 11, 9, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            FactionMark(pack: _pack, faction: id, size: 30),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: tint,
                                borderRadius: corners,
                              ),
                              child: Text(
                                context.tr(
                                  f.allyOnly ? 'mod.ally' : 'mod.main',
                                ),
                                style: heading(12, color: Tone.deep),
                              ),
                            ),
                            const Spacer(),
                            const Icon(Icons.chevron_right, color: Tone.paper),
                          ],
                        ),
                        const SizedBox(height: 15),
                        Text(
                          _pack.name(id),
                          style: heading(20),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            secondary,
                            if (theme.isNotEmpty) theme,
                          ].join('   ·   '),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Tone.paper,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 0, 0, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(
                      'mod.nationCount',
                      cards,
                      children.where((c) => c.token).length,
                    ),
                    style: const TextStyle(color: Tone.secondary, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  key: ValueKey('mod-edit-$id'),
                  onPressed: () => _faction(f),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(52, 42),
                  ),
                  child: Text(
                    context.tr('mod.modify'),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                PopupMenuButton<String>(
                  key: ValueKey('nation-menu-$id'),
                  tooltip: context.tr('mod.more'),
                  icon: const Icon(Icons.more_horiz, size: 20),
                  onSelected: (v) {
                    if (v == 'cards') {
                      _cards(id);
                    } else {
                      _delete(f);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'cards',
                      child: Text(context.tr('mod.cards')),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      key: ValueKey('remove-$id'),
                      enabled: f.allyOnly || mainCount > 1,
                      child: Text(
                        context.tr('mod.removeFaction'),
                        style: TextStyle(
                          color: f.allyOnly || mainCount > 1
                              ? Tone.red
                              : Tone.dim,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
