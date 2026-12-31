part of 'forecast.dart';

/// The historic faction pack has built-in orders in addition to declarative
/// effects. Project only the public part of their resolution. In particular,
/// an enemy deck, the next draw and the RNG are never available here.
extension _OrderForecast on _Forecast {
  void specialOrder(Maneuver rule) {
    final target = chosen;
    final home = headquarters(side);
    final away = headquarters(side.other);
    final board = field.values.where((p) => available(p) && unit(p)).toList();
    final allies = board.where((p) => p.owner == side).toList();
    final enemies = board.where((p) => p.owner != side).toList();
    final opposing = field.values
        .where((p) => available(p) && p.owner != side)
        .toList();

    void destroy(Iterable<Piece> victims) {
      for (final p in victims) {
        hit(p, 0, destroy: true);
      }
    }

    switch (rule) {
      case Maneuver.will:
        const gains = [(5, 4), (3, 3), (2, 2), (1, 1)];
        for (final (index, p) in allies.take(gains.length).indexed) {
          boost(p, gains[index].$1, gains[index].$2);
        }
      case Maneuver.hundred || Maneuver.conference || Maneuver.united:
        final amount = rule == Maneuver.hundred ? 1 : 2;
        for (final p in allies) {
          boost(p, amount, amount);
        }
      case Maneuver.production:
        final n = allies.where((p) => p.lane == Lane.front).length;
        for (final p in allies) {
          boost(p, n, view.me.capacity + n >= 5 ? n : 0);
        }
      case Maneuver.distance:
        final n = min(
          creditLimit,
          min(view.me.capacity, view.opponent.capacity) + 4,
        );
        if (target != null) boost(target, n, n);
      case Maneuver.firepower:
        int total(List<Piece> army) => army.fold(0, (n, p) => n + p.attack);
        if (total(enemies) > total(allies)) {
          _maybeBuff.addAll(allies.map((p) => p.uid));
        }
      case Maneuver.peoplesWar:
        if (target != null) boost(target, board.length, board.length);
      case Maneuver.joint:
        final kinds = {
          for (final p in allies) rules[p.cardId].kind,
          if (allies.any((p) => countsAsTank(rules, p))) CardKind.tank,
        };
        if (target != null) boost(target, kinds.length, kinds.length);
      case Maneuver.unite:
        if (home != null) boost(home, 0, home.health);
      case Maneuver.wall:
        if (home != null) boost(home, 0, 40 - home.health);
        draw(side, 1);
      case Maneuver.unity:
        draw(side, 3);
      case Maneuver.reinforce:
        // The generated T-34 takes up a hand slot before the deck draw.
        draw(side, 1, reserved: 1);
      case Maneuver.yamamoto:
        for (final p in allies.where((u) => rules[u.cardId].kind.isAir)) {
          boost(p, 2, 2);
        }
        draw(side, 1);
      case Maneuver.sacrifice:
        if (target == null) return;
        hit(target, 0, destroy: true);
        // The two targets are guaranteed only if there are at most two.
        strike(
          enemies,
          enemies.length > 2 ? null : (target.attack + target.health) ~/ 2,
        );
      case Maneuver.siege:
        hit(target, enemies.length);
      case Maneuver.youth:
        // Replacement recruits may themselves be PK36s. Their number,
        // entry effects and firing order can change while filling the rows.
        if (target != null &&
            rules[target.cardId].resistance > 0 &&
            living(target.owner)
                .any((u) => activeRule(rules, u, Maneuver.pk36))) {
          strike(
            field.values.where((u) => u.owner != target.owner).toList(),
            null,
          );
        }
      case Maneuver.solidarity:
        for (final p in enemies.where((p) => p.attack <= 5)) {
          suppress(p);
        }
      case Maneuver.feint:
        // The order first consumes one of the player's permanent slots.
        final lost = view.me.lostSlots + (view.me.capacity > 0 ? 1 : 0);
        strike(opposing, lost * 2, divide: true);
      case Maneuver.wuhan || Maneuver.purge:
        final limit = rule == Maneuver.wuhan ? 2 : 1;
        destroy(board.where((p) => p.traits.length <= limit));
        if (rule == Maneuver.wuhan) {
          hit(
            away,
            field.values
                .where((p) => p.health > 0 && p.owner == side && unit(p))
                .length,
          );
        }
      case Maneuver.martyr || Maneuver.fireOnMe:
        destroy(board);
        if (rule == Maneuver.fireOnMe) draw(side, 1);
      case Maneuver.bayonet || Maneuver.people:
        final threshold = rule == Maneuver.bayonet ? 3 : 4;
        destroy(board.where((p) => p.attack <= threshold));
      case Maneuver.august:
        hit(away, home?.health);
      case Maneuver.loyalty:
        hit(target, view.me.casualties + 3);
      case Maneuver.rail:
        destroy(enemies.where((p) => p.lane == Lane.front));
        destroy(allies.where((p) => !rules[p.cardId].kind.isAir));
      case Maneuver.azure:
        destroy(board.where((p) => rules[p.cardId].kind.isAir));
      case Maneuver.archive:
        for (final _ in allies.where((p) => p.attack >= 4)) {
          hit(target, 4);
        }
      case Maneuver.raid:
        if (target != null && rules[target.cardId].cost <= 1) {
          hit(target, 0, destroy: true);
        }
      case Maneuver.flood:
        for (final p in board) {
          suppress(p);
        }
        strike(field.values.where(available).toList(), 6);
      case Maneuver.war:
        if (home != null) boost(home, 0, 15 - home.health);
        if (away != null) {
          final defense = view.opponent.faction == 'japan' ? 8 : 15;
          boost(away, 0, defense - away.health);
        }
      case Maneuver.retaliate:
        // Even a yes/no test for an extra spy would disclose hidden cards.
        strike(opposing, null);
      case Maneuver.wan:
        final victims = allies.where((p) => p.has(Trait.resistance)).toList();
        destroy(victims);
        if (target != null) {
          boost(target, victims.length * 2, victims.length * 2);
        }
      case Maneuver.yangtze:
        hit(home, 5);
        reinforcements(5, 2);
      case Maneuver.wave:
        reinforcements(
          2 * laneSize,
          rules.resolve('china.militia')?.attack ?? 1,
        );
      case Maneuver.sphere:
        if (away != null) hit(away, away.health, fixed: true);
      case Maneuver.rise:
        draw(side, 1);
        strike(opposing, view.me.casualties + view.opponent.casualties);
      case Maneuver.sunset:
        hit(target, 12);
        if (target != null) {
          final owner = target.owner == side ? view.me : view.opponent;
          if (owner.faction == 'japan') hit(headquarters(target.owner), 5);
        }
      case Maneuver.untilEnd:
        destroy(board);
        hit(home, 4);
        hit(away, 4);
      case Maneuver.cheer ||
          Maneuver.mao ||
          Maneuver.incident ||
          Maneuver.yellowRiver:
        for (final p
            in field.values.where((p) => p.owner == side && unit(p)).toList()) {
          resistance(p);
        }
        if (rule == Maneuver.yellowRiver && !finished) {
          destroy(enemies);
          deathDamage();
          reinforcements(
            2,
            rules.resolve('china.pat')?.attack ?? 2,
            supportOnly: true,
          );
        }
      case Maneuver.light:
        if (target == null) return;
        final boosted = target
            .boost(-2, 3)
            .copyWith(resistance: target.resistance + 1);
        field[target.uid] = boosted;
        resistance(boosted);
      default:
        break;
    }
  }

