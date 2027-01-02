import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../deck/deck.dart';
import '../../deck/draft.dart';
import '../../deck/drafts.dart';
import '../../deck/edit.dart';
import '../../pack/kpack.dart';
import '../../state/desk.dart';
import '../cards/faction_mark.dart';
import '../cards/inspect.dart';
import '../share.dart';
import '../style.dart';
import '../words.dart';
import 'collection.dart';
import 'draft_screen.dart';
import 'roster.dart';

class DeckBuilderScreen extends ConsumerStatefulWidget {
  const DeckBuilderScreen({
    super.key,
    required this.drafts,
    this.initial,
    this.draft,
    this.action,
  });
  final DraftLibrary drafts;
  final Deck? initial;
  final DeckDraft? draft;
  final String? action;
  @override
  ConsumerState<DeckBuilderScreen> createState() => _DeckBuilderScreenState();
}

class _DeckBuilderScreenState extends ConsumerState<DeckBuilderScreen> {
  final _name = TextEditingController();
  late Deck _deck;
  bool _ready = false;
  bool _dirty = false, _failed = false, _writing = false;
  String _id = '';
  final _undo = <Deck>[], _redo = <Deck>[];
  int _serial = 0;
  Future<void> _flush = Future.value();
  final _roster = ScrollController();
  final _focusName = FocusNode();
  final _collectionKey = GlobalKey();
  final _anchors = <String, GlobalKey>{};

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
      final initial = widget.initial;
      if (widget.action == 'copy' && initial != null) {
        _open(
          initial.copyWith(
            name: _freeName(context.tr('deck.duplicateName', initial.name)),
          ),
          dirty: true,
        );
      } else if (widget.draft != null) {
        _open(initial);
        _id = widget.draft!.id;
        _saved = widget.draft!.original;
        _dirty = true;
      } else {
        _open(initial, saved: initial != null);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        switch (widget.action) {
          case 'import':
            await _import();
          case 'draft':
            await _draft();
          case 'preset':
            await _browse(preset: true);
          default:
            return;
        }
        if (mounted && !_dirty && _saved == null) Navigator.pop(context);
      });
      _ready = true;
    }
  }

  String _defaultFaction() {
    final nations = pack.rules.mainFactions;
    final available = {
      for (final card in pack.rules.cards.values)
        if (card.collectible) card.faction,
    };
    return nations
        .firstWhere(
          (f) => available.contains(f.id),
          orElse: () => nations.first,
        )
        .id;
  }

  void _open(Deck? deck, {bool saved = false, bool dirty = false}) {
    // The first workshop nation may only have its headquarters. Keep it
    // selectable, but start a new deck with cards the player can use.
    _deck = deck ?? Deck(_freeName(), _defaultFaction(), []);
    _saved = saved ? _deck.name : null;
    _name.text = _deck.name;
    _id = DateTime.now().microsecondsSinceEpoch.toString();
    _undo.clear();
    _redo.clear();
    _serial++;
    _dirty = dirty;
    _writing = false;
    _failed = false;
    if (dirty) _persist();
  }

  @override
  void dispose() {
    _roster.dispose();
    _focusName.dispose();
    _name.dispose();
    super.dispose();
  }

  void _persist() {
    final revision = ++_serial;
    _dirty = true;
    _writing = true;
    _failed = false;
    final item = (id: _id, deck: _deck, original: _saved);
    _flush = widget.drafts
        .put(item)
        .then(
          (_) {
            if (mounted && revision == _serial) {
              setState(() => _writing = false);
            }
          },
          onError: (Object _) {
            if (mounted && revision == _serial) {
              setState(() {
                _writing = false;
                _failed = true;
              });
            }
          },
        );
  }

  void _change(Deck value, {bool bulk = false}) {
    setState(() {
      _undo.add(_deck);
      _redo.clear();
      _deck = value;
      _persist();
    });
    if (bulk) {
      final version = _serial;
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.only(
              bottom: MediaQuery.sizeOf(context).width < 855 ? 60 : 10,
              left: 8,
              right: 8,
            ),
            content: Text(
              context.tr(
                'ui.total',
                _deck.cards.length,
                _deck.alliedCount(pack.rules),
              ),
            ),
            action: SnackBarAction(
              label: context.tr('ui.undo'),
              onPressed: () {
                if (mounted && version == _serial) _step(false);
              },
            ),
          ),
        );
    } else {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
    }
  }

  void _showRoster(bool visible) {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => _list = visible);
  }

  void _step(bool forward) {
    final from = forward ? _redo : _undo;
    if (from.isEmpty || _saving) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() {
      (forward ? _undo : _redo).add(_deck);
      _deck = from.removeLast();
      _name.text = _deck.name;
      _persist();
    });
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (!await _allowChange() || !mounted) return;
    if (_dirty) notice(context, context.tr('ui.saveDraft'));
    if (mounted) Navigator.pop(context);
  }

  void _locate(DeckIssue issue) {
    setState(() => _list = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (issue == DeckIssue.name) _focusName.requestFocus();
      final id = issueCard(_deck, pack, issue);
      final target = _anchors[id]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, alignment: .5);
      } else if (_roster.hasClients) {
        _roster.jumpTo(0);
      }
    });
  }

  Future<void> _setNations(String main, String? ally) async {
    if (main == _deck.faction && ally == _deck.partner(pack.rules)) return;
    // Keep the legal part of the list. Changing a selector must never
    // discard the user's existing picks without a clear count and consent.
    var next = Deck(_deck.name, main, const [], ally: ally);
    for (final id in _deck.cards) {
      final card = pack.rules.cards[id];
      if (card != null &&
          (card.belongsTo(main) || ally != null && card.belongsTo(ally)) &&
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
    if (mounted) _change(next, bulk: true);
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
    _change(next, bulk: true);
    if (next.cards.length != deckSize) {
      notice(context, context.tr('deck.insufficient'));
    }
  }

  Future<bool> _allowChange() async {
    await _flush;
    if (!mounted) return false;
    if (_failed) {
      notice(context, context.tr('ui.savingError'));
      return false;
    }
    return true;
  }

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

  Future<void> _browse({bool preset = false}) async {
    final data = desk;
    final choice = await showModalBottomSheet<Deck>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final d in [if (!preset) ...data.saved, ...data.starters])
              ListTile(
                key: ValueKey(
                  'deck-open-${data.saved.contains(d) || d.ally != null ? d.name : d.faction}',
                ),
                leading: FactionMark(size: 28, pack: pack, faction: d.faction),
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
      await _flush;
      if (!mounted) return;
      await ref.read(deskProvider.notifier).deleteDeck(name);
      await widget.drafts.remove(_id);
      if (mounted) setState(() => _open(null));
    } catch (_) {
      if (mounted) notice(context, context.tr('settings.fail'));
    }
  }

  bool _valid() {
    final issue = _deck.inspect(pack.rules).firstOrNull;
    if (issue == null) return true;
    setState(() => _list = true);
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('ui.issues', _deck.inspect(pack.rules).length)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in _deck.inspect(pack.rules))
                ListTile(
                  title: Text(c.tr('deck.issue.${item.name}')),
                  onTap: () {
                    Navigator.pop(c);
                    _locate(item);
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.tr('close')),
          ),
        ],
      ),
    );
    return false;
  }

  Future<void> _save() async {
    if (_saving || !_valid()) return;
    setState(() => _saving = true);
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final deck = _deck.copyWith(name: _deck.name.trim());
    try {
      await _flush;
      if (!mounted) return;
      await ref.read(deskProvider.notifier).saveDeck(deck, replace: _saved);
      await widget.drafts.remove(_id);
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
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 855 && size.height >= 480;
    final status = _failed
        ? 'ui.savingError'
        : _writing
        ? 'ui.writing'
        : _dirty
        ? 'ui.saved'
        : 'decks';
    final picker = Collection(
      key: _collectionKey,
      pack: pack,
      deck: _deck,
      add: _add,
      inspect: _inspect,
      remove: _remove,
    );
    final list = Roster(
      controller: _roster,
      anchors: _anchors,
      onIssue: _locate,
      focusName: _focusName,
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
      clear: () => _change(_deck.copyWith(cards: []), bulk: true),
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
      canPop: !_dirty && !_saving && (wide || !_list),
      onPopInvokedWithResult: (popped, _) async {
        if (popped || _saving) return;
        if (!wide && _list) {
          _showRoster(false);
          return;
        }
        await _leave();
      },
      child: FieldPage(
        title: context.tr(status),
        subtitle: 'DECK BUILDER',
        actions: [
          if (_failed)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: context.tr(status),
              onPressed: () => setState(_persist),
            ),
          for (final forward in [false, true])
            IconButton(
              key: ValueKey(forward ? 'deck-redo' : 'deck-undo'),
              tooltip: context.tr(forward ? 'ui.redo' : 'ui.undo'),
              onPressed: _saving || (forward ? _redo : _undo).isEmpty
                  ? null
                  : () => _step(forward),
              icon: Icon(forward ? Icons.redo : Icons.undo),
            ),
          if (size.width >= 980)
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
            style: FilledButton.styleFrom(
              minimumSize: const Size(60, 44),
              padding: const EdgeInsets.symmetric(horizontal: 9),
            ),
            child: FittedBox(child: Text(context.tr('ui.done'))),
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
                    Expanded(
                      child: IndexedStack(
                        index: _list ? 1 : 0,
                        children: [picker, list],
                      ),
                    ),
                    GestureDetector(
                      onVerticalDragEnd: (d) =>
                          _showRoster((d.primaryVelocity ?? 0) < 0),
                      child: Material(
                        color: Tone.high,
                        child: InkWell(
                          key: ValueKey('choice-${!_list}'),
                          onTap: () => _showRoster(!_list),
                          child: SizedBox(
                            height: 52,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _list ? Icons.expand_more : Icons.expand_less,
                                  color: Tone.gold,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: FittedBox(
                                    child: Text(
                                      '${context.tr(_list ? 'deck.collection' : 'deck.list')}   ${context.tr('ui.total', _deck.cards.length, _deck.alliedCount(pack.rules))}',
                                      style: heading(16, color: Tone.gold),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
