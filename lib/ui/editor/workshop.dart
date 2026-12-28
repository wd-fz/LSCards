import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/card_draft.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../../state/desk.dart';
import '../../state/pack_shelf.dart';
import '../../state/sandbox.dart';
import '../../state/workbench.dart';
import '../../state/workshop_files.dart';
import '../battle/screen.dart';
import '../setup.dart';
import '../share.dart';
import '../style.dart';
import '../words.dart';
import 'abilities.dart';
import 'art_controls.dart';
import 'art_templates.dart';
import 'card_sources.dart';
import 'library.dart';
import 'preview.dart';
import 'print_export.dart';
import 'properties.dart';
import 'rule_lab.dart';

part 'workspace_actions.dart';

Future<bool> allowRuleChange(
  BuildContext context,
  DeskController desk,
  ModEntry entry,
  KPack original,
  KPack next,
) async {
  if (original.rulesHash == next.rulesHash ||
      !await desk.hasModCheckpoint(entry, original)) {
    return true;
  }
  if (!context.mounted) return false;
  return ask(
    context,
    context.tr('mod.rulesChange'),
    context.tr('mod.rulesBody'),
    confirm: context.tr('save'),
  );
}

class Workshop extends ConsumerStatefulWidget {
  const Workshop({
    super.key,
    required this.entry,
    required this.initial,
    required this.onSaved,
    this.faction,
    this.startNew = false,
  });
  final bool startNew;
  final ModEntry? entry;
  final KPack initial;
  final String? faction;
  final void Function(ModEntry, KPack) onSaved;
  @override
  ConsumerState<Workshop> createState() => _WorkshopState();
}

class _WorkshopState extends ConsumerState<Workshop> {
  late Workbench _bench;
  TrialSetup _labSetup = const TrialSetup();
  late ModEntry? _entry;
  String? _faction;
  bool _busy = false;
  String _pane = 'list', _tab = 'basic';
  CardLibrary? _library;
  KPack get pack => _bench.pack;
  CardDraft get draft => _bench.current;
  GameResources get data => ref.read(resourcesProvider);
  KPack get builtInPack => ref.read(deskProvider).builtIn;
  WorkshopFiles get files => ref.read(workshopFilesProvider);
  bool get wide => ScreenSize.of(MediaQuery.sizeOf(context)) == ScreenSize.wide;
  String get description => draft.automatic
      ? RuleText(context.tr, pack.name).card(draft.card)
      : draft.text;

  @override
  void initState() {
    super.initState();
    _entry = widget.entry;
    _faction = widget.faction;
    _bench = _initial(widget.initial, fresh: widget.startNew);
  }

  Workbench _initial(KPack active, {bool fresh = false}) {
    final cards = active.rules.cards.values.where(
      (c) => _faction == null || c.faction == _faction,
    );
    final first =
        cards.where((c) => c.collectible).firstOrNull ?? cards.firstOrNull;
    if (first == null || fresh) {
      _pane = 'edit';
      return Workbench.newCard(
        active,
        CardDraft.newUnit(
          active,
          builtInPack.lookup('editor.blank')!,
          faction: _faction,
        ),
      );
    }
    return Workbench.open(active, first.id);
  }

