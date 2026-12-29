import '../core/core.dart';
import 'advanced.dart';
import 'kpack.dart';

/// A recipe is only an authoring shortcut. No template keys, source
/// references or code are required after it has been placed on a card.
final class Recipe {
  const Recipe(this.id, this.category, this.rules);
  final String id, category;
  final List<Ability> rules;
}

Iterable<Recipe> recipes(
  KPack pack,
  CardDef card,
  String Function(String) tr,
) sync* {
  final unit = card.kind.isUnit;
  final order = card.kind == CardKind.order;
  final hq = card.kind == CardKind.headquarters;
  final counter = card.kind == CardKind.counter;
  final trigger = counter
      ? Trigger.enemyPlay
      : hq
      ? Trigger.turnStart
      : Trigger.deploy;
  final choose =
      !counter &&
      !hq &&
      card.maneuver == null &&
      card.discovery == null &&
      !card.choosesHand &&
      !card.abilities.any(
        (a) => a.branch == Branch.random || a.branch == Branch.choice,
      );
  final candidates = pack.rules.cards.values.where(
    (c) => c.kind != CardKind.headquarters && c.id != card.id,
  );
  const draw = Effect(EffectType.draw);
  const enemy = Selector(Target.enemyHq);
  const home = Selector(Target.ownHq);
  const front = Formula(Metric.units, where: CardFilter(lane: Lane.front));
  const foes = Selector(Target.allEnemies);
  if (choose) {
    yield Recipe(
      'choice',
      'start',
      AdvancedRules.tactics(Branch.choice, unit: unit),
    );
  }
  yield Recipe(
    'accumulate',
    'start',
    AdvancedRules.accumulate(tr('advanced.store'), trigger),
  );
  if (unit) {
    yield Recipe(
      'formation',
      'start',
      AdvancedRules.formation(tr('advanced.company')),
    );
  }
  yield Recipe('new', 'start', [
    Ability(trigger, [draw], skill: tr('advanced.default')),
  ]);
  if (choose) {
    if (candidates.length >= 2) {
      yield Recipe(
        'generate',
        'pile',
        AdvancedRules.supply(candidates.take(3).map((e) => e.id)),
      );
    }
    yield Recipe(
      'random',
      'start',
      AdvancedRules.tactics(Branch.random, unit: unit),
    );
  }
  if (unit || order) {
    yield Recipe('front', 'combat', [
      Ability(trigger, const [
        Effect(EffectType.capacity, amountFrom: front),
        Effect(
          EffectType.buff,
          amountFrom: front,
          defenseFrom: front,
          selector: Selector(Target.allAllies),
        ),
      ]),
    ]);
    yield Recipe('salvo', 'combat', [
      Ability(trigger, const [
        Effect(
          EffectType.volley,
          selector: Selector(
            Target.allEnemies,
            where: CardFilter(family: Family.land),
          ),
          amount: 2,
        ),
      ]),
    ]);
    yield Recipe('focus', 'combat', [
      Ability(trigger, const [
        Effect(
          EffectType.select,
          selector: Selector(Target.allEnemies, take: 2, shuffled: true),
        ),
        Effect(EffectType.pin, selector: Selector(Target.previous)),
        Effect(
          EffectType.volley,
          selector: Selector(Target.previous),
          amount: 2,
        ),
      ]),
    ]);
    yield Recipe('seek', 'pile', [
      Ability(trigger, const [
        Effect(
          EffectType.seek,
          match: CardFilter(family: Family.unit, maxCost: 3),
          amount: 2,
        ),
      ]),
    ]);
    yield Recipe('refit', 'pile', [
      Ability(trigger, const [
        Effect(
          EffectType.modifyCards,
          match: CardFilter(kind: CardKind.infantry),
          zone: Zone.both,
          adjust: Adjustment(cost: -1, health: 1),
        ),
      ]),
    ]);
    yield Recipe('reserve', 'pile', [
      Ability(trigger, const [
        Effect(
          EffectType.reinforce,
          origin: CopySource.lastLoss,
          destination: Destination.supportFirst,
        ),
        Effect(
          EffectType.grant,
          selector: Selector(Target.previous),
          trait: Trait.blitz,
        ),
      ]),
    ]);
  }
  if (unit || hq) {
    yield Recipe('watch', 'event', [
      Ability(
        Trigger.allyDeploy,
        const [draw],
        limit: RepeatLimit.perUnit,
        condition: const Check(Predicate.kind, kind: CardKind.infantry),
      ),
    ]);
    yield Recipe('react', 'event', [
      Ability(Trigger.enemyMarch, const [
        Effect(
          EffectType.damage,
          selector: Selector(Target.source),
          amountFrom: Formula(Metric.sourceOperation, offset: 1),
        ),
      ], limit: RepeatLimit.perCard),
    ]);
    yield Recipe('ward', 'passive', [
      Ability(Trigger.passive, const [
        Effect(EffectType.passive, passive: Passive.incomingLimit, amount: 2),
      ]),
    ]);
  }
  if (unit) {
    yield Recipe('trophy', 'event', [
      Ability(Trigger.kill, const [Effect(EffectType.pieceMark, key: '战果')]),
      Ability(Trigger.turnStart, const [
        Effect(
          EffectType.buff,
          amountFrom: Formula(Metric.selfMark, key: '战果'),
        ),
      ]),
    ]);
    yield Recipe('revenge', 'event', [
      Ability(Trigger.hurt, const [
        Effect(
          EffectType.damage,
          selector: enemy,
          amountFrom: Formula(Metric.eventAmount),
        ),
      ], limit: RepeatLimit.perUnit),
    ]);
    yield Recipe('support', 'passive', [
      Ability(Trigger.passive, const [
        Effect(
          EffectType.passive,
          passive: Passive.discount,
          amount: 1,
          match: CardFilter(lane: Lane.front),
        ),
      ]),
    ]);
  }
  if (order) {
    if (card.maneuver == null &&
        card.discovery == null &&
        card.options.isEmpty &&
        !card.choosesHand &&
        !card.abilities.any((a) => a.branch == Branch.random)) {
      yield Recipe('develop', 'pile', [
        Ability(Trigger.deploy, const [
          Effect(
            EffectType.discover,
            amount: 3,
            match: CardFilter(family: Family.unit),
          ),
        ]),
      ]);
    }
    yield Recipe('ambush', 'event', [
      Ability(Trigger.enemyMarch, const [
        Effect(EffectType.volley, selector: foes, amount: 2),
      ], lifetime: Lifetime.next),
    ]);
    yield Recipe('inherit', 'event', [
      Ability(
        Trigger.death,
        const [draw],
        lifetime: Lifetime.granted,
        bearer: const Selector(Target.allAllies),
      ),
    ]);
    yield Recipe('long', 'event', [
      Ability(Trigger.turnStart, const [
        Effect(EffectType.heal, amount: 1, selector: home),
      ], lifetime: Lifetime.ongoing),
    ]);
    yield Recipe('supply', 'event', [
      Ability(Trigger.deploy, const [
        Effect(EffectType.credits, amount: 4),
        Effect(EffectType.nextCredits, amount: -2),
      ]),
    ]);
  }
  if (counter) {
    yield Recipe('intercept', 'combat', [
      Ability(Trigger.enemyAttack, const [
        Effect(EffectType.cancel),
        Effect(EffectType.pin, selector: Selector(Target.source)),
      ]),
    ]);
    yield Recipe('pursuit', 'event', [
      Ability(Trigger.enemyMarch, const [
        Effect(EffectType.damage, selector: Selector(Target.source), amount: 3),
        draw,
      ]),
    ]);
    yield Recipe('reflect', 'event', [
      Ability(Trigger.beforeHqHurt, const [Effect(EffectType.redirect)]),
    ]);
    yield Recipe('balance', 'event', [
      Ability(Trigger.enemyGrowth, const [
        Effect(
          EffectType.filledCapacity,
          amountFrom: Formula(Metric.eventAmount),
        ),
      ]),
    ]);
  }
}
