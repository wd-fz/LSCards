import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/workshop_files.dart';
import '../cards/art.dart';
import '../cards/faction_mark.dart';
import 'preview.dart';
import '../setup.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

Future<KPack?> modForm(
  BuildContext context,
  KPack base, {
  KPack? original,
  bool duplicate = false,
  bool direct = false,
}) => showDialog<KPack>(
  context: context,
  builder: (_) => _ModForm(
    base: base,
    original: original,
    duplicate: duplicate,
    direct: direct,
  ),
);

Future<KPack?> factionForm(
  BuildContext context,
  KPack base,
  KPack pack, {
  Faction? faction,
  bool direct = false,
}) => showDialog<KPack>(
  context: context,
  builder: (_) => _ModForm(
    base: base,
    original: pack,
    editingFaction: true,
    direct: direct,
    faction: faction,
  ),
);

const _swatches = [
  0x65dec2,
  0xeeb561,
  0x86cffa,
  0xec856a,
  0xb1da89,
  0xe49dc0,
  0xdab8ff,
  0xf0dbac,
];

/// Dialog edits an independent snapshot. A cancelled form does not allocate
/// a storage slot, switch the active pack, or change a live card draft.
class _ModForm extends ConsumerStatefulWidget {
  const _ModForm({
    required this.base,
    this.original,
    this.duplicate = false,
    this.editingFaction = false,
    this.direct = false,
    this.faction,
  });
  final KPack base;
  final KPack? original;
  final bool duplicate, editingFaction, direct;
  final Faction? faction;
  @override
  ConsumerState<_ModForm> createState() => _ModFormState();
}

