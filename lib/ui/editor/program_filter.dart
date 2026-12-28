part of 'program_fields.dart';

class FilterField extends StatelessWidget {
  const FilterField({
    super.key,
    required this.id,
    required this.pack,
    required this.value,
    required this.changed,
    this.board = false,
    this.self = false,
    this.label,
    this.compact = false,
  });
  final KPack pack;
  final String id;
  final String? label;
  final CardFilter? value;
  final ValueChanged<CardFilter?> changed;
  final bool board, self, compact;

  @override
  Widget build(BuildContext context) => ProgramField(
    id: id,
    label: label ?? context.tr('program.filter'),
    icon: Icons.filter_list,
    value: value == null ? null : RuleText(context.tr, pack.name).filter(value),
    onClear: () => changed(null),
    onTap: () async {
      final next = await showDialog<CardFilter>(
        context: context,
        builder: (_) => _FilterDialog(this),
      );
      if (next != null && context.mounted) {
        changed(next.toJson().isEmpty ? null : next);
      }
    },
  );
}

class _FilterDialog extends StatefulWidget {
  const _FilterDialog(this.field);
  final FilterField field;
  @override
  State<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<_FilterDialog> {
  late final Json data = {...?widget.field.value?.toJson()};
  void update(String id, Object? v) => setState(() {
    if (v == null || v == false || v == '') {
      data.remove(id);
    } else {
      data[id] = v;
    }
  });

  PickField<T?> option<T extends Enum>(
    String id,
    String label,
    String locale,
    Iterable<T> items,
    T? value,
  ) => PickField<T?>(
    id: 'filter-$id',
    label: context.tr(label),
    options: [null, ...items],
    value: value,
    name: (v) =>
        context.tr(v == null ? 'editor.optional' : '$locale.${v.name}'),
    onChanged: (v) => update(id, v?.name),
  );

  Widget threshold(String id) => PickField<int?>(
    id: 'filter-$id',
    label: context.tr('program.$id'),
    options: [null, ...List.generate(100, (i) => i)],
    value: data[id] as int?,
    name: (n) => n == null ? context.tr('editor.optional') : '$n',
    onChanged: (v) => update(id, v),
  );

  Widget flag(String id) => CheckboxListTile(
    key: ValueKey('filter-$id'),
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(context.tr('program.$id')),
    value: data[id] == true,
    onChanged: (v) => update(id, v),
  );

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final pack = field.pack;
    final f = CardFilter.fromJson(data);
    final compact = field.compact;
    final nations = [...pack.rules.factions.keys, CardDef.neutralFaction];
    final valid =
        (f.minHealth ?? 0) <= (f.maxHealth ?? 99) &&
        (f.minOperation ?? 0) <= (f.maxOperation ?? 99) &&
        (f.minTraits ?? 0) <= (f.maxTraits ?? 99) &&
        (f.minAttack ?? 0) <= (f.maxAttack ?? 99) &&
        (f.minCost ?? 0) <= (f.maxCost ?? 99) &&
        (f.trait == null || f.trait != f.without) &&
        (f.skill == null || CardLinter.validLabel(f.skill!)) &&
        (!f.external || CardLinter.identifier.hasMatch(f.id ?? '')) &&
        !(f.kind != null &&
            (f.family == Family.air && !f.kind!.isAir ||
                f.family == Family.land && (!f.kind!.isUnit || f.kind!.isAir) ||
                f.family == Family.unit && !f.kind!.isUnit ||
                f.family == Family.nonCounter && f.kind == CardKind.counter));
    final criteria = RuleText(
      context.tr,
      pack.name,
    ).filter(f, fallback: context.tr('editor.optional'));
    return BlockDialog(
      title: context.tr('program.filter'),
      applyId: 'filter-apply',
      width: 540,
      summary: criteria,
      onApply: valid ? () => Navigator.pop(context, f) : null,
      fields: [
        Pair(
          option('family', 'program.family', 'family', Family.values, f.family),
          option('rarity', 'program.rarity', 'rarity', Rarity.values, f.rarity),
        ),
        if (!compact || f.kind != null || f.trait != null)
          Pair(
            option(
              'kind',
              'editor.kind',
              'kind',
              CardKind.values.where(
                (k) => !field.board || k.isUnit || k == CardKind.headquarters,
              ),
              f.kind,
            ),
            option('trait', 'program.hasTrait', 'trait', Trait.values, f.trait),
          ),
        Pair(
          option(
            'without',
            'program.without',
            'trait',
            Trait.values,
            f.without,
          ),
          PickField<String?>(
            id: 'filter-nation',
            label: context.tr('program.nation'),
            value: f.nation,
            options: [null, ...nations],
            name: (n) =>
                n == null ? context.tr('editor.optional') : pack.name(n),
            onChanged: (n) => update('nation', n),
          ),
        ),
        if (field.board && (!compact || f.lane != null))
          option('lane', 'editor.lane', 'lane', Lane.values, f.lane),
        if (field.self) Wrap(children: [flag('other'), flag('sameName')]),
        if (!compact || f.maxAttack != null)
          Pair(threshold('minAttack'), threshold('maxAttack'))
        else
          threshold('minAttack'),
        Pair(threshold('minHealth'), threshold('maxHealth')),
        if (field.board || f.minPrintedHealth != null)
          threshold('minPrintedHealth'),
        Pair(threshold('minCost'), threshold('maxCost')),
        Pair(threshold('minOperation'), threshold('maxOperation')),
        Pair(threshold('minTraits'), threshold('maxTraits')),
        RuleNameField(
          pack: pack,
          kind: RuleName.skill,
          id: 'filter-skill',
          value: f.skill ?? '',

          label: context.tr('program.skill'),
          onChanged: (v) => update('skill', v),
        ),
        if (!f.external)
          ProgramField(
            id: 'filter-card',
            value: f.id == null ? null : pack.name(f.id!),
            label: context.tr('program.specific'),
            icon: Icons.style_outlined,
            onTap: () async {
              final pick = await pickConversionResult(
                context,
                pack,
                pack.rules.cards.values.where(
                  (c) =>
                      !field.board ||
                      c.kind.isUnit ||
                      c.kind == CardKind.headquarters,
                ),
                f.id,
              );
              if (mounted && pick != null) update('id', pick);
            },
            onClear: () => update('id', null),
          ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          key: const ValueKey('filter-external'),
          title: Text(context.tr('program.external')),
          value: f.external,
          onChanged: (v) {
            update('external', v);
            if (v == false) update('id', null);
          },
        ),
        if (f.external)
          BoundText(
            id: 'filter-external-id',
            value: f.id ?? '',
            maxLength: 64,
            label: context.tr('program.externalId'),
            onChanged: (v) => update('id', v.trim()),
          ),
        if (!valid)
          Text(
            context.tr('lint.program.filter'),
            style: const TextStyle(color: Tone.red),
          ),
        Note(context.tr('program.filterHint')),
      ],
    );
  }
}
