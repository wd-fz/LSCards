import '../core/core.dart';

typedef Phrase = String Function(
  String key, [
  Object? first,
  Object? second,
  Object? third,
]);

/// Kept separate from rule resolution. All displayed words and sentence
/// patterns, including conjunctions, come from the active locale.
final class RuleText {
  const RuleText(this.tr, this.name);
  final Phrase tr;
  final String Function(String) name;

  String card(CardDef card) {
    final words = <String>[
      if (card.exile.isNotEmpty) tr('desc.exile', name(card.exile)),
    ];
    for (final trait
        in card.traits.toList()..sort((a, b) => a.name.compareTo(b.name))) {
      words.add(switch (trait) {
        Trait.armor => tr('desc.armor', card.armor),
        Trait.resistance => tr('desc.resistance', card.resistance),
        _ => tr('trait.${trait.name}'),
      });
    }
    return [
      if (words.isNotEmpty) words.join(tr('sep.keyword')),
      for (final a in card.abilities)
        ability(a, order: card.kind == CardKind.order) + tr('sep.sentence'),
    ].join('\n');
  }

  String ability(Ability a, {bool order = false}) {
    final effects = [
      if (a.branch != Branch.sequence) tr('branch.${a.branch.name}'),
      if (a.skill.isNotEmpty) tr('desc.skill', a.skill),
      if (a.condition != null) tr('desc.if', condition(a.condition!)),
      for (final e in a.effects) effect(e),
    ].join(tr('sep.then'));
    if (order && a.trigger == Trigger.deploy) return effects;
    final separator = switch (a.trigger) {
      Trigger.deploy || Trigger.death => tr('sep.keyword'),
      _ => tr('sep.then'),
    };
    return tr('trigger.${a.trigger.name}') + separator + effects;
  }

  String condition(Condition c) {
    switch (c) {
      case Group(:final children, :final join):
        final inner = children
            .map(condition)
            .join(tr(join == Junction.any ? 'sep.or' : 'sep.and'));
        if (children.length == 1 && join != Junction.not) return inner;
        return tr(join == Junction.not ? 'desc.not' : 'desc.group', inner);
      case Check():
        final side = tr('side.${c.side.name}');
        final compare = tr('compare.${c.compare.name}');
        final key = 'desc.check.${c.test.name}';
        return switch (c.test) {
          Predicate.marks ||
          Predicate.namedUnits => tr(key, side, c.key, '$compare${c.value}'),
          Predicate.handSize ||
          Predicate.capacity => tr(key, side, compare, c.value),
          Predicate.frontline => tr('desc.front.${c.side.name}'),
          Predicate.hqHealth ||
          Predicate.unitCount => tr(key, side, compare, c.value),
          Predicate.knownCards || Predicate.health => tr(key, compare, c.value),
          Predicate.kind => tr(key, tr('kind.${c.kind?.name}')),
          Predicate.trait => tr(key, tr('trait.${c.trait?.name}')),
          Predicate.inFront => tr(key),
        };
    }
  }

  String selector(Selector s) {
    final label = tr('target.${s.target.name}');
    final filters = [
      if (s.side != Allegiance.any) tr('side.${s.side.name}'),
      if (s.kind != null) tr('kind.${s.kind!.name}'),
      if (s.trait != null) tr('trait.${s.trait!.name}'),
      if (s.lane != null) tr('lane.${s.lane!.name}'),
      if (s.maxAttack != null) tr('desc.maxAttack', s.maxAttack),
      if (s.includeHq) tr('editor.includeHq'),
    ];
    return filters.isEmpty
        ? label
        : tr('desc.filtered', label, filters.join(tr('sep.list')));
  }

  String effect(Effect e) {
    final target = selector(e.selector);
    final key = 'desc.effect.${e.type.name}';
    final owner = switch (e.selector.target) {
      Target.self || Target.ownHq => tr('side.ally'),
      Target.enemyHq => tr('side.enemy'),
      _ => tr('desc.owner', target),
    };
    String signed(int n) => n >= 0 ? '+$n' : '$n';
    return switch (e.type) {
      EffectType.promote => tr(key, e.amount, e.defense),
      EffectType.destroy => tr(key, target),
      EffectType.barrage ||
      EffectType.damage ||
      EffectType.heal => tr(key, target, e.amount),
      EffectType.buff => tr(key, target, signed(e.amount), signed(e.defense)),
      EffectType.capacity ||
      EffectType.filledCapacity ||
      EffectType.destroyCapacity ||
      EffectType.draw => tr(key, owner, e.amount),
      EffectType.credits => tr(key, owner, signed(e.amount)),
      EffectType.mark => tr(key, owner, e.key, signed(e.amount)),
      EffectType.create || EffectType.summon => tr(
        key,
        owner,
        e.amount,
        e.token == null ? tr('editor.tokenName') : name(e.token!),
      ),
      EffectType.grant || EffectType.remove => tr(
        key,
        target,
        e.type == EffectType.grant && e.trait?.stacked == true
            ? tr('desc.${e.trait!.name}', e.amount)
            : tr('trait.${e.trait?.name}'),
      ),
      EffectType.link => tr(key, target, e.amount),
      EffectType.immunity ||
      EffectType.pin ||
      EffectType.retreat ||
      EffectType.recall ||
      EffectType.suppress => tr(key, target),
      EffectType.cancel => tr(key),
      EffectType.intel => tr(key, e.amount),
      EffectType.control => tr(key, target),
      EffectType.convert => tr(key, switch (e.scope) {
        ConvertScope.unit => target,
        ConvertScope.formation => tr('desc.convert.formation', target),
        _ => tr(
          'desc.convert.${e.scope.name}',
          tr(e.selector.side == Allegiance.enemy ? 'side.enemy' : 'side.ally'),
          e.amount,
        ),
      }, e.token == null ? tr('editor.tokenName') : name(e.token!)),
    };
  }
}
