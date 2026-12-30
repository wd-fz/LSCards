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
        if (home != null) hit(home, home.health - 15, fixed: true);
        if (away != null) {
          final defense = view.opponent.faction == 'japan' ? 8 : 15;
          hit(away, away.health - defense, fixed: true);
        }
      case Maneuver.retaliate:
        // Even a yes/no test for an extra spy would disclose hidden cards.
        strike(opposing, null);
      case Maneuver.wan:
        destroy(allies.where((p) => p.has(Trait.resistance)));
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
          resolveDeaths();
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
      resolveDeaths();
    }
  }
}