  Future<void> _run(String error, Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await action();
    } on ModIssue catch (e) {
      if (mounted) notice(context, context.tr('mod.issue.${e.name}'));
    } on Exception catch (_) {
      if (mounted) notice(context, context.tr(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _update(CardDraft next) => setState(() => _bench.change(next));

  void _replace(Workbench bench, {bool reset = true}) {
    setState(() {
      if (bench.id != _bench.id || reset) _labSetup = const TrialSetup();
      _bench = bench;
      if (_faction != null) _faction = draft.card.faction;
      if (reset) {
        _tab = 'basic';
        _pane = 'edit';
      }
    });
  }

  Future<bool> _allowDiscard() async =>
      !_bench.dirty ||
      await ask(
        context,
        context.tr('editor.discard'),
        context.tr('editor.discardInfo'),
      );

  Future<void> _filter(String? faction) async {
    if (_faction == faction) return;
    final changeCard = faction != null && faction != draft.card.faction;
    if (changeCard && (!await _allowDiscard() || !mounted)) return;
    setState(() {
      _faction = faction;
      if (changeCard) {
        _bench = _initial(pack);
        _tab = 'basic';
      }
    });
  }

  Future<void> _create() async {
    if (!await _allowDiscard() || !mounted) return;
    _replace(
      Workbench.newCard(
        pack,
        CardDraft.newUnit(
          pack,
          context.tr('editor.blank'),
          faction: _faction ?? draft.card.faction,
        ),
      ),
    );
  }

  Future<void> _fromTemplate() async {
    final faction = _faction ?? draft.card.faction;
    final choice = await chooseCardSource(context, pack, forFaction: faction);
    if (choice == null || !mounted) return;
    if (!await _allowDiscard() || !mounted) return;
    final name = choice.pack.name(choice.id);
    final title = context.tr('editor.copyTitle', name);
    final next = CardDraft.fromTemplate(
      source: choice.pack,
      id: choice.id,
      target: pack,
      faction: faction,
      builtIn: identical(choice.pack, builtInPack),
      title: title.length <= 64 ? title : name,
    );
    _replace(Workbench.newCard(pack, next));
    if (next.card.rarity != choice.pack.rules[choice.id].rarity) {
      notice(context, context.tr('mod.demote'));
    }
  }

  Future<void> _select(String id) async {
    if (id == _bench.source) {
      setState(() => _pane = 'edit');
      return;
    }
    if (!await _allowDiscard() || !mounted) return;
    _replace(Workbench.open(pack, id));
  }

  void _copy() {
    final next = _bench.duplicate(context.tr('editor.copyTitle', draft.title));
    _replace(Workbench.newCard(pack, next));
  }

  final _propertiesKey = GlobalKey();
  String _section(Diagnostic d) {
    if (d.code.startsWith('advanced.') ||
        d.path.isNotEmpty ||
        const {
          'spell.empty',
          'manual.empty',
          'target.conflict',
          'tree.large',
          'link.duplicate',
        }.contains(d.code)) {
      return 'effects';
    }
    if (d.code.startsWith('art.')) return 'design';
    return 'basic';
  }

  String _field(Diagnostic d) {
    if (d.path.isNotEmpty) {
      final path = d.path.split('.').map(int.parse).map((v) => v - 1).toList();
      if (path.length > 1) return 'effect-${path[0]}-${path[1]}';
      return d.code == 'effects.empty'
          ? 'effect-add-${path.first}'
          : 'trigger-${path.first}';
    }
    if (_section(d) == 'effects') return 'ability-add';
    final name = d.code.split('.').first;
    return switch (name) {
      'name' => 'edit-title',
      'description' => 'edit-text',
      'id' || 'rarity' || 'faction' || 'token' => 'edit-$name',
      'cost' ||
      'health' ||
      'operation' ||
      'attack' ||
      'armor' ||
      'resistance' => 'stat-$name',
      'smoke' || 'covert' || 'cooperation' => 'trait-$name',
      'stats' => 'stat-attack',
      'art' => 'upload-art',
      _ => 'edit-kind',
    };
  }

  Future<void> _jump(Diagnostic d) async {
    if (d.id != _bench.id && pack.rules.cards.containsKey(d.id)) {
      await _select(d.id);
      if (!mounted || _bench.id != d.id) return;
    }
    setState(() {
      _pane = 'edit';
      _tab = _section(d);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final key = ValueKey(_field(d));
      Element? match;
      void find(Element e) {
        if (match != null) return;
        if (e.widget.key == key) {
          match = e;
          return;
        }
        e.visitChildren(find);
      }

      _propertiesKey.currentContext?.visitChildElements(find);
      if (match != null) {
        Scrollable.ensureVisible(
          match!,
          alignment: .35,
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 160,
          ),
        );
      }
    });
  }

  void _showIssues() {
    setState(() => _pane = 'preview');
    notice(context, context.tr('editor.fix'));
  }

  Future<void> _print() => _run(
    'editor.fileFail',
    () => exportCardPrint(context, pack, draft, description, files),
  );

  // Keep the catalogue out of per-frame camera and typing updates.
  CardLibrary _cardList() {
    final previous = _library;
    if (previous != null &&
        identical(previous.pack, pack) &&
        previous.id == _bench.source &&
        previous.faction == _faction) {
      return previous;
    }
    return _library = CardLibrary(
      pack: pack,
      id: _bench.source,
      select: _select,
      create: _create,
      fromTemplate: _fromTemplate,
      faction: _faction,
      filter: _filter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final issues = _bench.diagnostics;
    final small = MediaQuery.sizeOf(context).width < 600;
    final canUndo = _bench.canUndo;
    final canRedo = _bench.canRedo;
    final tools = <String, (IconData, VoidCallback)>{
      if (small) ...{
        if (canUndo) 'undo': (Icons.undo, () => setState(_bench.undo)),
        if (canRedo) 'redo': (Icons.redo, () => setState(_bench.redo)),
      },
      if (draft.card.kind != CardKind.headquarters)
        'duplicate': (Icons.copy_all_rounded, _copy),
      'print': (Icons.image_outlined, _print),
      'share': (Icons.share_outlined, () => _share(false)),
      'shareFile': (Icons.save_alt_outlined, () => _share(true)),
      'importCard': (Icons.content_paste_rounded, () => _importCard(false)),
      'openCardFile': (Icons.file_open_outlined, () => _importCard(true)),
      'exportPack': (Icons.archive_outlined, _exportPack),
      if (_bench.source != null && draft.card.kind != CardKind.headquarters)
        'deleteCard': (Icons.delete_outline, _delete),
    };

    return PopScope(
      canPop: !_busy && !_bench.dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (!popped && !_busy && await _allowDiscard() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          FieldPage(
            title:
                (small
                    ? context.tr('mod.cards')
                    : '${pack.name(pack.id)}  ·  ${context.tr('mod.cards')}') +
                (_bench.dirty ? ' *' : ''),
            subtitle: wide ? 'CARDS' : null,
            actions: [
              if (!small) ...[
                IconButton(
                  key: const ValueKey('undo'),
                  tooltip: context.tr('editor.undo'),
                  onPressed: canUndo ? () => setState(_bench.undo) : null,
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  key: const ValueKey('redo'),
                  tooltip: context.tr('editor.redo'),
                  onPressed: canRedo ? () => setState(_bench.redo) : null,
                  icon: const Icon(Icons.redo),
                ),
              ],
              PopupMenuButton<String>(
                key: const ValueKey('workshop-menu'),
                tooltip: context.tr('editor.menu'),
                icon: const Icon(Icons.more_horiz),
                onSelected: (v) => tools[v]!.$2(),
                itemBuilder: (c) => [
                  for (final e in tools.entries)
                    PopupMenuItem(
                      value: e.key,
                      key: ValueKey('menu-${e.key}'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            e.value.$1,
                            size: 20,
                            color: e.key == 'deleteCard'
                                ? Tone.red
                                : Tone.secondary,
                          ),
                          const SizedBox(width: 13),
                          Text(context.tr('editor.${e.key}')),
                        ],
                      ),
                    ),
                ],
              ),
              if (!small) ...[
                OutlinedButton.icon(
                  key: const ValueKey('sandbox'),
                  onPressed: _trial,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(context.tr('sandbox')),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  key: const ValueKey('save-card'),
                  onPressed: _save,
                  child: Text(context.tr('editor.save')),
                ),
              ],
            ],
            body: LayoutBuilder(
              builder: (context, c) {
                if (wide) {
                  return Row(
                    children: [
                      SizedBox(
                        width: (c.maxWidth * .204).clamp(222.0, 288.0),
                        child: _cardList(),
                      ),
                      Expanded(child: _preview(issues)),
                      SizedBox(
                        width: (c.maxWidth * .36).clamp(398.0, 590.0),
                        child: _properties(issues),
                      ),
                    ],
                  );
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
                      child: ChoiceStrip<String>(
                        values: const ['list', 'preview', 'edit'],
                        selected: _pane,
                        label: (v) => context.tr('editor.$v'),
                        icon: (v) => switch (v) {
                          'list' => Icons.list,
                          'preview' => Icons.crop_rounded,
                          _ => Icons.edit_outlined,
                        },
                        onChanged: (v) => setState(() => _pane = v),
                      ),
                    ),
                    Expanded(
                      child: switch (_pane) {
                        'list' => _cardList(),
                        'preview' => _preview(issues),
                        _ => _properties(issues),
                      },
                    ),
                    if (small)
                      ColoredBox(
                        color: Tone.panel,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const ValueKey('sandbox'),
                                  onPressed: _trial,
                                  icon: const Icon(Icons.play_arrow),
                                  label: FittedBox(
                                    child: Text(context.tr('sandbox')),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton(
                                  key: const ValueKey('save-card'),
                                  onPressed: _save,
                                  child: Text(context.tr('save')),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          if (_busy && ModalRoute.isCurrentOf(context) == true) ...[
            const ModalBarrier(color: Color(0x95071113), dismissible: false),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }

  Widget _preview(List<Diagnostic> issues) => LayoutBuilder(
    builder: (context, c) {
      final width = math.min(
        c.maxWidth - 40,
        math.min(320.0, math.max(172.0, (c.maxHeight - 239) * .70)),
      );
      return Center(
        child: SingleChildScrollView(
          key: const PageStorageKey('preview-column'),
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _bench.dirty
                      ? context.tr('editor.dirty')
                      : pack.name(pack.id),
                  textAlign: TextAlign.center,
                  style: heading(
                    13,
                    color: _bench.dirty ? Tone.gold : Tone.secondary,
                  ),
                ),
                const SizedBox(height: 16),
                CardPreview(
                  maxWidth: width,
                  pack: pack,
                  draft: draft,
                  description: description,
                  onCamera: (look) => _update(draft.copyWith(look: look)),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    if (draft.image != null ||
                        pack.files.containsKey('assets/art/${draft.look.art}'))
                      Text(
                        context.tr('editor.pan'),
                        style: const TextStyle(
                          color: Tone.secondary,
                          fontSize: 12,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    OutlinedButton.icon(
                      key: const ValueKey('export-print'),
                      onPressed: _print,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(context.tr('editor.print')),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13.5, height: 1.52),
                  ),
                ],
                const SizedBox(height: 17),
                Diagnostics(data: issues, current: _bench.id, onJump: _jump),
                if (!wide) ...[const SizedBox(height: 22), _art()],
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _art() => ArtControls(
    draft: draft,
    pack: pack,
    onChanged: _update,
    pick: _pickArt,
    templates: () => _run(
      'editor.fileFail',
      () => showArtTemplates(context, pack, draft, files),
    ),
  );

  Widget _properties(List<Diagnostic> issues) {
    final tab = _tab;
    return Material(
      color: const Color(0xf01a2d2e),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 3),
            child: ChoiceStrip<String>(
              values: const ['basic', 'effects', 'design'],
              selected: tab,
              label: (v) {
                final label = context.tr(
                  v == 'basic'
                      ? 'ui.content'
                      : v == 'effects'
                      ? 'ui.effects'
                      : 'ui.art',
                );
                return '$label · ${issues.where((d) => _section(d) == v).length}';
              },
              onChanged: (v) => setState(() => _tab = v),
            ),
          ),
          if (!wide && issues.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _pane = 'preview'),
              icon: const Icon(Icons.warning_amber_rounded, size: 17),
              label: Text(
                context.tr('lint.${issues.first.code}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              key: PageStorageKey('${_bench.source}-$tab'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 17, 16, 27),
              child: KeyedSubtree(
                key: _propertiesKey,
                child: switch (tab) {
                  'basic' => CardProperties(
                    draft: draft,
                    locked: _bench.source != null,
                    pack: pack,
                    description: description,
                    onChanged: _update,
                  ),
                  'effects' => Abilities(
                    onLab: _lab,
                    draft: draft,
                    pack: pack,
                    onChanged: _update,
                  ),
                  _ => _art(),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