class _ModFormState extends ConsumerState<_ModForm> {
  Uint8List? _icon;
  bool _iconEdited = false, _loading = false;
  Future<void> _pickIcon() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await ref
          .read(workshopFilesProvider)
          .pick(WorkshopFile.artwork);
      if (raw == null || !mounted) return;
      final png = await encodeFactionIcon(raw);
      if (mounted) {
        setState(() {
          _icon = png;
          _iconEdited = true;
        });
      }
    } on Exception {
      if (mounted) setState(() => _error = 'editor.imageBad');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  late String _id, _title, _version, _author, _summary;
  late String _nationId, _nation, _hq, _theme, _template;
  late int _color;
  bool _ally = false, _kit = true, _initialize = true, _extra = false;
  String _origin = 'fresh';
  String? _error;
  bool get _adding => widget.editingFaction && widget.faction == null;
  bool get _edit =>
      widget.original != null && !widget.duplicate && !widget.editingFaction;
  bool get _new => widget.original == null;
  bool get _showNation => widget.editingFaction || (_new && _origin == 'fresh');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialize) return;
    _initialize = false;
    _kit = !widget.direct;
    if (widget.faction != null) {
      _icon = widget.original!.factionIcon(widget.faction!.id);
    }
    final profile = widget.original == null
        ? null
        : ModProfile.read(widget.original!);
    _id = _edit
        ? profile!.id
        : 'mod.${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    final copyTitle = context.tr('mod.copyTitle', profile?.title ?? '');
    _title = widget.duplicate
        ? String.fromCharCodes(copyTitle.runes.take(32))
        : profile?.title ?? '';
    _version = profile?.version ?? '1.0';
    _author = profile?.author ?? '';
    _summary = profile?.summary ?? '';
    final nation = widget.faction == null
        ? null
        : FactionProfile.read(widget.original!, widget.faction!);
    _nationId = nation?.id ?? widget.original?.nextFactionId ?? 'faction';
    _nation = nation?.title ?? (_new ? context.tr('mod.firstName') : '');
    _theme = nation?.theme ?? '';
    _hq = nation?.headquarters ?? context.tr('mod.firstHq');
    _ally = nation?.allyOnly ?? false;
    final index = widget.original?.rules.factions.length ?? 0;
    _color = nation?.color ?? _swatches[index % _swatches.length];
    final nations = widget.base.rules.mainFactions;
    _template = nations.elementAt(index % nations.length).id;
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    try {
      final mod = ModProfile(
        id: _id.trim(),
        title: widget.direct && _new ? _nation.trim() : _title.trim(),
        author: _author.trim(),
        version: _version.trim(),
        summary: _summary.trim(),
      );
      final nation = FactionProfile(
        id: _nationId.trim(),
        title: _nation.trim(),
        color: _color,
        headquarters: _ally ? null : _hq.trim(),
        theme: _theme.trim(),
      );

      if (_showNation) {
        if (_nation.trim().isEmpty) {
          setState(() => _error = 'mod.needNation');
          return;
        }
        if (!_ally && _hq.trim().isEmpty) {
          setState(() => _error = 'mod.needHq');
          return;
        }
        nation.validate();
      }
      if (!widget.editingFaction) mod.validate();
      final original = widget.original;
      final reserved = widget.base.occupiedIds;
      if ((_new && reserved.contains(mod.id)) ||
          ((_new || _adding) &&
              _showNation &&
              (reserved.contains(nation.id) ||
                  reserved.contains('${nation.id}.hq')))) {
        throw ModIssue.stockConflict;
      }
      final next = widget.editingFaction
          ? _adding
                ? original!.addFaction(
                    nation,
                    source: widget.base,
                    template: _template,
                    starter: _kit,
                  )
                : original!.editFaction(nation)
          : _showNation
          ? widget.base.newMod(mod, nation, template: _template, starter: _kit)
          : (original ?? widget.base).withProfile(mod);
      Navigator.pop(
        context,
        _showNation && _iconEdited
            ? next.withFactionIcon(nation.id, _icon)
            : next,
      );
    } on ModIssue catch (e) {
      setState(() => _error = 'mod.issue.${e.name}');
    } on FormatException {
      setState(() => _error = 'editor.packBad');
    }
  }

  Widget _text(
    String id,
    String value,
    ValueChanged<String> change, {
    int max = 36,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: BoundText(
      key: ValueKey('field-$id'),
      id: 'mod-$id',
      label: context.tr('mod.$id'),
      maxLength: max,
      lines: lines,
      value: value,
      onChanged: change,
    ),
  );

  List<Widget> _identity() => [
    _text('name', _title, (s) => _title = s),
    if (_new) ...[
      ChoiceStrip<String>(
        values: const ['fresh', 'expanded'],
        selected: _origin,
        label: (s) => context.tr('mod.$s'),
        icon: (s) => s == 'fresh' ? Icons.flag_outlined : Icons.layers_outlined,
        onChanged: (s) => setState(() {
          _origin = s;
          _error = null;
        }),
      ),
      const SizedBox(height: 8),
      Note(context.tr(_showNation ? 'mod.freshHint' : 'mod.expandHint')),
      gutter,
    ],
    if (_edit || widget.duplicate)
      _text('author', _author, (s) => _author = s, max: 48),
  ];

  List<Widget> _nationFields() {
    final modify = widget.faction != null;
    final source = modify ? widget.original! : widget.base;
    final sample = modify ? _nationId : _template;
    final colors = [if (!_swatches.contains(_color)) _color, ..._swatches];
    return [
      if (_adding) ...[
        ChoiceStrip<String>(
          values: const ['main', 'ally'],
          selected: _ally ? 'ally' : 'main',
          label: (s) => context.tr('mod.$s'),
          icon: (s) =>
              s == 'main' ? Icons.fort_outlined : Icons.shield_outlined,
          onChanged: (s) => setState(() {
            _ally = s == 'ally';
            _error = null;
          }),
        ),
        const SizedBox(height: 9),
      ],
      if (widget.editingFaction) ...[
        Note(context.tr(_ally ? 'mod.allyHint' : 'mod.mainHint')),
        gutter,
      ],
      Row(
        children: [
          FactionMark(
            pack: source,
            faction: _nationId,
            size: 52,
            draft: _icon,
            editing: true,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('mod.icon'), style: heading(14)),
                Text(
                  context.tr('mod.iconHint'),
                  style: const TextStyle(color: Tone.secondary, fontSize: 12),
                ),
              ],
            ),
          ),
          if (_icon != null)
            IconButton(
              key: const ValueKey('mod-icon-reset'),
              tooltip: context.tr('mod.iconReset'),
              onPressed: _loading
                  ? null
                  : () => setState(() {
                      _icon = null;
                      _iconEdited = true;
                      _error = null;
                    }),
              icon: const Icon(Icons.restore),
            ),
          IconButton.filledTonal(
            key: const ValueKey('mod-icon-pick'),
            tooltip: context.tr('mod.iconPick'),
            onPressed: _loading ? null : _pickIcon,
            icon: _loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add_photo_alternate_outlined),
          ),
        ],
      ),
      gutter,
      _text('nation', _nation, (s) => _nation = s),
      if (!_ally) _text('hq', _hq, (s) => _hq = s),
      if (!modify && !widget.direct) ...[
        Row(
          children: [
            ClipRRect(
              borderRadius: corners,
              child: SizedBox(
                width: 80,
                height: 56,
                child: CardArt(
                  bytes: source.artwork(sample),
                  look: source.style(sample),
                  kind: CardKind.headquarters,
                  tint: Color(0xff000000 | _color),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PickField<String>(
                id: 'mod-template',
                label: context.tr('mod.template'),
                options: source.rules.mainFactions.map((f) => f.id).toList(),
                name: source.name,
                value: _template,
                onChanged: (id) => setState(() => _template = id),
              ),
            ),
          ],
        ),
        SwitchListTile(
          key: const ValueKey('mod-kit'),
          contentPadding: EdgeInsets.zero,
          value: _kit,
          onChanged: (value) => setState(() => _kit = value),
          title: Text(context.tr('mod.kit', starterCount), style: heading(14)),
          subtitle: Text(
            context.tr(
              _kit ? (_ally ? 'mod.kitAlly' : 'mod.kitMain') : 'mod.kitOff',
            ),
            style: const TextStyle(color: Tone.secondary, fontSize: 12),
          ),
        ),
      ],
      Text(context.tr('mod.color'), style: heading(13, color: Tone.secondary)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final (i, color) in colors.indexed)
            Semantics(
              label: context.tr('mod.swatch', i + 1),
              selected: color == _color,
              button: true,
              child: InkResponse(
                key: ValueKey('mod-color-$i'),
                onTap: () => setState(() => _color = color),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xff000000 | color),
                    ),
                    child: SizedBox.square(
                      dimension: 28,
                      child: color == _color
                          ? const Icon(Icons.check, size: 20, color: Tone.deep)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      if (widget.editingFaction) ...[
        gutter,
        _text('theme', _theme, (s) => _theme = s, max: 80),
      ],
    ];
  }

  List<Widget> _more() => [
    if (!widget.editingFaction) ...[
      if (_new) _text('author', _author, (s) => _author = s, max: 48),
      _text('version', _version, (s) => _version = s, max: 24),
      _text('summary', _summary, (s) => _summary = s, max: 240, lines: 4),
      if (!_edit)
        _text('identifier', _id, (s) => _id = s, max: 64)
      else
        SelectableText(_id, style: const TextStyle(color: Tone.secondary)),
    ],
    if (_showNation) ...[
      if (_new) _text('theme', _theme, (s) => _theme = s, max: 80),
      if (widget.faction == null)
        _text('nationId', _nationId, (s) => _nationId = s, max: 64)
      else
        SelectableText(
          _nationId,
          style: const TextStyle(color: Tone.secondary),
        ),
    ],
    if (!_edit && widget.faction == null) Note(context.tr('editor.validId')),
  ];

  @override
  Widget build(BuildContext context) {
    final title = widget.direct
        ? 'quickFaction'
        : widget.editingFaction
        ? (_adding ? 'addFaction' : 'editFaction')
        : _edit
        ? 'edit'
        : widget.duplicate
        ? 'duplicate'
        : 'create';
    final short = MediaQuery.sizeOf(context).height < 500;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: short ? 5 : 20,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 496),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                short ? 10 : 19,
                16,
                short ? 7 : 14,
              ),
              child: Text(
                context.tr('mod.$title'),
                style: heading(short ? 17 : 21),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                key: const ValueKey('mod-form-scroll'),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!widget.editingFaction && !widget.direct)
                      ..._identity(),
                    if (_showNation) ..._nationFields(),
                    if (_edit)
                      ..._more()
                    else if (!widget.direct) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const ValueKey('mod-more'),
                          onPressed: () => setState(() => _extra = !_extra),
                          icon: Icon(
                            _extra ? Icons.expand_less : Icons.expand_more,
                          ),
                          label: Text(context.tr('mod.extra')),
                        ),
                      ),
                      if (_extra) ..._more(),
                    ],
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 5,
                ),
                child: Text(
                  context.tr(_error!),
                  style: const TextStyle(color: Tone.red, fontSize: 13),
                ),
              ),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: short ? 4 : 11,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('cancel')),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    key: const ValueKey('mod-submit'),
                    onPressed: _loading ? null : _submit,
                    child: Text(
                      context.tr(
                        widget.direct || _edit || widget.faction != null
                            ? 'save'
                            : _adding
                            ? 'mod.addFaction'
                            : 'mod.createNow',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
