import '../core/core.dart';
import 'card_draft.dart';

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
        value: trigger.isReaction ? 2 : 3,
      ),
    ),
  ];

  /// Only replace rules with an exact data equivalent. Existing packs
  /// stay byte-for-byte unchanged until an author chooses to convert.
  static List<Ability>? expand(Maneuver? rule) => switch (rule) {
    Maneuver.sabreChoice => tactics(Branch.choice),
    Maneuver.liaison => supply(Maneuver.liaison.dependencies),
    _ => null,
  };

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
