part of 'advanced.dart';

/// Authoring recipes for imported legacy cards. Never used in a match.
/// These refer to other cards only for effects which really create a copy.
List<Ability> _expand(Maneuver rule) {
  const allies = Selector(Target.allAllies);
  const foes = Selector(Target.allEnemies);
  const all = Selector(Target.all);
  const enemies = Selector(Target.allEnemies, includeHq: true);
  const away = Selector(Target.enemyHq);
  const home = Selector(Target.ownHq);
  const resistance = CardFilter(trait: Trait.resistance);
  const draw = Effect(EffectType.draw);
  const resist = Effect(EffectType.triggerResistance, selector: allies);
  const grantResistance = Effect(
    EffectType.grant,
    selector: allies,
    trait: Trait.resistance,
  );
  const sweep = Effect(EffectType.destroy, selector: all);
  const inFront = Formula(Metric.units, where: CardFilter(lane: Lane.front));
  const resCount = Formula(Metric.units, where: resistance);
  const anyUnits = Formula(Metric.units, side: Allegiance.any);
  const kinds = Formula(Metric.kinds);
  final choice = rule.selector;
  Ability play(List<Effect> e, {Condition? when}) =>
      Ability(Trigger.deploy, e, condition: when);
  Ability death(List<Effect> e, {Condition? when}) =>
      Ability(Trigger.death, e, condition: when);
  Ability passive(Passive id, {int n = 1, int cap = 0, CardFilter? where}) =>
      Ability(Trigger.passive, [
        Effect(
          EffectType.passive,
          passive: id,
          amount: n,
          defense: cap,
          match: where,
        ),
      ]);
  Effect give(
    String id, {
    int n = 1,
    Selector to = const Selector(Target.self),
    Adjustment? mod,
  }) => Effect(
    EffectType.create,
    token: 'china.$id',
    amount: n,
    selector: to,
    adjust: mod,
  );
  Effect shuffle(
    String id, {
    int n = 1,
    Selector to = const Selector(Target.self),
    Adjustment? mod,
  }) => Effect(
    EffectType.shuffleIn,
    token: 'china.$id',
    amount: n,
    selector: to,
    adjust: mod,
  );
  Check count(Formula f, int n) =>
      Check(Predicate.measure, measure: f, value: n);
  Selector manual({CardFilter? where, int radius = 0}) => Selector(
    Target.manual,
    side: choice?.side ?? Allegiance.any,
    where: where,
    radius: radius,
    allowEmpty: true,
  );
  List<Ability> offers(List<String> ids, {Adjustment? mod}) => [
    for (final id in ids)
      Ability(Trigger.deploy, [
        Effect(EffectType.create, token: id, adjust: mod),
      ], branch: Branch.choice),
  ];

  switch (rule) {
    case Maneuver.sabreChoice:
      return AdvancedRules.tactics(Branch.choice);
    case Maneuver.sabre:
      return AdvancedRules.tactics(Branch.random);
    case Maneuver.liaison ||
        Maneuver.awaken ||
        Maneuver.expanded ||
        Maneuver.advanced ||
        Maneuver.research:
      return [
        if (rule == Maneuver.research ||
            rule == Maneuver.advanced ||
            rule == Maneuver.expanded)
          passive(Passive.research),
        ...offers(rule.dependencies),
      ];
    case Maneuver.chennault:
      return offers(rule.dependencies, mod: const Adjustment(resistance: 1));
    case Maneuver.brother:
      return [
        ...offers(['china.is2', 'china.kv']),
        play(
          [give('reinforce')],
          when: count(
            const Formula(
              Metric.units,
              where: CardFilter(nation: 'china', kind: CardKind.tank),
            ),
            1,
          ),
        ),
      ];
    case Maneuver.light35:
      return [
        play([give('joint')]),
      ];
    case Maneuver.kvStudy:
      return [
        passive(Passive.research),
        play([give('kv')]),
      ];
    case Maneuver.reinforce:
      return [
        play([give('t34'), draw]),
      ];
    case Maneuver.division74:
      return [
        play([give('t34'), give('wave')]),
      ];
    case Maneuver.american:
      return [
        play([give('wei')]),
        death([draw, grantResistance]),
      ];
    case Maneuver.kid:
      return [
        death([grantResistance]),
      ];
    case Maneuver.mu:
      return [
        passive(Passive.incomingLimit),
        death(const [
          Effect(
            EffectType.buff,
            selector: Selector(Target.allAllies, includeHq: true),
            amount: 0,
            defense: 3,
          ),
        ]),
      ];
    case Maneuver.yamamoto:
      return [
        play(const [
          Effect(
            EffectType.buff,
            selector: Selector(
              Target.allAllies,
              where: CardFilter(family: Family.air),
            ),
            amount: 2,
            defense: 2,
          ),
          draw,
        ]),
      ];
    case Maneuver.curve:
      return [
        play([
          give('puppet', n: 4, to: away),
          shuffle('puppet', n: 4, to: away),
        ]),
      ];
    case Maneuver.pact:
      return [
        play([shuffle('allied', n: 5), give('allied')]),
      ];
    case Maneuver.subvert:
      return [
        play([shuffle('puppet', n: 3, to: away)]),
      ];
    case Maneuver.tigers:
      return [
        play([give('chennault'), shuffle('horse')]),
      ];
    case Maneuver.hurrah:
      return [
        play(const [
          Effect(EffectType.seek, match: resistance),
          Effect(EffectType.capacity),
        ]),
      ];
    case Maneuver.iSix:
      return [
        death(const [Effect(EffectType.seek, match: resistance, amount: 2)]),
      ];
    case Maneuver.wall:
      return [
        play(const [
          Effect(EffectType.setDefense, selector: home, amount: 40),
          draw,
        ]),
      ];
    case Maneuver.august:
      return [
        passive(Passive.visible),
        play(const [
          Effect(
            EffectType.damage,
            selector: away,
            amountFrom: Formula(Metric.hqHealth),
          ),
        ]),
      ];
    case Maneuver.unite:
      return [
        play(const [
          Effect(
            EffectType.setDefense,
            selector: home,
            amountFrom: Formula(Metric.hqHealth, factor: 2),
          ),
        ]),
      ];
    case Maneuver.people:
      return [
        play(const [
          Effect(
            EffectType.destroy,
            selector: Selector(Target.all, maxAttack: 4),
          ),
        ]),
      ];
    case Maneuver.purge:
      return [
        play(const [
          Effect(
            EffectType.destroy,
            selector: Selector(Target.all, where: CardFilter(maxTraits: 1)),
          ),
        ]),
      ];
    case Maneuver.wuhan:
      return [
        play(const [
          Effect(
            EffectType.destroy,
            selector: Selector(Target.all, where: CardFilter(maxTraits: 2)),
          ),
          Effect(
            EffectType.damage,
            selector: away,
            amountFrom: Formula(Metric.units),
          ),
        ]),
      ];
    case Maneuver.fireOnMe:
      return [
        play([sweep, draw]),
      ];
    case Maneuver.intelligence:
      return [
        play(
          const [Effect(EffectType.buff)],
          when: count(
            const Formula(
              Metric.units,
              where: CardFilter(other: true, sameName: true),
            ),
            1,
          ),
        ),
      ];
    case Maneuver.production:
      return [
        play(const [Effect(EffectType.capacity, amountFrom: inFront)]),
        play(const [
          Effect(
            EffectType.buff,
            amountFrom: inFront,
            defenseFrom: inFront,
            selector: allies,
          ),
        ], when: const Check(Predicate.capacity, value: 5)),
        Ability(Trigger.deploy, const [
          Effect(EffectType.buff, amountFrom: inFront, selector: allies),
        ], branch: Branch.fallback),
      ];
    case Maneuver.archive:
      return [
        play([
          Effect(
            EffectType.damage,
            selector: choice!,
            amount: 4,
            repeat: const Formula(
              Metric.units,
              where: CardFilter(minAttack: 4),
            ),
          ),
        ]),
      ];
    case Maneuver.raid:
      return [
        play(const [
          Effect(
            EffectType.destroy,
            selector: Selector(Target.manual, where: CardFilter(maxCost: 1)),
          ),
        ]),
      ];
    case Maneuver.pak:
      return [
        play([
          Effect(
            EffectType.duplicate,
            selector: manual(where: const CardFilter(maxCost: 4)),
          ),
        ]),
      ];
    case Maneuver.light:
      return [
        play([
          Effect(EffectType.buff, selector: choice!, amount: -2, defense: 3),
          Effect(EffectType.grant, selector: choice, trait: Trait.resistance),
          Effect(EffectType.triggerResistance, selector: choice),
        ]),
      ];
    case Maneuver.cheer:
      return [
        play([resist]),
      ];
    case Maneuver.firstArmy || Maneuver.militia:
      return [
        death([resist]),
      ];
    case Maneuver.supervisor:
      return [
        Ability(Trigger.turnEnd, [resist]),
      ];
    case Maneuver.pat:
      return [
        Ability(Trigger.turnEnd, const [
          Effect(EffectType.buff, amount: 0, defense: -1),
        ]),
        death([draw, shuffle('defender')]),
      ];
    case Maneuver.sunan:
      return [
        Ability(Trigger.turnEnd, [resist], limit: RepeatLimit.perCard),
      ];
    case Maneuver.wolf:
      return [
        death(const [resist, Effect(EffectType.destroy, selector: foes)]),
      ];
    case Maneuver.redGuard:
      return [
        play(const [
          Effect(EffectType.buff, amountFrom: resCount, defenseFrom: resCount),
        ]),
        death(const [
          Effect(
            EffectType.destroy,
            selector: Selector(Target.all, lane: Lane.front),
          ),
        ]),
      ];
    case Maneuver.warehouse:
      return [
        play(const [
          Effect(EffectType.pin, selector: foes),
          Effect(EffectType.suppress, selector: foes),
          Effect(
            EffectType.buff,
            amount: 0,
            defenseFrom: Formula(Metric.pieces, side: Allegiance.any),
          ),
        ]),
      ];
    case Maneuver.partisan:
      return [
        passive(
          Passive.combatMultiplier,
          n: 2,
          where: const CardFilter(family: Family.land),
        ),
        Ability(Trigger.turnStart, const [Effect(EffectType.buff, defense: 1)]),
      ];
    case Maneuver.howitzer:
      return [
        passive(
          Passive.combatMultiplier,
          n: 2,
          where: const CardFilter(kind: CardKind.infantry),
        ),
      ];
    case Maneuver.katyusha:
      return [passive(Passive.combatBonus, cap: 2)];
    case Maneuver.thousand:
      return [passive(Passive.combatLimit)];
    case Maneuver.guangxi:
      return [
        play([Effect(EffectType.remember, selector: manual(), key: '追踪')]),
        death(const [Effect(EffectType.eraseRemembered, key: '追踪')]),
      ];
    case Maneuver.division511:
      return [
        passive(Passive.alsoTank),
        death(const [
          Effect(
            EffectType.reinforce,
            origin: CopySource.self,
            adjust: Adjustment(cost: -2, attack: -2, health: -2),
          ),
        ], when: count(const Formula(Metric.printedHealth), 3)),
      ];
    case Maneuver.armed:
      return [passive(Passive.autoDeploy, n: 4, where: resistance)];
    case Maneuver.b24d:
      return [
        passive(
          Passive.discount,
          n: 3,
          cap: 1,
          where: const CardFilter(minOperation: 3),
        ),
      ];
    case Maneuver.b24j:
      return [
        play([Effect(EffectType.suppress, selector: manual(radius: 1))]),
      ];
    case Maneuver.b29:
      return [
        play(const [
          Effect(EffectType.distribute, selector: enemies, amount: 6),
        ]),
      ];
    case Maneuver.is2:
      return [
        Ability(Trigger.recalled, const [
          Effect(EffectType.reinforce, origin: CopySource.self),
        ]),
      ];
    case Maneuver.redWill:
      return [
        play(const [
          Effect(EffectType.reinforce, token: 'china.is2'),
          Effect(EffectType.pin, selector: Selector(Target.previous)),
        ]),
      ];
    case Maneuver.endless:
      return [
        play(const [
          Effect(EffectType.reinforce, origin: CopySource.lastLoss, amount: 4),
          Effect(
            EffectType.pin,
            selector: Selector(
              Target.previous,
              where: CardFilter(minAttack: 6),
            ),
          ),
        ]),
      ];
    case Maneuver.inch:
      return [
        play(const [
          Effect(EffectType.erase, selector: all),
          Effect(EffectType.credits, amountFrom: Formula(Metric.previousCount)),
        ]),
      ];
    case Maneuver.unity:
      return [
        play(const [
          Effect(EffectType.draw, amount: 3),
          Effect(EffectType.nextCredits, amount: -2),
        ]),
      ];
    case Maneuver.longWar:
      return [
        play(const [
          Effect(EffectType.income),
          Effect(EffectType.income, amount: -1, selector: away),
        ]),
      ];
    case Maneuver.loyalty:
      return [
        play([
          Effect(
            EffectType.damage,
            selector: choice!,
            amountFrom: const Formula(Metric.casualties, offset: 3),
          ),
        ]),
      ];
    case Maneuver.joint:
      return [
        play([
          Effect(
            EffectType.buff,
            selector: choice!,
            amountFrom: kinds,
            defenseFrom: kinds,
          ),
        ]),
      ];
    case Maneuver.blue:
      return [
        Ability(Trigger.enemyAttack, const [
          Effect(
            EffectType.volley,
            selector: enemies,
            amountFrom: Formula(Metric.sourceOperation, offset: 2),
          ),
        ]),
      ];
    case Maneuver.parity:
      return [
        Ability(Trigger.enemyGrowth, const [
          Effect(
            EffectType.setCapacity,
            amountFrom: Formula(Metric.capacity, side: Allegiance.enemy),
          ),
        ]),
      ];
    case Maneuver.zhou:
      return [
        Ability(Trigger.enemyMarch, const [
          Effect(
            EffectType.reinforce,
            token: 'china.intelligence',
            amountFrom: Formula(Metric.sourceOperation),
          ),
        ]),
      ];
    case Maneuver.alliance:
      return [
        Ability(Trigger.hqHurt, const [
          Effect(
            EffectType.volley,
            selector: enemies,
            amountFrom: Formula(Metric.eventAmount, factor: 2),
          ),
        ]),
      ];
    case Maneuver.mountainGun:
      return [
        Ability(Trigger.enemyMarch, const [
          Effect(EffectType.damage, selector: Selector(Target.source)),
        ]),
      ];
    case Maneuver.peoplesWar:
      return [
        play([
          Effect(
            EffectType.buff,
            selector: choice!,
            amountFrom: anyUnits,
            defenseFrom: anyUnits,
          ),
        ]),
      ];
    case Maneuver.siege:
      return [
        play([
          Effect(
            EffectType.damage,
            selector: choice!,
            amountFrom: const Formula(Metric.units, side: Allegiance.enemy),
          ),
        ]),
      ];
    case Maneuver.bayonet:
      return [
        play(const [
          Effect(
            EffectType.destroy,
            selector: Selector(Target.all, maxAttack: 3),
          ),
          Effect(EffectType.skipDraw),
          Effect(EffectType.skipDraw, selector: away),
        ]),
      ];
    case Maneuver.untilEnd:
      return [
        play(const [
          sweep,
          Effect(
            EffectType.volley,
            selector: Selector(
              Target.all,
              kind: CardKind.headquarters,
              includeHq: true,
            ),
            amount: 4,
          ),
          Effect(EffectType.skipTurn, selector: away, amount: 2),
        ]),
      ];
    case Maneuver.incident:
      return [
        play(const [
          Effect(EffectType.protect, selector: allies),
          Effect(EffectType.grant, selector: allies, trait: Trait.mobilize),
          resist,
          Effect(EffectType.capacity, amount: 2),
        ]),
      ];
    case Maneuver.feint:
      return [
        play(const [
          Effect(EffectType.destroyCapacity),
          Effect(
            EffectType.split,
            selector: enemies,
            amountFrom: Formula(Metric.lostSlots, factor: 2),
          ),
        ]),
      ];
    case Maneuver.wave:
      const mod = Adjustment(absolute: true, cost: 0, grant: Trait.blitz);
      return [
        play([
          give('militia', n: 2, mod: mod),
          const Effect(
            EffectType.reinforce,
            token: 'china.militia',
            destination: Destination.supportFirst,
            amount: 2 * laneSize,
            adjust: mod,
          ),
        ]),
      ];
    case Maneuver.martyr:
      return [
        play(const [
          sweep,
          Effect(EffectType.destroyCapacity, amount: 6),
          Effect(EffectType.destroyCapacity, selector: away, amount: 6),
          Effect(EffectType.discard, amount: handLimit),
          Effect(EffectType.discard, amount: handLimit, selector: away),
          Effect(
            EffectType.modifyCards,
            zone: Zone.deck,
            match: CardFilter(family: Family.unit),
            adjust: Adjustment(attack: 3, grant: Trait.blitz),
          ),
          Effect(
            EffectType.modifyCards,
            selector: away,
            zone: Zone.deck,
            match: CardFilter(family: Family.unit),
            adjust: Adjustment(attack: 3),
          ),
        ]),
      ];
    case Maneuver.enlist:
      return [
        play([
          shuffle(
            'militia',
            n: 8,
            mod: const Adjustment(
              absolute: true,
              attack: 2,
              health: 3,
              grant: Trait.blitz,
              second: Trait.guard,
            ),
          ),
        ]),
      ];
    case Maneuver.retaliate:
      return [
        play([
          shuffle('puppet', n: 3, to: away),
          const Effect(
            EffectType.split,
            selector: enemies,
            amountFrom: Formula(
              Metric.deckSize,
              side: Allegiance.enemy,
              where: CardFilter(id: 'china.puppet'),
            ),
          ),
        ]),
      ];
    case Maneuver.yangtze:
      return [
        play(const [
          Effect(EffectType.damage, selector: home, amount: 5),
          Effect(
            EffectType.reinforce,
            token: 'china.militia',
            amount: 5,
            destination: Destination.frontFirst,
            adjust: Adjustment(attack: 2, absolute: true),
          ),
        ]),
      ];
    case Maneuver.nation:
      return [
        passive(Passive.autoDraw, n: 5),
        play(const [
          Effect(
            EffectType.modifyCards,
            zone: Zone.deck,
            adjust: Adjustment(cost: -1, attack: 1),
          ),
        ]),
      ];
    case Maneuver.rise:
      return [
        passive(Passive.autoDraw, n: 12),
        play(const [
          draw,
          Effect(
            EffectType.volley,
            selector: enemies,
            amountFrom: Formula(Metric.casualties, side: Allegiance.any),
          ),
        ]),
      ];
    case Maneuver.united:
      return [
        play(const [
          Effect(EffectType.buff, selector: allies, amount: 2, defense: 2),
          Effect(EffectType.grant, selector: allies, trait: Trait.blitz),
          Effect(EffectType.setOperation, selector: all, amount: 0),
        ]),
      ];
    case Maneuver.flood:
      return [
        play(const [
          Effect(EffectType.suppress, selector: all),
          Effect(
            EffectType.volley,
            selector: Selector(Target.all, includeHq: true),
            amount: 6,
          ),
          Effect(
            EffectType.modifyCards,
            selector: away,
            match: CardFilter(family: Family.nonCounter),
            adjust: Adjustment(cost: 1, operation: 2),
          ),
        ]),
      ];
    case Maneuver.cadre:
      return [
        play(const [
          Effect(EffectType.buff, amount: 4),
        ], when: const Check(Predicate.unitCount, compare: Compare.equal)),
        Ability(Trigger.smokeLifted, const [
          Effect(EffectType.protect),
          Effect(EffectType.grant, trait: Trait.guard),
        ]),
      ];
    case Maneuver.sichuan:
      return [
        passive(Passive.extraAttack),
        play([Effect(EffectType.fight, selector: manual())]),
      ];
    case Maneuver.liu:
      return [passive(Passive.priorityTarget)];
    case Maneuver.supportML:
      return [
        play([Effect(EffectType.pin, selector: manual())]),
        death(
          const [
            Effect(
              EffectType.reinforce,
              origin: CopySource.self,
              adjust: Adjustment(
                absolute: true,
                attack: 2,
                health: 1,
                grant: Trait.blitz,
              ),
            ),
          ],
          when: Group(Junction.not, const [
            Check(Predicate.cardTrait, trait: Trait.blitz),
          ]),
        ),
      ];
    case Maneuver.puppet:
      return [
        passive(Passive.deployOnDraw),
        passive(Passive.fixedAttack),
        passive(Passive.cannotAttack),
        passive(Passive.cannotDiscard),
        Ability(Trigger.turnStart, const [
          Effect(EffectType.buff, amount: 0, defense: -2),
        ]),
        death(const [Effect(EffectType.damage, selector: home)]),
      ];
    case Maneuver.pk36:
      return [
        Ability(Trigger.resistance, const [
          Effect(
            EffectType.split,
            selector: enemies,
            amountFrom: Formula(Metric.attackSum),
          ),
        ]),
        death(const [
          Effect(
            EffectType.create,
            origin: CopySource.self,
            adjust: Adjustment(attack: -2, health: -2),
          ),
        ]),
      ];
    case Maneuver.firepower:
      return [
        play(const [
          Effect(
            EffectType.randomReward,
            selector: Selector(Target.randomAlly),
            defense: 1,
            traits: [
              Trait.blitz,
              Trait.guard,
              Trait.ambush,
              Trait.doubleStrike,
              Trait.shock,
              Trait.armor,
              Trait.mobilize,
            ],
            repeat: Formula(Metric.attackLead),
          ),
        ]),
      ];
    case Maneuver.speed:
      return [
        Ability(Trigger.refill, const [
          Effect(EffectType.orderDiscount),
        ], lifetime: Lifetime.ongoing),
      ];
    case Maneuver.will:
      const gifts = [
        (5, 4, Trait.doubleStrike),
        (3, 3, Trait.guard),
        (2, 2, Trait.ambush),
        (1, 1, Trait.shock),
      ];
      return [
        play([
          for (final (i, (power, health, trait)) in gifts.indexed) ...[
            Effect(
              EffectType.buff,
              selector: Selector(Target.allAllies, skip: i, take: 1),
              amount: power,
              defense: health,
            ),
            Effect(
              EffectType.grant,
              selector: const Selector(Target.previous),
              trait: trait,
            ),
          ],
        ]),
      ];
    case Maneuver.sacrifice:
      return [
        play([
          Effect(EffectType.destroy, selector: choice!),
          const Effect(
            EffectType.select,
            selector: Selector(Target.allEnemies, take: 2, shuffled: true),
          ),
          const Effect(
            EffectType.volley,
            selector: Selector(Target.previous),
            amountFrom: Formula(Metric.targetTotal, divisor: 2),
          ),
        ]),
      ];
    case Maneuver.spark:
      return [
        play(const [
          Effect(
            EffectType.control,
            selector: Selector(
              Target.manual,
              side: Allegiance.enemy,
              radius: 2,
            ),
          ),
          Effect(
            EffectType.adjustUnit,
            selector: Selector(Target.previous),
            adjust: Adjustment(absolute: true, attack: 3, health: 3),
          ),
        ]),
      ];
    case Maneuver.international:
      return [
        play([
          shuffle('sphere', to: away),
          const Effect(
            EffectType.adjustUnit,
            selector: Selector(
              Target.allAllies,
              where: CardFilter(nation: 'china'),
            ),
            adjust: Adjustment(operation: -1),
          ),
        ]),
        Ability(Trigger.turnEnd, const [
          Effect(
            EffectType.discard,
            selector: away,
            zone: Zone.deck,
            match: CardFilter(id: 'china.sphere'),
          ),
        ], lifetime: Lifetime.turn),
      ];
    case Maneuver.base:
      return [
        play(const [
          Effect(
            EffectType.discover,
            key: 'base',
            amount: 3,
            match: CardFilter(nation: 'china', rarity: Rarity.elite),
          ),
        ]),
      ];
    case Maneuver.allied:
      return [
        passive(Passive.research),
        play(const [
          Effect(
            EffectType.discover,
            key: 'allied',
            amount: 3,
            match: CardFilter(
              nation: 'china',
              minCost: 7,
              family: Family.nonCounter,
            ),
          ),
        ]),
      ];
    case Maneuver.distance:
      const n = Formula(Metric.sharedCapacity);
      return [
        play([
          const Effect(EffectType.capacity, amount: 4),
          const Effect(EffectType.capacity, amount: 4, selector: away),
          Effect(
            EffectType.buff,
            selector: choice!,
            amountFrom: n,
            defenseFrom: n,
          ),
          const Effect(
            EffectType.discover,
            key: 'distance',
            amount: 3,
            match: CardFilter(nation: 'china', kind: CardKind.order),
          ),
        ]),
      ];
    case Maneuver.mao:
      return [
        play(const [
          Effect(
            EffectType.modifyCards,
            match: resistance,
            adjust: Adjustment(resistance: 1),
            traits: [
              Trait.guard,
              Trait.ambush,
              Trait.doubleStrike,
              Trait.blitz,
            ],
          ),
          resist,
        ]),
      ];
    case Maneuver.youth:
      return [
        passive(Passive.visible),
        passive(Passive.discount),
        play(const [
          Effect(EffectType.select, selector: Selector(Target.manual)),
          Effect(EffectType.erase, selector: Selector(Target.matching)),
          Effect(
            EffectType.reinforce,
            selector: Selector(Target.manual),
            origin: CopySource.chosen,
            amount: 2 * laneSize,
            destination: Destination.supportFirst,
            adjust: Adjustment(absolute: true, operation: 0),
          ),
        ]),
      ];
    case Maneuver.solidarity:
      return [
        play(const [
          Effect(
            EffectType.suppress,
            selector: Selector(Target.allEnemies, maxAttack: 5),
          ),
        ]),
        Ability(
          Trigger.death,
          const [Effect(EffectType.destroyCapacity)],
          lifetime: Lifetime.granted,
          bearer: const Selector(Target.previous),
        ),
      ];
    case Maneuver.rail:
      return [
        play(const [
          Effect(
            EffectType.select,
            selector: Selector(Target.allEnemies, lane: Lane.front),
          ),
          Effect(
            EffectType.destroy,
            selector: Selector(
              Target.allAllies,
              where: CardFilter(family: Family.land),
              union: true,
            ),
          ),
        ]),
      ];
    case Maneuver.azure:
      const filter = CardFilter(id: 'china.yamamoto', external: true);
      return [
        play(const [
          Effect(
            EffectType.destroy,
            selector: Selector(
              Target.all,
              where: CardFilter(family: Family.air),
            ),
          ),
          Effect(EffectType.discard, amount: handLimit, match: filter),
          Effect(
            EffectType.discard,
            selector: away,
            amount: handLimit,
            match: filter,
          ),
        ]),
      ];
    case Maneuver.yellowRiver:
      const protect = Effect(EffectType.immunity, selector: home);
      return [
        play(const [
          resist,
          Effect(EffectType.destroy, selector: foes),
          protect,
        ]),
        Ability(
          Trigger.refill,
          const [protect],
          lifetime: Lifetime.next,
          stackLimit: 1,
        ),
        play(const [
          Effect(EffectType.reinforce, token: 'china.pat', amount: 2),
        ]),
      ];
    case Maneuver.mines:
      return [
        Ability(Trigger.enemyMarch, const [
          Effect(EffectType.volley, selector: enemies, amount: 2),
          Effect(EffectType.destroyCapacity),
        ], lifetime: Lifetime.next),
      ];
    case Maneuver.yunnan:
      return [
        death(const [Effect(EffectType.credits)]),
        death(
          const [
            Effect(
              EffectType.create,
              origin: CopySource.self,
              adjust: Adjustment(
                absolute: true,
                attack: 5,
                health: 7,
                grant: Trait.veteran,
              ),
            ),
          ],
          when: Group(Junction.not, const [
            Check(Predicate.cardTrait, trait: Trait.veteran),
          ]),
        ),
      ];
    case Maneuver.wang:
      return [
        play(const [
          Effect(
            EffectType.redeploy,
            selector: all,
            token: 'china.puppet',
            farewell: Farewell.front,
          ),
        ]),
      ];
    case Maneuver.conference:
      return [
        play(const [
          Effect(EffectType.buff, selector: allies, amount: 2, defense: 2),
        ]),
        Ability(
          Trigger.death,
          const [Effect(EffectType.distribute, selector: enemies)],
          lifetime: Lifetime.granted,
          bearer: allies,
        ),
      ];
    case Maneuver.war:
      return [
        play(const [Effect(EffectType.setDefense, selector: home, amount: 15)]),
        play(
          const [Effect(EffectType.setDefense, selector: away, amount: 8)],
          when: const Check(
            Predicate.nation,
            key: 'japan',
            side: Allegiance.enemy,
          ),
        ),
        Ability(Trigger.deploy, const [
          Effect(EffectType.setDefense, selector: away, amount: 15),
        ], branch: Branch.fallback),
      ];
    case Maneuver.victory:
      return [
        Ability(
          Trigger.enemyHqHurt,
          const [
            Effect(EffectType.buff, selector: home, amount: 0, defense: 3),
          ],
          lifetime: Lifetime.turn,
          condition: count(const Formula(Metric.eventAmount), 3),
        ),
      ];
    case Maneuver.zhang:
      const infantry = CardFilter(kind: CardKind.infantry);
      const cheaper = Adjustment(cost: -1, operation: -1);
      return [
        play(const [
          Effect(
            EffectType.modifyCards,
            zone: Zone.both,
            match: infantry,
            adjust: cheaper,
          ),
          Effect(
            EffectType.adjustUnit,
            selector: Selector(Target.allAllies, where: infantry),
            adjust: cheaper,
          ),
        ]),
      ];
    case Maneuver.quiet:
      return [
        Ability(Trigger.enemyPlay, const [
          Effect(EffectType.cancel),
          Effect(
            EffectType.topDeck,
            selector: Selector(
              Target.allAllies,
              where: CardFilter(id: 'china.puppet'),
            ),
          ),
          Effect(EffectType.discard),
        ], condition: const Check(Predicate.kind, kind: CardKind.order)),
      ];
    case Maneuver.tooth:
      return [
        Ability(Trigger.beforeHqHurt, const [Effect(EffectType.redirect)]),
      ];
    case Maneuver.guerrilla:
      return [
        Ability(Trigger.refill, const [
          Effect(EffectType.credits, amount: -1),
          Effect(
            EffectType.reinforce,
            token: 'china.partisan',
            destination: Destination.frontFirst,
          ),
        ], lifetime: Lifetime.ongoing),
      ];
    case Maneuver.hundred:
      return [
        play(const [
          Effect(EffectType.buff, selector: allies, defense: 1),
          Effect(EffectType.quickAction, selector: allies, amount: 0),
        ]),
      ];
    case Maneuver.academy:
      return [
        play([
          Effect(
            EffectType.shuffleIn,
            token: 'china.zhou',
            extra: List.filled(6, 'china.partisan'),
          ),
        ]),
      ];
    case Maneuver.spy:
      return [
        play(const [
          Effect(
            EffectType.select,
            selector: Selector(Target.allEnemies, takeFrom: resCount),
          ),
          Effect(
            EffectType.duplicate,
            selector: Selector(
              Target.previous,
              where: CardFilter(minPrintedHealth: 2),
            ),
            destination: Destination.supportFirst,
            adjust: Adjustment(attack: 1, health: -1),
          ),
        ]),
      ];
    case Maneuver.german:
      return [
        passive(Passive.untargetable),
        Ability(Trigger.turnStart, const [
          Effect(
            EffectType.create,
            token: 'china.panzer',
            extra: ['china.panther'],
          ),
          Effect(
            EffectType.shuffleIn,
            token: 'china.kvStudy',
            extra: ['china.kvUpgrade'],
          ),
        ]),
      ];
    case Maneuver.wan:
      const sacrifice = Effect(
        EffectType.destroy,
        selector: Selector(Target.allAllies, trait: Trait.resistance),
      );
      const destination = Selector(
        Target.manual,
        side: Allegiance.ally,
        includeHq: true,
        where: CardFilter(without: Trait.resistance),
      );
      const amount = Formula(Metric.previousCount, factor: 2);
      return [
        play(const [
          sacrifice,
          Effect(
            EffectType.buff,
            selector: destination,
            amount: 0,
            defenseFrom: amount,
          ),
        ], when: const Check(Predicate.kind, kind: CardKind.headquarters)),
        Ability(Trigger.deploy, const [
          sacrifice,
          Effect(
            EffectType.buff,
            selector: destination,
            amountFrom: amount,
            defenseFrom: amount,
          ),
        ], branch: Branch.fallback),
      ];
    case Maneuver.sphere:
      return [
        passive(Passive.holdUntil, n: handLimit),
        play(const [Effect(EffectType.victory)]),
      ];
    case Maneuver.tunnel:
      return [
        play(const [
          Effect(
            EffectType.scaleOperation,
            selector: foes,
            amount: 2,
            defense: 1,
          ),
        ]),
      ];
    case Maneuver.sunset:
      return [
        play([
          Effect(EffectType.damage, selector: choice!, amount: 12),
          const Effect(EffectType.discard, selector: away),
        ]),
        play([
          Effect(EffectType.damage, selector: choice, amount: 5),
          const Effect(EffectType.discard, selector: away),
        ], when: const Check(Predicate.targetNation, key: 'japan')),
      ];
  }
}
