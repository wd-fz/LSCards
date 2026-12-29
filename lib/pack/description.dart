import '../core/core.dart';

part 'program_text.dart';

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
      if (a.limit != RepeatLimit.none) tr('desc.limit.${a.limit.name}', a.uses),
      if (a.bound && a.stackLimit != 24) tr('desc.stackLimit', a.stackLimit),
      if (a.condition != null) tr('desc.if', condition(a.condition!)),
      for (final e in a.effects) effect(e),
    ].join(tr('sep.then'));
    if (order && a.trigger == Trigger.deploy) return effects;
    final separator = switch (a.trigger) {
      Trigger.deploy || Trigger.death => tr('sep.keyword'),
      _ => tr('sep.then'),
    };
    if (a.granted && a.bearer != null) {
      return tr('desc.lifetime.granted', selector(a.bearer!), effects);
    }
    final text = tr('trigger.${a.trigger.name}') + separator + effects;
    return a.bound ? tr('desc.lifetime.${a.lifetime.name}', text) : text;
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
          Predicate.measure => tr(
            key,
            c.measure == null ? tr('predicate.measure') : formula(c.measure!),
            compare,
            c.value,
          ),
          Predicate.targetNation => tr(key, name(c.key)),
          Predicate.nation => tr(key, side, name(c.key)),
          Predicate.selfTrait ||
          Predicate.cardTrait ||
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
      if (s.where != null && filter(s.where).isNotEmpty) filter(s.where),
      if (s.radius > 0) tr('desc.radius', s.radius),
      if (s.allowEmpty) tr('program.allowEmpty'),
      if (s.shuffled) tr('desc.targetShuffle'),
      if (s.skip > 0) tr('desc.targetSkip', s.skip),
      if (s.take > 0 || s.takeFrom != null)
        tr(
          'desc.targetTake',
          s.takeFrom == null ? s.take : formula(s.takeFrom!),
        ),
      if (s.union) tr('desc.targetUnion'),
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
    final amount = e.amountFrom == null ? e.amount : formula(e.amountFrom!);
    final delta = e.amountFrom == null ? signed(e.amount) : amount;
    final defense = e.defenseFrom == null
        ? signed(e.defense)
        : formula(e.defenseFrom!);
    final match = filter(e.match, fallback: tr('program.anyCard'));
    final traits = e.traits
        .map((t) => tr('trait.${t.name}'))
        .join(tr('sep.list'));
    final result = switch (e.type) {
      EffectType.redirect => tr(key),
      EffectType.victory => tr(key, owner),
      EffectType.orderDiscount => tr(key, owner, amount),
      EffectType.select ||
      EffectType.topDeck ||
      EffectType.adjustUnit => tr(key, target),
      EffectType.scaleOperation => tr(key, target, amount, e.defense),
      EffectType.quickAction => tr(key, target, amount),
      EffectType.redeploy => tr(
        key,
        target,
        e.token == null ? tr('editor.tokenName') : name(e.token!),
        tr('farewell.${e.farewell.name}'),
      ),
      EffectType.discover => tr(key, amount, match),
      EffectType.randomReward => tr(
        key,
        target,
        tr('desc.strength', amount, e.defense),
        traits,
      ),
      EffectType.passive => passiveText(e),
      EffectType.skipDraw => tr(key, owner),
      EffectType.income || EffectType.nextCredits => tr(key, owner, delta),
      EffectType.setCapacity || EffectType.skipTurn => tr(key, owner, amount),
      EffectType.seek => tr(key, owner, amount, match),
      EffectType.discard =>
        e.zone == Zone.deck
            ? tr('desc.deckDrop', owner, amount, match)
            : e.amountFrom == null && e.amount >= handLimit
            ? tr('desc.allDiscard', owner, match)
            : tr(key, owner, amount, match),
      EffectType.modifyCards => tr(
        key,
        owner,
        tr('zone.${e.zone.name}'),
        match,
      ),
      EffectType.erase ||
      EffectType.protect ||
      EffectType.triggerResistance ||
      EffectType.fight => tr(key, target),
      EffectType.remember => tr(key, target, e.key),
      EffectType.eraseRemembered => tr(key, e.key),
      EffectType.pieceMark => tr(key, target, e.key, delta),
      EffectType.setAttack ||
      EffectType.setDefense ||
      EffectType.setOperation ||
      EffectType.duplicate ||
      EffectType.distribute ||
      EffectType.split ||
      EffectType.volley => tr(key, target, amount),
      EffectType.promote => tr(key, e.amount, e.defense),
      EffectType.destroy => tr(key, target),
      EffectType.damage when e.amountFrom != null => tr(
        'desc.dynamicDamage',
        target,
        amount,
      ),
      EffectType.barrage ||
      EffectType.damage ||
      EffectType.heal => tr(key, target, amount),
      EffectType.buff
          when e.selector.target == Target.ownHq ||
              e.selector.target == Target.enemyHq ||
              e.selector.kind == CardKind.headquarters =>
        tr('desc.dynamicHealth', target, defense),
      EffectType.buff
          when e.amountFrom == null && e.amount == 0 && e.defenseFrom != null =>
        tr('desc.dynamicHealth', target, defense),
      EffectType.buff
          when e.defenseFrom == null &&
              e.defense == 0 &&
              e.amountFrom != null =>
        tr('desc.dynamicPower', target, amount),
      EffectType.buff => tr(key, target, delta, defense),
      EffectType.capacity ||
      EffectType.filledCapacity ||
      EffectType.destroyCapacity ||
      EffectType.draw => tr(key, owner, amount),
      EffectType.credits => tr(key, owner, delta),
      EffectType.mark => tr(key, owner, e.key, delta),
      EffectType.shuffleIn ||
      EffectType.reinforce ||
      EffectType.create ||
      EffectType.summon => tr(
        key,
        owner,
        amount,
        e.type == EffectType.create && e.extra.isNotEmpty
            ? tr(
                'desc.choicePool',
                [
                  e.token,
                  ...e.extra,
                ].whereType<String>().map(name).join(tr('sep.list')),
              )
            : e.origin != CopySource.specified
            ? tr('origin.${e.origin.name}')
            : e.token == null
            ? tr('editor.tokenName')
            : name(e.token!),
      ),
      EffectType.grant || EffectType.remove => tr(
        key,
        target,
        e.type == EffectType.grant && e.trait?.stacked == true
            ? tr('desc.${e.trait!.name}', e.amount)
            : tr('trait.${e.trait?.name}'),
      ),
      EffectType.link => tr(key, target, amount),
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
    final text = [
      result,
      if (e.type.deploys) tr('destination.${e.destination.name}'),
      if (e.adjust != null) adjustment(e.adjust!),
      if (e.type == EffectType.modifyCards && traits.isNotEmpty)
        tr('desc.traitSequence', traits),
      if (e.type == EffectType.shuffleIn && e.extra.isNotEmpty)
        tr('desc.additional', e.extra.map(name).join(tr('sep.list'))),
    ].join(tr('sep.then'));
    return e.repeat == null
        ? text
        : tr('desc.repeat', formula(e.repeat!), text);
  }
}
