part of 'description.dart';

extension ProgramText on RuleText {
  String filter(CardFilter? f, {String fallback = ''}) {
    if (f == null) return fallback;
    final entries = [
      if (f.other) tr('program.other'),
      if (f.sameName) tr('program.sameName'),
      if (f.id != null) name(f.id!),
      if (f.nation != null) name(f.nation!),
      if (f.rarity != null) tr('rarity.${f.rarity!.name}'),
      if (f.lane != null) tr('lane.${f.lane!.name}'),
      if (f.family != null) tr('family.${f.family!.name}'),
      if (f.kind != null) tr('kind.${f.kind!.name}'),
      if (f.trait != null) tr('trait.${f.trait!.name}'),
      if (f.without != null) tr('desc.without', tr('trait.${f.without!.name}')),
      if (f.skill != null) tr('desc.skill', f.skill),
      for (final entry in f.toJson().entries)
        if (entry.value is int) tr('desc.${entry.key}', entry.value),
    ];
    return entries.isEmpty ? fallback : entries.join(tr('sep.list'));
  }

  String formula(Formula f) {
    final m = f.metric;
    var source = switch (m) {
      Metric.marks => tr('desc.formulaMarks', tr('side.${f.side.name}'), f.key),
      Metric.selfMark => tr('desc.formulaSelfMark', f.key),
      _ => [
        if (m.usesSide) tr('side.${f.side.name}'),
        tr('metric.${m.name}'),
      ].join(),
    };
    final criteria = filter(f.where);
    if (criteria.isNotEmpty) {
      source =
          m == Metric.units &&
              f.where?.lane != null &&
              f.where!.toJson().length == 1
          ? tr('desc.laneUnits', tr('side.${f.side.name}'), criteria)
          : tr('desc.filtered', source, criteria);
    }
    if (f.factor != 1) source += ' × ${f.factor}';
    if (f.divisor != 1) source += ' ÷ ${f.divisor}';
    if (f.offset != 0) {
      source += f.offset > 0 ? ' + ${f.offset}' : ' − ${-f.offset}';
    }
    return f.cap == 999 ? source : tr('desc.cap', source, f.cap);
  }

  String adjustment(Adjustment mod) => [
    for (final (key, value) in [
      ('editor.cost', mod.cost),
      ('editor.operation', mod.operation),
      ('editor.attack', mod.attack),
      ('editor.health', mod.health),
      ('program.resistance', mod.resistance),
    ])
      if (value != null)
        tr(
          mod.absolute ? 'desc.absolute' : 'desc.delta',
          tr(key),
          !mod.absolute && value > 0 ? '+$value' : value,
        ),
    if (mod.grant != null) tr('trait.${mod.grant!.name}'),
    if (mod.second != null) tr('trait.${mod.second!.name}'),
  ].join(tr('sep.list'));

  String passiveText(Effect e) {
    final p = e.passive;
    if (p == null) return tr('effect.passive');
    var target = filter(
      e.match,
      fallback: tr(p.hand ? 'family.unit' : 'program.anyPiece'),
    );
    if (p == Passive.discount &&
        e.match != null &&
        e.match!.kind == null &&
        e.match!.family == null &&
        e.match!.id == null) {
      target = tr('desc.discountUnit', target);
    }
    final amount = p == Passive.combatBonus && e.defense > e.amount
        ? tr('desc.range', e.amount, e.defense)
        : e.amount;
    return tr(
      p == Passive.discount && e.defense == 0
          ? 'desc.discountEach'
          : 'desc.passive.${p.name}',
      amount,
      e.defense,
      target,
    );
  }
}
