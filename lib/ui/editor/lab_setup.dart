part of 'rule_lab.dart';

Future<TrialSetup?> _editSetup(
  BuildContext context,
  KPack pack,
  String id,
  MatchState table,
  TrialSetup saved,
) {
  var ally = saved.support, enemy = saved.enemy, response = saved.sparringCard;
  var empty = saved.empty, front = saved.front;
  var hp = table.piece(1)!.health, theirHp = table.piece(2)!.health;
  var credits = table.a.credits, capacity = table.a.capacity;
  var theirs = table.b.credits, slots = table.b.capacity;
  var copies = saved.copies, losses = saved.casualties;
  var theirLosses = saved.theirCasualties;
  final marks = {...saved.marks};
  final theirMarks = {...saved.theirMarks};
  final tested = pack.rules[id];
  var seed = saved.seed;
  final units = pack.rules.cards.values.where((c) => c.kind.isUnit);
  return showDialog<TrialSetup>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) {
        Widget stat(
          String field,
          String label,
          int value,
          ValueChanged<int> set, {
          int min = 0,
          int max = 999,
        }) => StatField(
          id: 'lab-$field',
          label: label,
          value: value,
          onChanged: (v) => update(() => set(v.clamp(min, max))),
        );
        Widget pair(Widget l, Widget r) => LayoutBuilder(
          builder: (_, box) => box.maxWidth < 263
              ? Column(children: [l, gutter, r])
              : Row(
                  children: [
                    Expanded(child: l),
                    const SizedBox(width: 8),
                    Expanded(child: r),
                  ],
                ),
        );
        Widget pick(
          String key,
          String? selected,
          Iterable<CardDef> options,
          ValueChanged<String?> change,
        ) => ProgramField(
          id: 'lab-$key',
          label: c.tr('lab.$key'),
          value: selected == null ? c.tr('lab.default') : pack.name(selected),
          icon: Icons.search,
          onTap: () async {
            final choice = await pickConversionResult(
              c,
              pack,
              options,
              selected,
            );
            if (choice != null && c.mounted) update(() => change(choice));
          },
          onClear: selected == null ? null : () => update(() => change(null)),
        );
        final keys = <String>{
          ...trialMarks(tested, rules: pack.rules),
          for (final choice in [ally, enemy, response].whereType<String>())
            ...trialMarks(pack.rules[choice], rules: pack.rules),
        };
        return BlockDialog(
          title: c.tr('lab.setup'),
          applyId: 'lab-apply',
          fields: [
            Text(
              c.tr('lab.setupHint'),
              style: const TextStyle(fontSize: 13, color: Tone.secondary),
            ),
            PickField<Side?>(
              id: 'lab-front',
              label: c.tr('lab.front'),
              options: const [null, Side.a, Side.b],
              value: front,
              name: (v) => c.tr(
                v == null
                    ? 'side.free'
                    : v == Side.a
                    ? 'side.ally'
                    : 'side.enemy',
              ),
              onChanged: (v) => update(() => front = v),
            ),
            CheckboxListTile(
              key: const ValueKey('lab-empty'),
              title: Text(c.tr('lab.empty')),
              value: empty,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => update(() => empty = v!),
            ),
            if (units.isNotEmpty) ...[
              pick('friendly', ally, units, (v) => ally = v),
              pick('enemy', enemy, units, (v) => enemy = v),
            ],
            if (pack.rules.cards.values.any(
              (card) => card.kind != CardKind.headquarters,
            ))
              pick(
                'spar',
                response,
                pack.rules.cards.values.where(
                  (card) => card.kind != CardKind.headquarters,
                ),
                (v) => response = v,
              ),
            Text(c.tr('side.ally'), style: heading(15, color: Tone.mint)),
            pair(
              stat(
                'credits',
                c.tr('lab.credits'),
                credits,
                (v) => credits = v,
                max: creditLimit,
              ),
              stat(
                'capacity',
                c.tr('lab.capacity'),
                capacity,
                (v) => capacity = v,
                max: creditLimit,
              ),
            ),
            pair(
              stat('hp', c.tr('lab.hp'), hp, (v) => hp = v, min: 1),
              stat('lost', c.tr('lab.lost'), losses, (v) => losses = v),
            ),
            if (tested.kind != CardKind.headquarters)
              stat(
                'copies',
                c.tr('lab.copies'),
                copies,
                (v) => copies = v,
                min: 1,
                max: 4,
              ),
            for (final key in keys)
              stat(
                'mark-$key',
                '${c.tr('lab.marks')} · $key',
                marks[key] ?? 0,
                (v) => marks[key] = v,
              ),
            Text(c.tr('side.enemy'), style: heading(15, color: Tone.red)),
            pair(
              stat(
                'their-credits',
                c.tr('lab.credits'),
                theirs,
                (v) => theirs = v,
                max: creditLimit,
              ),
              stat(
                'their-capacity',
                c.tr('lab.capacity'),
                slots,
                (v) => slots = v,
                max: creditLimit,
              ),
            ),
            pair(
              stat(
                'their-hp',
                c.tr('lab.hp'),
                theirHp,
                (v) => theirHp = v,
                min: 1,
              ),
              stat(
                'their-lost',
                c.tr('lab.lost'),
                theirLosses,
                (v) => theirLosses = v,
              ),
            ),
            for (final key in keys)
              stat(
                'their-mark-$key',
                '${c.tr('lab.marks')} · $key',
                theirMarks[key] ?? 0,
                (v) => theirMarks[key] = v,
              ),
            TextFormField(
              key: const ValueKey('lab-seed'),
              initialValue: '$seed',
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: c.tr('lab.seed'),
                helperText: c.tr('lab.seedHint'),
                helperMaxLines: 3,
              ),
              maxLength: 9,
              onChanged: (v) => update(() => seed = int.tryParse(v) ?? 0),
            ),
            TextButton.icon(
              key: const ValueKey('lab-defaults'),
              icon: const Icon(Icons.restore),
              onPressed: () => Navigator.pop(c, const TrialSetup()),
              label: Text(c.tr('lab.defaults')),
            ),
          ],
          onApply: seed < 1
              ? null
              : () => Navigator.pop(
                  c,
                  TrialSetup(
                    front: front,
                    empty: empty,
                    support: ally,
                    enemy: enemy,
                    sparringCard: response,
                    hp: hp,
                    theirHp: theirHp,
                    credits: credits,
                    capacity: capacity,
                    theirCredits: theirs,
                    theirCapacity: slots,
                    copies: copies,
                    casualties: losses,
                    theirCasualties: theirLosses,
                    theirMarks: {
                      for (final key in keys) key: theirMarks[key] ?? 0,
                    },
                    seed: seed,
                    marks: {for (final key in keys) key: marks[key] ?? 0},
                  ),
                ),
        );
      },
    ),
  );
}
