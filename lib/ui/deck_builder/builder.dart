import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../deck/deck.dart';
import '../../deck/draft.dart';
import '../../deck/edit.dart';
import '../../pack/kpack.dart';
import '../../state/desk.dart';
import '../cards/battle_card.dart';
import '../cards/inspect.dart';
import '../setup.dart';
import '../share.dart';
import '../style.dart';
import '../words.dart';
import 'collection.dart';
import 'draft_screen.dart';
import 'roster.dart';

class DeckBuilderScreen extends ConsumerStatefulWidget {
  const DeckBuilderScreen({super.key});
  @override
  ConsumerState<DeckBuilderScreen> createState() => _DeckBuilderScreenState();
}

class _DeckBuilderScreenState extends ConsumerState<DeckBuilderScreen> {
  final _name = TextEditingController();
  late Deck _deck;
  bool _ready = false;
  bool _dirty = false;
  bool _list = false;
  bool _saving = false;
  String? _saved;
  Desk get desk => ref.read(deskProvider);
  KPack get pack => desk.pack;

  String _freeName([String? original]) {
    final used = desk.saved.map((d) => d.name).toSet();
    if (original != null && !used.contains(original)) return original;
    var i = 1;
    while (used.contains(context.tr('deck.custom', i))) {
      i++;
    }
    return context.tr('deck.custom', i);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _open(desk.saved.firstOrNull, saved: desk.saved.isNotEmpty);
      _ready = true;
    }
  }

  void _open(Deck? deck, {bool saved = false, bool dirty = false}) {
    _deck = deck ?? Deck(_freeName(), pack.rules.mainFactions.first.id, []);
    _saved = saved ? _deck.name : null;
    _name.text = _deck.name;
    _dirty = dirty;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _change(Deck value) => setState(() {
    _deck = value;
    _dirty = true;
  });

  Future<void> _setNations(String main, String? ally) async {
    if (main == _deck.faction && ally == _deck.partner(pack.rules)) return;
    // Keep the legal part of the list. Changing a selector must never
    // discard the user's existing picks without a clear count and consent.
    var next = Deck(_deck.name, main, const [], ally: ally);
    for (final id in _deck.cards) {
      final nation = pack.rules.cards[id]?.faction;
      if ((nation == main || nation == ally) &&
          next.additionIssue(pack.rules, id) == null) {
        next = next.copyWith(cards: [...next.cards, id]);
      }
    }
    final removed = _deck.cards.length - next.cards.length;
    if (removed != 0 &&
        !await ask(
          context,
          context.tr('deck.switch'),
          context.tr('deck.switchBody', removed),
        )) {
      return;
    }
    if (mounted) _change(next);
  }

  void _add(String id) {
    final issue = _deck.additionIssue(pack.rules, id);
    if (issue != null) {
      final card = pack.rules.cards[id];
      notice(
        context,
        issue == DeckIssue.copies && card != null
            ? context.tr(
                'deck.copyMax',
                context.tr('rarity.${card.rarity.name}'),
                pack.name(id),
                card.copyLimit,
              )
            : context.tr('deck.issue.${issue.name}'),
      );
      return;
    }
    _change(_deck.copyWith(cards: [..._deck.cards, id]));
  }

  void _remove(String id) {
    if (!_deck.cards.contains(id)) return;
    _change(_deck.copyWith(cards: _deck.cards.toList()..remove(id)));
  }

  void _inspect(String id) => inspectCard(
    context,
    pack,
    id,
    actions: (c) => FilledButton(
      onPressed: _deck.additionIssue(pack.rules, id) == null
          ? () {
              Navigator.pop(c);
              _add(id);
            }
          : null,
      child: Text(context.tr('deck.add')),
    ),
  );

  void _fill() {
    final next = _deck.fill(pack.rules);
    _change(next);
    if (next.cards.length != deckSize) {
      notice(context, context.tr('deck.insufficient'));
    }
  }

  Future<bool> _allowChange() async =>
      !_dirty || await ask(context, context.tr('deck.unsaved'), _deck.name);

  Future<void> _new() async {
    if (await _allowChange() && mounted) setState(() => _open(null));
  }

  Future<void> _draft() async {
    if (!await _allowChange() || !mounted) return;
    final start = Draft(
      pack.rules,
      Deck(
        _freeName(),
        _deck.faction,
        const [],
        ally: _deck.partner(pack.rules),
      ),
      DateTime.now().microsecondsSinceEpoch & XorShift32.mask,
    );
    final result = await push<Deck>(
      context,
      DraftScreen(pack: pack, initial: start),
    );
    if (result != null && mounted) {
      setState(() {
        _open(result, dirty: true);
        _list = true;
      });
    }
  }

  Future<void> _browse() async {
    final data = desk;
    final choice = await showModalBottomSheet<Deck>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final d in [...data.saved, ...data.starters])
              ListTile(
                key: ValueKey(
                  'deck-open-${data.saved.contains(d) || d.ally != null ? d.name : d.faction}',
                ),
                leading: CommandMark(
                  size: 28,
                  color: factionColor(pack, d.faction),
                ),
                title: Text(
                  data.starters.contains(d)
                      ? context.tr('starter.label', d.name)
                      : d.name,
                ),
                subtitle: Text(
                  [
                    pack.name(d.faction),
                    if (d.partner(pack.rules) case final ally?) pack.name(ally),
                    context.tr('battle.pile', d.cards.length),
                  ].join('  ·  '),
                ),
                trailing: d.inspect(pack.rules).isNotEmpty
                    ? const Icon(Icons.warning_amber_rounded, color: Tone.gold)
                    : const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(c, d),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null || !await _allowChange() || !mounted) return;
    setState(() {
      if (data.starters.contains(choice)) {
        _open(
          choice.copyWith(
            name: _freeName(context.tr('deck.duplicateName', choice.name)),
          ),
          dirty: true,
        );
      } else {
        _open(choice, saved: true);
      }
    });
  }

  Future<void> _delete() async {
    final name = _saved;
    if (name == null ||
        !await ask(
          context,
          context.tr('deck.confirmDelete', name),
          context.tr('deck.deleteConfirm'),
          confirm: context.tr('delete'),
        ) ||
        !mounted) {
      return;
    }
    try {
      await ref.read(deskProvider.notifier).deleteDeck(name);
      if (mounted) setState(() => _open(null));
    } catch (_) {
      if (mounted) notice(context, context.tr('settings.fail'));
    }
  }

  bool _valid() {
    final issue = _deck.inspect(pack.rules).firstOrNull;
    if (issue == null) return true;
    setState(() => _list = true);
    notice(context, context.tr('deck.issue.${issue.name}'));
    return false;
  }

  Future<void> _save() async {
    if (_saving || !_valid()) return;
    setState(() => _saving = true);
    final deck = _deck.copyWith(name: _deck.name.trim());
    try {
      await ref.read(deskProvider.notifier).saveDeck(deck, replace: _saved);
      if (!mounted) return;
      setState(() => _open(deck, saved: true));
      notice(context, context.tr('deck.saved'));
    } on FormatException {
      if (mounted) notice(context, context.tr('deck.duplicate'));
    } catch (_) {
      if (mounted) notice(context, context.tr('settings.fail'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _import() async {
    final code = await receiveText(
      context,
      context.tr('deck.import'),
      context.tr('deck.importHelp'),
    );
    if (code == null || !mounted) return;
    try {
      final deck = Deck.fromCode(code, pack.rules);
      if (!await _allowChange() || !mounted) return;
      setState(() {
        _open(deck.copyWith(name: _freeName(deck.name)), dirty: true);
        _list = true;
      });
      notice(context, context.tr('deck.imported'));
    } on FormatException catch (e) {
      final key = e is InvalidDeck && e.issues.contains(DeckIssue.allyElite)
          ? 'deck.importAllyElite'
          : 'deck.invalid';
      if (mounted) notice(context, context.tr(key));
    }
  }

  void _share() {
    if (_valid()) {
      shareText(
        context,
        context.tr('deck.codes'),
        context.tr('deck.manualCopy'),
        _deck.code,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 855;
    final picker = Collection(
      pack: pack,
      deck: _deck,
      add: _add,
      inspect: _inspect,
      remove: _remove,
    );
    final list = Roster(
      pack: pack,
      deck: _deck,
      name: _name,
      editName: (name) => _change(_deck.copyWith(name: name)),
      chooseFaction: (f) {
        final other = _deck.partner(pack.rules);
        _setNations(f, f == other ? _deck.faction : other);
      },
      chooseAlly: (id) => _setNations(_deck.faction, id.isEmpty ? null : id),
      add: _add,
      remove: _remove,
      inspect: _inspect,
      fill: _fill,
      clear: () => _change(_deck.copyWith(cards: [])),
      delete: _saved == null ? null : _delete,
    );
    final tools = <String, (IconData, VoidCallback)>{
      'create': (Icons.add, _new),
      'draft': (Icons.casino_outlined, _draft),
      'open': (Icons.folder_open_outlined, _browse),
      'import': (Icons.file_download_outlined, _import),
      'share': (Icons.ios_share, _share),
    };
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (popped, _) async {
        if (!popped && !_saving && await _allowChange() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: FieldPage(
        title: context.tr('decks'),
        subtitle: 'DECK BUILDER',
        actions: [
          if (wide)
            for (final e in tools.entries)
              IconButton(
                key: ValueKey('deck-${e.key}'),
                tooltip: context.tr('deck.${e.key}'),
                onPressed: e.value.$2,
                icon: Icon(e.value.$1),
              )
          else
            PopupMenuButton<String>(
              key: const ValueKey('deck-actions'),
              icon: const Icon(Icons.more_horiz),
              onSelected: (id) => tools[id]!.$2(),
              itemBuilder: (c) => [
                for (final e in tools.entries)
                  PopupMenuItem(
                    value: e.key,
                    child: Text(context.tr('deck.${e.key}')),
                  ),
              ],
            ),
          const SizedBox(width: 6),
          FilledButton(
            key: const ValueKey('save-deck'),
            onPressed: _saving ? null : _save,
            child: Text(context.tr(wide ? 'deck.save' : 'save')),
          ),
        ],
        body: AbsorbPointer(
          absorbing: _saving,
          child: wide
              ? Row(
                  children: [
                    Expanded(child: picker),
                    SizedBox(
                      width: MediaQuery.sizeOf(context).width >= 1120
                          ? 376
                          : 315,
                      child: list,
                    ),
                  ],
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                      child: ChoiceStrip<bool>(
                        values: const [false, true],
                        selected: _list,
                        onChanged: (v) => setState(() => _list = v),
                        label: (v) => v
                            ? '${context.tr('deck.list')}  ${_deck.cards.length}/$deckSize'
                            : context.tr('deck.collection'),
                      ),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: _list ? 1 : 0,
                        children: [picker, list],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
