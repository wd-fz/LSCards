part of 'engine.dart';

extension _Orders on _Resolution {
  void resolveOrder(Maneuver rule, _Context ctx, int depth) {
    final side = ctx.side;
    final enemy = side.other;
    final home = hq(side);
    final away = hq(enemy);
    final target = ctx.chosen == null ? null : s.piece(ctx.chosen!);
    // Orders cannot locate or affect face-down units, even through a sweep.
    final field = troops().where((p) => !p.has(Trait.covert)).toList();
    final own = field.where((p) => p.owner == side).toList();
    final foes = field.where((p) => p.owner == enemy).toList();
    final option = ctx.option;
    CardDef china(String name) => rules['china.$name'];
    CardKind kind(Piece p) => rules[p.cardId].kind;
    bool tank(Piece p) =>
        kind(p) == CardKind.tank || activeRule(rules, p, Maneuver.division511);
    void hit(Iterable<Piece> targets, int amount, {bool divide = false}) =>
        strike(
          targets,
          amount,
          depth,
          cause: ctx.orderCard?.id,
          divide: divide,
        );
    void hitEnemy(int amount, {bool divide = false}) =>
        hit(targetsOf(enemy, orders: true), amount, divide: divide);
    void armyBuff(int a, int d) {
      for (final p in own) {
        boost(p, a, d);
      }
    }

    void spies(int n) => shuffleIn(enemy, List.filled(n, 'china.puppet'));
    void militiaLine() {
      final militia = rules.variant(
        china('militia'),
        cost: 0,
        grant: {Trait.blitz},
      );
      receive(side, militia.id);
      receive(side, militia.id);
      muster(side, militia, 2 * laneSize, depth);
    }

    switch (rule) {
      case Maneuver.firepower:
        int total(List<Piece> line) => line.fold(0, (n, p) => n + p.attack);
        final n = total(foes) - total(own);
        const traits = [
          Trait.blitz,
          Trait.guard,
          Trait.ambush,
          Trait.doubleStrike,
          Trait.shock,
          Trait.armor,
          Trait.mobilize,
        ];
        for (var i = 0; i < n && own.isNotEmpty; i++) {
          budget.spend(depth);
          final u = s.piece(own[roll(own.length)].uid)!;
          final possible = traits.where((t) => !u.has(t)).toList();
          if (possible.isEmpty || roll(2) == 0) {
            boost(u, 1, 1);
          } else {
            give(u, possible[roll(possible.length)], depth);
          }
        }
      case Maneuver.speed:
        track(side, 'speed', 1);
      case Maneuver.will:
        const benefits = [
          (5, 4, Trait.doubleStrike),
          (3, 3, Trait.guard),
          (2, 2, Trait.ambush),
          (1, 1, Trait.shock),
        ];
        for (final (i, u) in own.take(4).indexed) {
          final (a, d, t) = benefits[i];
          boost(u, a, d);
          give(u, t, depth);
        }
      case Maneuver.sacrifice:
        if (target == null) return;
        final amount = (target.attack + target.health) ~/ 2;
        destroy([target], depth);
        hit(
          shuffled(troops(enemy).where((p) => !p.has(Trait.covert))).take(2),
          amount,
        );
      case Maneuver.spark:
        if (target == null) return;
        final nearby = foes.where(
          (u) =>
              u.uid != target.uid &&
              u.lane == target.lane &&
              (target.slot - u.slot).abs() <= 2,
        );
        for (final p in [target, ...nearby]) {
          final current = s.piece(p.uid);
          if (current == null || !canTakeCommand(s, side, current)) continue;
          takeCommand(current, side);
          replace(s.piece(p.uid)!.copyWith(attack: 3, health: 3, maxHealth: 3));
        }
      case Maneuver.international:
        shuffleIn(enemy, ['china.sphere']);
        increment(side, 'sphere', 1);
        for (final u in own) {
          final c = rules[u.cardId];
          if (c.faction == 'china') setOperation(u, c.operation - 1);
        }
      case Maneuver.subvert:
        spies(3);
      case Maneuver.siege:
        if (target != null) hit([target], foes.length);
      case Maneuver.incident:
        for (final u in own) {
          replace(u.marked('steadfast', 1));
          give(u, Trait.mobilize, depth);
        }
        resist(side, depth);
        slots(side, 2, depth);
      case Maneuver.feint:
        slots(side, -1, depth);
        hitEnemy(s.player(side).count('lost') * 2, divide: true);
      case Maneuver.wave:
        militiaLine();
      case Maneuver.wuhan || Maneuver.purge:
        final limit = rule == Maneuver.wuhan ? 2 : 1;
        destroy(field.where((u) => u.traits.length <= limit), depth);
        if (rule == Maneuver.wuhan) {
          hit([hq(enemy)], troops(side).length);
        }
      case Maneuver.martyr:
        destroy(field, depth);
        if (finished) return;
        for (final seat in Side.values) {
          slots(seat, -6, depth);
          drop(seat, all: true);
          changeCards(
            seat,
            (c) => c.kind.isUnit
                ? rules.variant(
                    c,
                    attack: c.attack + 3,
                    grant: {if (seat == side) Trait.blitz},
                  )
                : c,
            hand: false,
            deck: true,
          );
        }
      case Maneuver.base ||
          Maneuver.brother ||
          Maneuver.research ||
          Maneuver.awaken ||
          Maneuver.expanded ||
          Maneuver.advanced ||
          Maneuver.chennault ||
          Maneuver.allied ||
          Maneuver.distance:
        if (rule == Maneuver.distance) {
          slots(side, 4, depth);
          slots(enemy, 4, depth);
          final n = min(s.player(side).capacity, s.player(enemy).capacity);
          if (target != null) boost(target, n, n);
        }
        if (option == null) return;
        final reward = rules[option];
        receive(
          side,
          rule == Maneuver.chennault
              ? rules.variant(reward, resistance: reward.resistance + 1).id
              : option,
        );
        if (rule == Maneuver.brother &&
            own.any((p) => tank(p) && rules[p.cardId].faction == 'china')) {
          receive(side, 'china.reinforce');
        }
      case Maneuver.bayonet || Maneuver.people:
        final n = rule == Maneuver.bayonet ? 3 : 4;
        destroy(field.where((p) => p.attack <= n), depth);
        if (rule == Maneuver.bayonet && !finished) {
          track(side, 'noDraw', -1);
          track(enemy, 'noDraw', -1);
        }
      case Maneuver.august:
        hit([away], home.health);
      case Maneuver.unite:
        setDefense(home, 2 * home.health);
      case Maneuver.wall:
        setDefense(home, 40);
        draw(side, 1, depth);
      case Maneuver.loyalty:
        if (target != null) {
          hit([target], s.player(side).count('casualties') + 3);
        }
      case Maneuver.mao:
        const gifts = [
          Trait.guard,
          Trait.ambush,
          Trait.doubleStrike,
          Trait.blitz,
        ];
        var count = 0;
        changeCards(side, (c) {
          if (c.resistance == 0) return c;
          final i = count++;
          return rules.variant(
            c,
            resistance: c.resistance + 1,
            grant: {if (i < gifts.length) gifts[i]},
          );
        });
        resist(side, depth);
      case Maneuver.youth:
        if (target == null) return;
        final card = rules.variant(rules[target.cardId], operation: 0);
        erase(
          field.where(
            (p) =>
                p.owner == target.owner &&
                RuleBook.printId(p.cardId) == RuleBook.printId(card.id),
          ),
        );
        muster(target.owner, card, 2 * laneSize, depth);
      case Maneuver.solidarity:
        for (final p in foes.where((p) => p.attack <= 5)) {
          applyTo(p, EffectType.suppress, depth);
          replace(s.piece(p.uid)!.marked('slotLoss', 1));
        }
      case Maneuver.redWill:
        final tank = summon(side, china('is2'), depth);
        if (tank != null) applyTo(tank, EffectType.pin, depth);
      case Maneuver.endless:
        final id = s.player(side).lastLoss;
        if (id == null) return;
        for (var i = 0; i < 4 && !finished; i++) {
          final copy = summon(side, rules[id], depth);
          if (copy != null && copy.attack >= 6) {
            applyTo(copy, EffectType.pin, depth);
          }
        }
      case Maneuver.pact:
        shuffleIn(side, List.filled(5, 'china.allied'));
        receive(side, 'china.allied');
      case Maneuver.production:
        final n = own.where((p) => p.lane == Lane.front).length;
        slots(side, n, depth);
        armyBuff(n, s.player(side).capacity >= 5 ? n : 0);
      case Maneuver.enlist:
        final militia = rules.variant(
          china('militia'),
          attack: 2,
          health: 3,
          grant: {Trait.blitz, Trait.guard},
        );
        shuffleIn(side, List.filled(8, militia.id));
      case Maneuver.rail:
        destroy([
          ...foes.where((p) => p.lane == Lane.front),
          ...own.where((p) => !kind(p).isAir),
        ], depth);
      case Maneuver.azure:
        destroy(field.where((p) => kind(p).isAir), depth);
        if (!finished) {
          for (final seat in Side.values) {
            drop(seat, all: true, only: 'china.yamamoto');
          }
        }
      case Maneuver.archive:
        if (target == null) return;
        for (final _ in own.where((p) => p.attack >= 4)) {
          final p = s.piece(target.uid);
          if (p == null || finished) break;
          hit([p], 4);
        }
      case Maneuver.hurrah:
        search(side, (c) => c.resistance > 0, depth);
        slots(side, 1, depth);
      case Maneuver.yellowRiver:
        resist(side, depth);
        destroy(troops(enemy).where((p) => !p.has(Trait.covert)), depth);
        if (finished) return;
        applyTo(home, EffectType.immunity, depth);
        track(side, 'shield', 1);
        for (var i = 0; i < 2; i++) {
          summon(side, china('pat'), depth);
        }
      case Maneuver.mines:
        increment(side, 'mines', 1);
      case Maneuver.raid:
        if (target != null && rules[target.cardId].cost <= 1) {
          destroy([target], depth);
        }
      case Maneuver.wang:
        // Replace each unit on its original line, then run only front deaths.
        final front = field.where((p) => p.lane == Lane.front).toList();
        erase(field);
        for (final p in field) {
          summon(p.owner, china('puppet'), depth, lane: p.lane);
        }
        for (final p in front) {
          if (finished) return;
          fire(p, Trigger.death, depth: depth);
          lastWords(p, depth);
        }
      case Maneuver.conference:
        for (final p in own) {
          final u = boost(p, 2, 2);
          replace(u.marked('salvo', u.mark('salvo') + 1));
        }
      case Maneuver.flood:
        for (final u in field) {
          applyTo(u, EffectType.suppress, depth);
        }
        hit(s.pieces.where((p) => !p.has(Trait.covert)), 6);
        if (!finished) {
          changeCards(
            enemy,
            (c) => c.kind == CardKind.counter
                ? c
                : rules.variant(
                    c,
                    cost: c.cost + 1,
                    operation: c.kind.isUnit ? c.operation + 2 : 0,
                  ),
          );
        }
      case Maneuver.war:
        setDefense(home, 15);
        setDefense(away, s.player(enemy).faction == 'japan' ? 8 : 15);
      case Maneuver.fireOnMe:
        destroy(field, depth);
        draw(side, 1, depth);
      case Maneuver.victory:
        track(side, 'victory', 1);
      case Maneuver.zhang:
        CardDef cheaper(CardDef c) => c.kind == CardKind.infantry
            ? rules.variant(c, cost: c.cost - 1, operation: c.operation - 1)
            : c;
        changeCards(side, cheaper, deck: true);
        for (final p in own.where((p) => kind(p) == CardKind.infantry)) {
          replace(p.copyWith(cardId: cheaper(rules[p.cardId]).id));
        }
      case Maneuver.peoplesWar:
        if (target != null) boost(target, field.length, field.length);
      case Maneuver.cheer:
        resist(side, depth);
      case Maneuver.light:
        if (target == null) return;
        boost(target, -2, 3);
        give(target, Trait.resistance, depth);
        resist(target.owner, depth, only: target.uid);
      case Maneuver.guerrilla:
        increment(side, 'guerrillas', 1);
      case Maneuver.retaliate:
        spies(3);
        final n = s
            .player(enemy)
            .deck
            .where((id) => rules[id].maneuver == Maneuver.puppet)
            .length;
        hitEnemy(n, divide: true);
      case Maneuver.hundred:
        for (final u in own) {
          var p = boost(u, 1, 1);
          if (p.mark('op') == 0) {
            p = p.marked('op', rules[p.cardId].operation + 1);
          }
          if (!p.has(Trait.blitz)) p = p.marked('blitz', 1);
          replace(p);
          setOperation(p, 0);
          give(p, Trait.blitz, depth);
        }
      case Maneuver.academy:
        shuffleIn(side, ['china.zhou', ...List.filled(6, 'china.partisan')]);
      case Maneuver.unity:
        draw(side, 3, depth);
        if (!finished) increment(side, 'debt', 2);
      case Maneuver.inch:
        erase(field);
        supply(side, field.length);
      case Maneuver.spy:
        final n = min(10, own.where((u) => u.has(Trait.resistance)).length);
        for (var i = 0; i < n && i < foes.length && !finished; i++) {
          final c = rules[foes[i].cardId];
          if (c.health > 1) {
            muster(
              side,
              rules.variant(c, attack: c.attack + 1, health: c.health - 1),
              1,
              depth,
            );
          }
        }
      case Maneuver.curve:
        for (var i = 0; i < 4; i++) {
          receive(enemy, 'china.puppet');
        }
        spies(4);
      case Maneuver.wan:
        final victims = own.where((u) => u.has(Trait.resistance)).toList();
        destroy(victims, depth);
        final survivor = target == null ? null : s.piece(target.uid);
        if (survivor != null && !finished) {
          boost(
            survivor,
            kind(survivor).isUnit ? victims.length * 2 : 0,
            victims.length * 2,
          );
        }
      case Maneuver.yangtze:
        hit([home], 5);
        muster(
          side,
          rules.variant(china('militia'), attack: 2),
          5,
          depth,
          frontFirst: true,
        );
      case Maneuver.nation:
        changeCards(
          side,
          (c) => rules.variant(
            c,
            cost: c.cost - 1,
            attack: c.attack + (c.kind.isUnit ? 1 : 0),
          ),
          deck: true,
          hand: false,
        );
      case Maneuver.rise:
        draw(side, 1, depth);
        hitEnemy(s.a.count('casualties') + s.b.count('casualties'));
      case Maneuver.sphere:
        win(side);
      case Maneuver.joint:
        final types = {
          for (final u in own) kind(u),
          if (own.any(tank)) CardKind.tank,
        };
        if (target != null) boost(target, types.length, types.length);
      case Maneuver.tunnel:
        for (final u in foes) {
          setOperation(u, max(1, rules[u.cardId].operation * 2));
        }
      case Maneuver.sunset:
        if (target == null) return;
        final japan = s.player(target.owner).faction == 'japan';
        hit([target], 12);
        if (finished) return;
        drop(enemy);
        if (japan) {
          hit([hq(target.owner)], 5);
          if (!finished) drop(enemy);
        }
      case Maneuver.untilEnd:
        destroy(field, depth);
        hit([hq(side), hq(enemy)], 4);
        if (!finished) increment(enemy, 'skip', 2);
      case Maneuver.longWar:
        increment(side, 'income', 1);
        increment(enemy, 'income', -1);
      case Maneuver.united:
        for (final p in field) {
          if (p.owner == side) {
            boost(p, 2, 2);
            give(p, Trait.blitz, depth);
          }
          setOperation(p, 0);
        }
      case Maneuver.reinforce:
        receive(side, 'china.t34');
        draw(side, 1, depth);
      case Maneuver.kvStudy:
        receive(side, 'china.kv');
      case Maneuver.yamamoto:
        for (final p in own.where((p) => kind(p).isAir)) {
          boost(p, 2, 2);
        }
        draw(side, 1, depth);
      default:
        break;
    }
  }
}