  Iterable<Piece> living(Side owner) =>
      field.values.where((u) => u.health > 0 && u.owner == owner && unit(u));

  // Only existing pieces have a card face. Add each recruit's attack to
  // successive PK36 bursts without creating new units or invoking scripts.
  void reinforcements(int count, int attack, {bool supportOnly = false}) {
    if (finished ||
        !living(side).any((u) => activeRule(rules, u, Maneuver.pk36))) {
      return;
    }
    int space(Lane lane) =>
        laneSize -
        field.values
            .where((p) => p.owner == side && p.lane == lane && p.health > 0)
            .length;
    final front = supportOnly || view.front == side.other
        ? 0
        : space(Lane.front);
    final total = min(count, space(Lane.support) + front);
    for (int i = 1; i <= total && !finished; i++) {
      resistanceFire(side, extraAttack: i * attack);
    }
  }

  void resistance(Piece original) {
    final p = field[original.uid];
    if (p == null || p.health <= 0 || p.resistance == 0 || finished) return;
    if (rules.definitions.containsKey(ScriptKeyword.resistanceId)) {
      hit(p, null);
      return;
    }
    if (!living(p.owner).any((u) => u.uid != p.uid && u.resistance > 0)) {
      hit(p, p.resistance, fixed: true);
    } else {
      field[p.uid] = p.boost(0, p.resistance);
    }
    resistanceFire(p.owner);
  }

  void resistanceFire(Side owner, {int extraAttack = 0}) {
    // Every surviving PK36 fires separately. Remove casualties before
    // distributing the next burst, keeping the engine's formation order.
    for (final _ in living(
      owner,
    ).where((u) => activeRule(rules, u, Maneuver.pk36)).toList()) {
      if (finished) return;
      final attack = living(owner)
          .fold<int>(extraAttack, (n, u) => n + u.attack);
      final targets = field.values
          .where((u) => u.owner != owner && u.health > 0)
          .toList();
      final hidden = view.pieces.any((u) => u.owner != owner && u.masked);
      strike(targets, hidden ? null : attack, divide: true);
      deathDamage();
    }
  }
}
