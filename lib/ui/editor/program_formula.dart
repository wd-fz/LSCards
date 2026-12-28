part of 'program_fields.dart';

class FormulaField extends StatelessWidget {
  const FormulaField({
    super.key,
    required this.id,
    required this.pack,
    required this.label,
    required this.value,
    required this.changed,
    this.required = false,
    this.initial = Metric.units,
    this.self = true,
    this.previous = true,
    this.target = true,
  });
  final String id, label;
  final KPack pack;
  final Formula? value;
  final ValueChanged<Formula?> changed;
  final bool required, self, previous, target;
  final Metric initial;

  @override
  Widget build(BuildContext context) => ProgramField(
    id: id,
    icon: Icons.functions,
    label: label,
    value: value == null
        ? null
        : RuleText(context.tr, pack.name).formula(value!),
    onClear: required ? null : () => changed(null),
    onTap: () async {
      final result = await showDialog<Formula>(
        context: context,
        builder: (_) => _FormulaDialog(
          value: value ?? Formula(initial),
          pack: pack,
          self: self,
          previous: previous,
          target: target,
        ),
      );
      if (context.mounted && result != null) changed(result);
    },
  );
}

class _FormulaDialog extends StatefulWidget {
  const _FormulaDialog({
    required this.value,
    required this.pack,
    required this.self,
    required this.previous,
    required this.target,
  });
  final Formula value;
  final KPack pack;
  final bool self, previous, target;
  @override
  State<_FormulaDialog> createState() => _FormulaState();
}

class _FormulaState extends State<_FormulaDialog> {
  late Metric metric = widget.value.metric;
  late Allegiance side = widget.value.side;
  late CardFilter? filter = widget.value.where;
  late String key = widget.value.key;
  late int factor = widget.value.factor,
      divisor = widget.value.divisor,
      offset = widget.value.offset,
      cap = widget.value.cap;
  int sample = 4;

  bool get anySide => metric.field || metric == Metric.casualties;
  Formula get current => Formula(
    metric,
    side: metric.usesSide ? side : Allegiance.ally,
    where: metric.filterable ? filter : null,
    key: metric.usesKey ? key.trim() : '',
    factor: factor,
    divisor: divisor,
    offset: offset,
    cap: cap,
  );
  String _section(BuildContext c, Metric m) {
    final name = switch (m) {
      Metric.marks ||
      Metric.selfMark ||
      Metric.previousCount ||
      Metric.eventAmount ||
      Metric.turn => 'rule',
      Metric.deckSize || Metric.discardSize || Metric.handSize => 'pile',
      _ when m.field || m == Metric.attackLead => 'formation',
      _ when m.target => 'target',
      _ when m.self => 'self',
      _ when m.usesSide || m == Metric.sharedCapacity => 'player',
      _ => 'source',
    };
    return c.tr('program.section.$name');
  }

  @override
  Widget build(BuildContext context) {
    final f = current;
    final valid =
        factor != 0 &&
        factor.abs() <= 99 &&
        divisor >= 1 &&
        divisor <= 99 &&
        cap > 0 &&
        cap <= 999;
    final named = !metric.usesKey || CardLinter.validLabel(key.trim());
    final text = RuleText(context.tr, widget.pack.name).formula(f);
    return BlockDialog(
      title: context.tr('program.formula'),
      applyId: 'formula-apply',
      width: 530,
      summary: text,
      onApply: valid && named ? () => Navigator.pop(context, f) : null,
      fields: [
        CatalogField<Metric>(
          id: 'metric',
          label: context.tr('program.source'),
          options: Metric.values,
          value: metric,
          enabled: (m) =>
              (widget.self || !m.self) &&
              (widget.target || !m.target) &&
              (widget.previous || m != Metric.previousCount),
          section: (m) => _section(context, m),
          name: (m) => context.tr('metric.${m.name}'),
          onChanged: (m) => setState(() {
            if (metric.field != m.field) filter = null;
            metric = m;
            if (!anySide && side == Allegiance.any) side = Allegiance.ally;
          }),
        ),
        if (metric.usesSide)
          PickField<Allegiance>(
            id: 'metric-side',
            label: context.tr('editor.side'),
            value: side,
            options: anySide
                ? Allegiance.values
                : const [Allegiance.ally, Allegiance.enemy],
            name: (a) => context.tr('side.${a.name}'),
            onChanged: (s) => setState(() => side = s),
          ),
        if (metric.usesKey)
          RuleNameField(
            pack: widget.pack,
            kind: metric == Metric.marks ? RuleName.counter : RuleName.unit,
            id: 'metric-key',
            label: context.tr(
              metric == Metric.marks ? 'advanced.mark' : 'names.unit',
            ),

            value: key,
            onChanged: (v) => setState(() => key = v),
          ),
        if (metric.filterable)
          FilterField(
            id: 'metric-filter',
            pack: widget.pack,
            value: filter,
            board: metric.field,
            self: metric.field && widget.self,
            changed: (next) => setState(() => filter = next),
          ),
        Pair(
          StatField(
            id: 'formula-factor',
            label: context.tr('program.factor'),
            value: factor,
            signed: true,
            onChanged: (n) => setState(() => factor = n),
          ),
          StatField(
            id: 'formula-divisor',
            label: context.tr('program.divisor'),
            value: divisor,
            onChanged: (n) => setState(() => divisor = n),
          ),
        ),
        Pair(
          StatField(
            id: 'formula-offset',
            label: context.tr('program.offset'),
            value: offset,
            signed: true,
            onChanged: (n) => setState(() => offset = n),
          ),
          StatField(
            id: 'formula-cap',
            label: context.tr('program.cap'),
            value: cap,
            onChanged: (n) => setState(() => cap = n),
          ),
        ),
        if (!valid || !named)
          Text(
            context.tr(named ? 'lint.program.formula' : 'lint.advanced.name'),
            style: const TextStyle(color: Tone.red),
          )
        else
          Container(
            key: const ValueKey('formula-preview'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Tone.deep,
              borderRadius: corners,
              border: Border.all(color: Tone.stroke),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(text, style: heading(15, color: Tone.mint)),
                gutter,
                Pair(
                  StatField(
                    id: 'formula-sample',
                    label: context.tr('program.sample'),
                    value: sample,
                    onChanged: (n) => setState(() => sample = n),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      ' =   ${f.evaluate(sample)}',
                      style: figures(24, color: Tone.gold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Note(context.tr('program.formulaHint')),
      ],
    );
  }
}
