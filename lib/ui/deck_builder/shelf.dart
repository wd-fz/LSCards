import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../deck/deck.dart';
import '../../deck/drafts.dart';
import '../../deck/edit.dart';
import '../../state/desk.dart';
import '../../state/mod_download.dart';
import '../../state/store.dart';
import '../cards/faction_mark.dart';
import '../setup.dart';
import '../share.dart';
import '../style.dart';
import '../words.dart';
import 'builder.dart';

class DeckShelf extends ConsumerStatefulWidget {
  const DeckShelf({super.key});
  @override
  ConsumerState<DeckShelf> createState() => _DeckShelfState();
}

class _DeckShelfState extends ConsumerState<DeckShelf> {
  late final drafts = DraftLibrary(
    ModStore.scope(
      ref.read(resourcesProvider).store,
      ref.read(deskProvider).slot,
    ),
    ref.read(deskProvider).pack.id,
  );
  late Future<List<DeckDraft>> items = drafts.load();
  void reload() {
    if (mounted) {
      setState(() {
        items = drafts.load();
      });
    }
  }

  Future<void> open({Deck? deck, DeckDraft? draft, String? action}) async {
    // A draft-saved message from the preceding visit must not cover the
    // persistent mobile roster control when re-entering immediately.
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await push<void>(
      context,
      DeckBuilderScreen(
        drafts: drafts,
        initial: deck,
        draft: draft,
        action: action,
      ),
    );
    reload();
  }

  Future<void> delete(Deck d, DeckDraft? draft) async {
    if (!await ask(
          context,
          context.tr('deck.confirmDelete', d.name),
          context.tr('deck.deleteConfirm'),
          confirm: context.tr('delete'),
        ) ||
        !mounted) {
      return;
    }
    try {
      if (draft != null) {
        await drafts.remove(draft.id);
      } else {
        await ref.read(deskProvider.notifier).deleteDeck(d.name);
        for (final item in await drafts.load()) {
          if (item.original == d.name) {
            await drafts.put((id: item.id, deck: item.deck, original: null));
          }
        }
      }
      reload();
    } catch (_) {
      if (mounted) notice(context, context.tr('settings.fail'));
    }
  }

  @override
  Widget build(BuildContext c) {
    final desk = ref.watch(deskProvider);
    return FieldPage(
      title: c.tr('ui.deckList'),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: FutureBuilder<List<DeckDraft>>(
            future: items,
            builder: (_, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: reload,
                    child: Text(c.tr('ui.savingError')),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final pending = snapshot.requireData;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('new-blank'),
                        onPressed: () => open(),
                        icon: const Icon(Icons.add),
                        label: Text(c.tr('ui.blank')),
                      ),
                      for (final (action, label) in [
                        ('preset', 'ui.preset'),
                        ('draft', 'deck.draft'),
                        ('import', 'deck.import'),
                      ])
                        OutlinedButton(
                          key: ValueKey('new-$action'),
                          onPressed: () => open(action: action),
                          child: Text(c.tr(label)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (pending.isEmpty && desk.saved.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(c.tr('ui.noneYet'), style: heading(17)),
                    ),
                  Text(
                    c.tr('ui.editPrompt'),
                    style: const TextStyle(color: Tone.secondary),
                  ),
                  const SizedBox(height: 12),
                  for (final draft in pending) entry(desk, draft.deck, draft),
                  for (final d in desk.saved) entry(desk, d, null),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _missingMod(Deck deck, List<String> missing) {
    final countries = FactionMod.values.where(
      (m) => m.name == deck.faction || m.name == deck.ally,
    );
    if (missing.any((id) => !countries.any((m) => m.name == id))) {
      return context.tr('mod.needsFaction', missing.join('、'));
    }
    if (ref.read(resourcesProvider).repository.hasWebMod) {
      return '请在模组工坊开启「中国与日本」';
    }
    if (countries.length > 1) return '请导入并启用「中国与日本」合包';
    return '请在模组工坊下载并启用「${countries.single.title}」';
  }

  Widget entry(Desk desk, Deck d, DeckDraft? draft) {
    final pack = desk.pack;
    final issues = d.inspect(pack.rules);
    final elite = d.cards
        .where((id) => pack.rules.cards[id]?.eliteOutside(d.faction) == true)
        .length;
    final missing = [
      for (final id in [d.faction, d.ally])
        if (id != null && !pack.rules.factions.containsKey(id)) id,
    ];
    final status = missing.isNotEmpty
        ? _missingMod(d, missing)
        : draft != null
        ? context.tr('ui.draft', d.cards.length)
        : issues.isEmpty
        ? context.tr('ui.enabled')
        : context.tr(
            'ui.fix',
            elite > 0
                ? context.tr('ui.needFix', elite)
                : context.tr('deck.issue.${issues.first.name}'),
          );
    final key = draft?.id ?? d.name;
    void edit() => open(deck: d, draft: draft);
    return Card(
      color: Tone.panel,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FactionMark(size: 28, pack: pack, faction: d.faction),
                const SizedBox(width: 12),
                Expanded(child: Text(d.name, style: heading(18))),
                DeckCurve(d.curve(pack.rules)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${coalition(context, desk, d)} · ${context.tr('battle.pile', d.cards.length)} · $status',
              style: TextStyle(
                color: issues.isEmpty && draft == null ? Tone.mint : Tone.gold,
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  key: ValueKey('edit-$key'),
                  onPressed: edit,
                  child: Text(context.tr('ui.edit')),
                ),
                TextButton(
                  onPressed: () => open(deck: d, action: 'copy'),
                  child: Text(context.tr('ui.duplicate')),
                ),
                IconButton(
                  tooltip: context.tr('deck.share'),
                  onPressed: issues.isEmpty
                      ? () => shareText(
                          context,
                          context.tr('deck.codes'),
                          context.tr('deck.manualCopy'),
                          d.code,
                        )
                      : null,
                  icon: const Icon(Icons.ios_share),
                ),
                IconButton(
                  tooltip: context.tr('delete'),
                  onPressed: () => delete(d, draft),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
