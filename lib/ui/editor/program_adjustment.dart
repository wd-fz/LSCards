part of 'program_fields.dart';

class AdjustmentField extends StatelessWidget {
  const AdjustmentField({
    super.key,
    required this.pack,
    required this.value,
    required this.changed,
    this.board = false,
    this.required = false,
  });
  final KPack pack;
  final Adjustment? value;
  final ValueChanged<Adjustment?> changed;
  final bool board, required;
  @override
  Widget build(BuildContext context) => ProgramField(
    id: 'adjust',
    label: context.tr(board ? 'program.adjustField' : 'program.adjust'),
    icon: Icons.tune,
    value: value == null
        ? null
        : RuleText(context.tr, pack.name).adjustment(value!),
    onClear: required ? null : () => changed(null),
    onTap: () async {
      final next = await showDialog<Adjustment>(
        context: context,
        builder: (_) => _AdjustDialog(this),
      );
      if (next != null && context.mounted) changed(next);
    },
  );
}

class _AdjustDialog extends StatefulWidget {
  const _AdjustDialog(this.field);
  final AdjustmentField field;
  @override
  State<_AdjustDialog> createState() => _AdjustState();
}

class _AdjustState extends State<_AdjustDialog> {
  late final data = {...?widget.field.value?.toJson()};
  late bool absolute = widget.field.value?.absolute ?? false;
  void put(String key, Object? v) => setState(() {
    if (v == null) {
      data.remove(key);
    } else {
      data[key] = v;
    }
  });

  Widget stat(String id, String label) {
    final active = data[id] != null;
    final name = context.tr(label);
    return Row(
      children: [
        Expanded(
          child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            key: ValueKey('adjust-$id-enable'),
            value: active,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text(name),
            onChanged: (v) => put(id, v == true ? 1 : null),
          ),
        ),
        if (active)
          Expanded(
            child: StatField(
              id: 'adjust-$id',
              label: context.tr(absolute ? 'editor.value' : 'editor.delta'),
              value: data[id] as int,
              signed: !absolute,
              onChanged: (v) => put(id, v),
            ),
          ),
      ],
    );
  }

  Widget trait(String key, Trait? value) => PickField<Trait?>(
    id: 'adjust-$key',
    label: context.tr(key == 'grant' ? 'program.grant' : 'program.second'),
    options: [
      null,
      ...Trait.values.where(
        (t) =>
            t != Trait.resistance &&
            t != Trait.captured &&
            t != Trait.cooperation,
      ),
    ],
    value: value,
    name: (v) => context.tr(v == null ? 'editor.optional' : 'trait.${v.name}'),
    onChanged: (v) => put(key, v?.name),
  );

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final mod = Adjustment.fromJson({...data, 'absolute': absolute});
    final valid =
        data.keys.any((k) => k != 'absolute') &&
        data.values.whereType<int>().every(
          (n) => n.abs() <= 99 && (!absolute || n >= 0),
        ) &&
        (!absolute || mod.health != 0) &&
        (mod.grant == null || mod.grant != mod.second);
    return BlockDialog(
      title: context.tr(field.board ? 'program.adjustField' : 'program.adjust'),
      applyId: 'adjust-apply',
      width: 540,
      summary: RuleText(context.tr, field.pack.name).adjustment(mod),
      onApply: valid ? () => Navigator.pop(context, mod) : null,
      fields: [
        PickField<bool>(
          id: 'adjust-mode',
          label: context.tr('program.mode'),
          options: const [false, true],
          value: absolute,
          name: (v) => context.tr(v ? 'program.absolute' : 'program.relative'),
          onChanged: (v) => setState(() {
            absolute = v;
            if (v) {
              for (final k in data.keys.toList()) {
                final n = data[k];
                if (n is int && n < 0) data[k] = n.abs();
              }
            }
          }),
        ),
        Column(
          children: [
            stat('cost', 'editor.cost'),
            stat('operation', 'editor.operation'),
            stat('attack', 'editor.attack'),
            stat('health', 'editor.health'),
            if (!field.board) stat('resistance', 'program.resistance'),
          ],
        ),
        if (!field.board)
          Pair(trait('grant', mod.grant), trait('second', mod.second)),
        Note(context.tr('program.adjustHint')),
        if (!valid && data.isNotEmpty)
          Text(
            context.tr('lint.program.copy'),
            style: const TextStyle(color: Tone.red),
          ),
      ],
    );
  }
}
