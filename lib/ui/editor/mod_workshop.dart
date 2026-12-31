import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../deck/deck.dart';
import '../../pack/kpack.dart';
import '../../pack/official_catalog.dart';
import '../../state/desk.dart';
import '../../state/pack_shelf.dart';
import '../../state/workshop_files.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../cards/faction_mark.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';
import 'keyword_manager.dart';
import 'mod_forms.dart';
import 'official_shop.dart';
import 'workshop.dart';

part 'mod_overview.dart';

/// The original pack is read-only. Only selecting a mod updates the current
/// game. Opening, importing or editing an inactive copy never switches it.
class ModWorkshop extends ConsumerStatefulWidget {
  const ModWorkshop({super.key});
  @override
  ConsumerState<ModWorkshop> createState() => _LibraryState();
}

abstract class _Page<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  bool _busy = false;
  GameResources get data => ref.read(resourcesProvider);
  KPack get builtInPack => ref.read(deskProvider).builtIn;
  DeskController get desk => ref.read(deskProvider.notifier);
  WorkshopFiles get files => ref.read(workshopFilesProvider);

  Future<void> run(
    Future<void> Function() action, {
    String error = 'editor.packFail',
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ModIssue catch (e) {
      if (mounted) notice(context, context.tr('mod.issue.${e.name}'));
    } on Exception {
      if (mounted) notice(context, context.tr(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> exportMod(KPack pack) async {
    final name = '${pack.id}.kpack';
    final target = files;
    final bytes = await data.repository.encode(pack);
    if (!mounted) return;
    final saved = await target.save(name, bytes);
    if (saved && mounted) notice(context, context.tr('editor.exported', name));
  }

  Future<void> use(String? slot) => run(() async {
    if (slot != null && data.repository.enabled.contains(slot)) {
      await desk.disableMod(slot);
    } else {
      await desk.selectMod(slot);
    }
    if (!mounted) return;
    final selected = ref.read(deskProvider);
    notice(
      context,
      context.tr(
        selected.playable.isEmpty ? 'mod.notReady' : 'mod.nowActive',
        selected.pack.name(selected.pack.id),
      ),
    );
  }, error: 'editor.packBad');

  Widget page(Widget child) => PopScope(
    canPop: !_busy,
    child: Stack(
      fit: StackFit.expand,
      children: [
        AbsorbPointer(absorbing: _busy, child: child),
        if (_busy && (ModalRoute.isCurrentOf(context) ?? false))
          const ColoredBox(
            color: Color(0x80101e1e),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    ),
  );

  Widget body(
    BuildContext context, {
    required Widget Function(bool small) content,
  }) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1120),
      child: LayoutBuilder(
        builder: (context, box) {
          final small = box.maxWidth < 620;
          return ListView(
            key: const PageStorageKey('mods-scroll'),
            padding: EdgeInsets.fromLTRB(
              small ? 12 : 30,
              small ? 13 : 25,
              small ? 12 : 30,
              36,
            ),
            children: [content(small)],
          );
        },
      ),
    ),
  );
}

class _LibraryState extends _Page<ModWorkshop> {
  // The editing destination is independent of the currently enabled pack.
  String? _target;

  Future<void> _quickFaction(ModEntry? entry) => run(() async {
    final original = entry == null
        ? null
        : await data.repository.open(entry.slot);
    if (!mounted) return;
    final next = original == null
        ? await modForm(context, builtInPack, direct: true)
        : await factionForm(context, builtInPack, original, direct: true);
    if (!mounted || next == null) return;
    if (entry != null &&
        !await allowRuleChange(context, desk, entry, original!, next)) {
      return;
    }
    if (!mounted) return;
    final saved = entry == null
        ? await desk.addMod(next)
        : await desk.saveMod(entry, next);
    await _enter(saved, next);
  });

  Future<void> _quickCard(ModEntry? entry) => run(() async {
    // A new project remains in memory until the user saves their first card.
    final pack = entry == null
        ? builtInPack.newMod(
            ModProfile(
              id: 'mod.${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
              title: context.tr('mod.mine'),
            ),
            FactionProfile(
              id: 'faction',
              title: context.tr('mod.firstName'),
              color: 0x65dec2,
              headquarters: context.tr('mod.firstHq'),
            ),
            template: builtInPack.rules.mainFactions.first.id,
          )
        : await data.repository.open(entry.slot);
    if (!mounted) return;
    await push<void>(
      context,
      Workshop(
        entry: entry,
        initial: pack,
        faction: pack.rules.factions.keys.last,
        startNew: true,
        onSaved: (saved, _) {
          if (mounted) setState(() => _target = saved.slot);
        },
      ),
    );
  });

  Widget _shortcuts(Desk state, Map<String, String> titles, bool compact) {
    final selected =
        _target ??
        data.repository.enabled.personal.lastOrNull?.slot ??
        (state.slot != null ? '' : null);
    final entry = selected == ''
        ? null
        : state.mods.where((e) => e.slot == selected).firstOrNull ??
              state.mods.firstOrNull;
    final destination = state.mods.isEmpty
        ? Text(
            context.tr('mod.quickHint'),
            style: const TextStyle(color: Tone.secondary, fontSize: 13),
          )
        : PickField<String>(
            id: 'mod-destination',
            label: context.tr('mod.destination'),
            options: [...titles.keys, ''],
            value: entry?.slot ?? '',
            name: (v) => titles[v] ?? context.tr('mod.newProject'),
            onChanged: (v) => setState(() => _target = v),
          );
    Widget action(
      String key,
      IconData icon,
      String label,
      VoidCallback open,
      Color color,
    ) => Expanded(
      child: FilledButton.icon(
        key: ValueKey(key),
        onPressed: open,
        style: FilledButton.styleFrom(
          foregroundColor: Tone.deep,
          backgroundColor: color,
          minimumSize: const Size(0, 54),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        icon: Icon(icon, size: 21),
        label: FittedBox(
          child: Text(context.tr(label), style: heading(16, color: Tone.deep)),
        ),
      ),
    );
    final actions = Row(
      children: [
        action(
          'quick-faction',
          Icons.flag_outlined,
          'mod.quickFaction',
          () => _quickFaction(entry),
          Tone.mint,
        ),
        const SizedBox(width: 10),
        action(
          'quick-card',
          Icons.style_outlined,
          'mod.quickCard',
          () => _quickCard(entry),
          Tone.gold,
        ),
      ],
    );
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [actions, const SizedBox(height: 14), destination],
          )
        : Row(
            children: [
              Expanded(flex: 3, child: actions),
              const SizedBox(width: 22),
              Expanded(flex: 2, child: destination),
            ],
          );
  }

  Future<void> _enter(ModEntry entry, KPack pack) async {
    if (!mounted) return;
    setState(() => _target = entry.slot);
    await push<void>(context, _ModOverview(pack: pack, entry: entry));
  }

  Future<void> _create({ModEntry? copy, bool builtIn = false}) => run(() async {
    final seed = copy != null
        ? await data.repository.open(copy.slot)
        : builtIn
        ? builtInPack
        : null;
    if (!mounted) return;
    final pack = await modForm(
      context,
      builtInPack,
      original: seed,
      duplicate: seed != null,
    );
    if (!mounted || pack == null) return;
    final entry = await desk.addMod(pack);
    await _enter(entry, pack);
  });

  Future<void> _import() => run(() async {
    final raw = await files.pick(WorkshopFile.pack);
    if (raw == null || !mounted) return;
    // A .kpack downloaded from the static site can use the same verified
    // stock assets as the store. A manual import is always a personal copy.
    final base = builtInPack;
    final pack = (await data.repository.decode(raw)).restoreStockAssets(base);
    if (!mounted) return;
    final name = pack.name(pack.id);
    final message = context.tr(
      'mod.importBody',
      name,
      pack.rules.factions.length,
      pack.rules.cards.length,
    );
    if (!await ask(
          context,
          context.tr('mod.import'),
          message,
          confirm: context.tr('mod.importNow'),
        ) ||
        !mounted) {
      return;
    }
    final entry = await desk.addMod(pack);
    await _enter(entry, pack);
  }, error: 'editor.packBad');

  Future<void> _remove(ModEntry entry, String displayName) => run(() async {
    final yes = await ask(
      context,
      context.tr('mod.delete'),
      context.tr(
        data.repository.groupsFor(entry.slot).isEmpty
            ? 'mod.deleteBody'
            : 'mod.deleteGroupBody',
        displayName,
      ),
      confirm: context.tr('delete'),
    );
    if (!yes || !mounted) return;
    await desk.deleteMod(entry.slot);
    if (mounted) notice(context, context.tr('mod.deleted'));
  });

  Future<void> _exportSlot(Desk state, String? slot) => run(() async {
    await exportMod(
      slot == null
          ? state.builtIn
          : await data.repository.open(slot, builtIn: state.builtIn),
    );
  }, error: 'editor.fileFail');

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deskProvider);
    final enabled = data.repository.enabled;
    // Identical imports retain the author's title, ID and portable hashes.
    // Label later copies locally so a delete prompt names the chosen row.
    final counts = <String, int>{};
    final titles = <String, String>{};
    for (final m in state.mods.reversed) {
      final title = m.profile.title;
      final n = counts.update(title, (value) => value + 1, ifAbsent: () => 1);
      titles[m.slot] = n == 1 ? title : context.tr('mod.sameTitle', title, n);
    }
    final members = {
      for (final m in enabled.personal) m.slot: titles[m.slot]!,
      for (final m in enabled.official)
        m.slot: '${m.release.info.title} v${m.release.version}',
    };
    final small = MediaQuery.sizeOf(context).width < 560;
    return page(
      FieldPage(
        title: context.tr('editor'),
        subtitle: 'MODS',
        actions: [
          if (MediaQuery.sizeOf(context).width < 460)
            IconButton(
              key: const ValueKey('official-shop'),
              tooltip: '官方仓库',
              icon: const Icon(Icons.storefront_outlined, color: Tone.gold),
              onPressed: () => push<void>(context, const OfficialShop()),
            )
          else
            TextButton.icon(
              key: const ValueKey('official-shop'),
              onPressed: () => push<void>(context, const OfficialShop()),
              icon: const Icon(Icons.storefront_outlined, size: 20),
              label: const Text('官方仓库'),
            ),
          SizedBox(width: small ? 0 : 10),
          if (small)
            IconButton(
              key: const ValueKey('import-mod'),
              tooltip: context.tr('mod.import'),
              onPressed: _import,
              icon: const Icon(Icons.file_open_outlined, color: Tone.mint),
            )
          else
            OutlinedButton.icon(
              key: const ValueKey('import-mod'),
              onPressed: _import,
              icon: const Icon(Icons.file_open_outlined, size: 18),
              label: Text(context.tr('mod.import')),
            ),
          SizedBox(width: small ? 3 : 12),
          FilledButton.icon(
            key: const ValueKey('new-mod'),
            onPressed: () => _create(),
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('mod.create')),
            style: small
                ? FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  )
                : null,
          ),
        ],
        body: body(
          context,
          content: (compact) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _shortcuts(state, titles, compact),
              const SizedBox(height: 20),
              _Banner(
                pack: state.pack,
                label: enabled.mixed && state.slot != null
                    ? context.tr('mod.activeGroup', enabled.length)
                    : context.tr(
                        state.slot == null
                            ? 'mod.activeBase'
                            : 'mod.activePool',
                      ),
                footer: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (enabled.length != 0)
                      OutlinedButton.icon(
                        key: const ValueKey('use-base'),
                        onPressed: () => use(null),
                        icon: const Icon(Icons.restore, size: 17),
                        label: Text(context.tr('mod.restore')),
                      )
                    else
                      OutlinedButton.icon(
                        key: const ValueKey('copy-base'),
                        onPressed: () => _create(builtIn: true),
                        icon: const Icon(Icons.copy_all_rounded, size: 17),
                        label: Text(context.tr('mod.cloneBase')),
                      ),
                    if (enabled.mixed)
                      PopupMenuButton<String>(
                        key: const ValueKey('export-active'),
                        tooltip: context.tr('mod.export'),
                        icon: const Icon(
                          Icons.file_download_outlined,
                          color: Tone.gold,
                        ),
                        onSelected: (slot) => _exportSlot(state, slot),
                        itemBuilder: (_) => [
                          for (final member in members.entries)
                            PopupMenuItem(
                              value: member.key,
                              child: Text(member.value),
                            ),
                        ],
                      )
                    else
                      IconButton(
                        key: const ValueKey('export-active'),
                        tooltip: context.tr('mod.export'),
                        onPressed: () => _exportSlot(state, state.slot),
                        icon: const Icon(
                          Icons.file_download_outlined,
                          color: Tone.gold,
                        ),
                      ),
                  ],
                ),
              ),
              if (enabled.mixed || enabled.official.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final member in members.entries)
                      InputChip(
                        key: ValueKey('stop-${member.key}'),
                        label: Text(
                          member.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        deleteButtonTooltipMessage: context.tr(
                          'mod.stopOne',
                          member.value,
                        ),
                        onDeleted: () => use(member.key),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              if (data.repository.needsWebRestore) ...[
                Card(
                  child: ListTile(
                    key: const ValueKey('restore-official-mod'),
                    leading: const Icon(Icons.history, color: Tone.gold),
                    title: const Text('恢复旧网页合包'),
                    subtitle: const Text(
                      '在官方仓库安装并启用「中国与日本」，即可继续使用原卡组、训练和对局记录。',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push<void>(context, const OfficialShop()),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Text(context.tr('mod.mine'), style: heading(19)),
                  const SizedBox(width: 10),
                  Text(
                    '${state.mods.length}',
                    style: figures(19, color: Tone.gold),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.tr('mod.overlay'),
                style: const TextStyle(color: Tone.secondary, fontSize: 13),
              ),
              const SizedBox(height: 10),
              if (state.mods.isEmpty) ...[
                Text(
                  context.tr('mod.empty'),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: Tone.secondary,
                  ),
                ),
                const SizedBox(height: 16),
                _FirstSteps(create: () => _create(), import: _import),
              ] else ...[
                for (final (index, m) in state.mods.indexed)
                  _item(
                    m,
                    index,
                    enabled.contains(m.slot),
                    compact,
                    titles[m.slot]!,
                  ),
                const SizedBox(height: 6),
                Text(
                  context.tr('mod.local'),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: Tone.secondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(ModEntry m, int i, bool active, bool small, String displayName) {
    final info = m.profile;
    void open() => run(() async {
      final pack = await data.repository.open(m.slot);
      await _enter(m, pack);
    }, error: 'editor.packBad');
    final summary = [
      'v${info.version}',
      if (info.author.isNotEmpty) info.author,
      context.tr('mod.count', m.factions, m.cards),
    ].join('   ·   ');
    final accent = active ? Tone.mint : Tone.secondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: BorderSide(
            color: active ? Tone.mint.withValues(alpha: .7) : Tone.stroke,
          ),
        ),
        color: Tone.panel,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('open-mod-$i'),
          onTap: open,
          child: Padding(
            padding: EdgeInsets.only(
              left: small ? 12 : 21,
              top: 14,
              bottom: 14,
              right: 4,
            ),
            child: Row(
              children: [
                if (!small) ...[
                  Icon(
                    active
                        ? Icons.check_circle_outline
                        : Icons.inventory_2_outlined,
                    color: accent,
                    size: 25,
                  ),
                  const SizedBox(width: 20),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: heading(small ? 16 : 19),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        summary,
                        style: const TextStyle(
                          color: Tone.secondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (info.summary.isNotEmpty && !small) ...[
                        const SizedBox(height: 4),
                        Text(
                          info.summary,
                          style: const TextStyle(color: Tone.dim, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  key: ValueKey(
                    active ? 'deactivate-mod-$i' : 'activate-mod-$i',
                  ),
                  onPressed: () => use(m.slot),
                  child: Text(
                    context.tr(active ? 'mod.disable' : 'mod.activate'),
                  ),
                ),
                if (!small) ...[
                  const SizedBox(width: 17),
                  OutlinedButton(
                    onPressed: open,
                    child: Text(context.tr('mod.open')),
                  ),
                ],
                PopupMenuButton<String>(
                  key: ValueKey('mod-menu-$i'),
                  tooltip: context.tr('mod.more'),
                  onSelected: (v) => switch (v) {
                    'open' => open(),
                    'duplicate' => _create(copy: m),
                    'export' => run(() async {
                      final pack = await data.repository.open(m.slot);
                      if (mounted) await exportMod(pack);
                    }, error: 'editor.fileFail'),
                    _ => _remove(m, displayName),
                  },
                  icon: const Icon(Icons.more_vert),
                  itemBuilder: (_) => [
                    for (final act in ['open', 'duplicate', 'export', 'delete'])
                      PopupMenuItem(
                        value: act,
                        key: ValueKey('mod-menu-$act'),
                        child: Text(
                          context.tr('mod.$act'),
                          style: TextStyle(
                            color: act == 'delete' ? Tone.red : Tone.paper,
                          ),
                        ),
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
}

class _FirstSteps extends StatelessWidget {
  const _FirstSteps({required this.create, required this.import});
  final VoidCallback create, import;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final small = c.maxWidth < 560;
      return Wrap(
        spacing: 14,
        runSpacing: 10,
        children: [
          for (final (label, icon, action) in [
            ('create', Icons.post_add_rounded, create),
            ('import', Icons.file_open_outlined, import),
          ])
            SizedBox(
              width: small ? c.maxWidth : (c.maxWidth - 14) / 2,
              child: Material(
                color: Tone.panel,
                borderRadius: corners,
                child: InkWell(
                  onTap: action,
                  borderRadius: corners,
                  child: Padding(
                    padding: EdgeInsets.all(small ? 15 : 23),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: 29,
                          color: label == 'create' ? Tone.gold : Tone.mint,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('mod.$label'),
                                style: heading(16),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                context.tr('mod.${label}Hint'),
                                style: const TextStyle(
                                  color: Tone.secondary,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right, color: Tone.dim),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.pack,
    required this.label,
    required this.footer,
  });
  final KPack pack;
  final String label;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final profile = ModProfile.read(pack);
    final info = [
      if (profile.author.isNotEmpty) profile.author,
      context.tr(
        'mod.count',
        pack.rules.factions.length,
        pack.rules.cards.length,
      ),
    ].join('    ·    ');
    final small = MediaQuery.sizeOf(context).width < 620;
    return ClipRRect(
      borderRadius: corners,
      child: Stack(
        children: [
          Positioned.fill(
            child: CardArt(
              bytes: pack.artwork(pack.id),
              look: pack.style(pack.id),
              kind: CardKind.headquarters,
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xf50c1a1b),
                    Color(0xca0c1a1b),
                    Color(0x440c1a1b),
                  ],
                  stops: [0, .50, 1],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: Tone.stroke),
                borderRadius: corners,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(small ? 17 : 27),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.layers_outlined,
                      size: 18,
                      color: Tone.mint,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label,
                        style: heading(13, color: Tone.mint),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  profile.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: heading(small ? 25 : 32),
                ),
                const SizedBox(height: 6),
                Text(
                  info,
                  style: const TextStyle(
                    color: Tone.paper,
                    fontSize: 13,
                    height: 1.4,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (profile.summary.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    profile.summary,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Tone.secondary, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 15),
                footer,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
