import '../core/core.dart';
import 'card_draft.dart';

part 'expansions.dart';

/// Building blocks only. Each template is an ordinary list of editable
/// abilities. A match does not need to know which template produced a card.
abstract final class AdvancedRules {
  static List<Ability> tactics(Branch mode, {bool unit = true}) => [
    for (final effect
        in unit
            ? const [
                Effect(EffectType.grant, trait: Trait.guard),
                Effect(EffectType.grant, trait: Trait.armor),
                Effect(EffectType.buff, amount: 3),
              ]
            : const [
                Effect(EffectType.draw),
                Effect(EffectType.credits, amount: 2),
                Effect(
                  EffectType.heal,
                  selector: Selector(Target.ownHq),
                  amount: 3,
                ),
              ])
      Ability(Trigger.deploy, [effect], branch: mode),
  ];

  static List<Ability> supply(Iterable<String> ids) => [
    for (final id in ids)
      Ability(Trigger.deploy, [
        Effect(EffectType.create, token: id),
      ], branch: Branch.choice),
  ];

  static List<Ability> formation(String name) => [
    Ability(
      Trigger.deploy,
      [const Effect(EffectType.buff, amount: 0, defense: 1)],
      skill: name,
      condition: Check(Predicate.namedUnits, key: name),
    ),
    Ability(Trigger.deploy, [
      const Effect(EffectType.damage),
    ], branch: Branch.fallback),
  ];

  static List<Ability> accumulate(String name, Trigger trigger) => [
    Ability(trigger, [Effect(EffectType.mark, key: name)], skill: name),
    Ability(
      trigger,
      [
        Effect(EffectType.mark, key: name, amount: -3),
        const Effect(EffectType.draw, amount: 2),
        // Counter eligibility is snapshotted before revealing the card.
      ],
      condition: Check(
        Predicate.marks,
        key: name,
        value: trigger.counterEvent ? 2 : 3,
      ),
    ),
  ];

  /// No legacy identifier survives an explicit conversion. These are the
  /// same fields that an author can set independently in an empty mod.
  static List<Ability>? expand(Maneuver? rule) =>
      rule == null ? null : _expand(rule);

  static CardDraft replaceSpecial(CardDraft draft, List<Ability> list) =>
      draft.copyWith(
        card: draft.card.copyWith(
          removeManeuver: true,
          abilities: [...list, ...draft.card.abilities],
        ),
        automatic: true,
        text: '',
      );
}
