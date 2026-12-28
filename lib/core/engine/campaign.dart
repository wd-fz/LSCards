part of 'engine.dart';

/// Effects that live across actions are recorded on the commander or on the
/// affected piece. Nothing here relies on a global clock or on UI state.
extension _Campaign on _Resolution {
  bool onDraw(Side side, String id, int depth) {
    final p = s.player(side);
    final rule = rules[id].maneuver;
    if ((rule == Maneuver.puppet ||
            rules[id].hasPassive(Passive.deployOnDraw)) &&
        space(side, Lane.support) > 0) {
      player(side, p.copyWith(deck: p.deck.skip(1)));
      summon(side, rules[id], depth + 1);
      return true;
    }
    final hold = rules[id].passives[Passive.holdUntil];
    if (rule == Maneuver.sphere || hold != null) {
      player(side, p.copyWith(deck: p.deck.skip(1)));
      if (p.handSize == (hold?.amount ?? handLimit) - 1) {
        receive(side, id);
      } else {
        discard(side, id);
      }
      return true;
    }
    return false;
  }

  void openCampaignTurn(Side side, {required bool grew}) {
    final p = s.player(side);
    final campaign = tracking;
    final automatic = rules.passiveKinds.contains(Passive.autoDraw);
    if (!campaign &&
        !automatic &&
        p.campaign.isEmpty &&
        !rules.customEvents.contains(Trigger.enemyGrowth)) {
      return;
    }
    if (p.count('speed') > 0) track(side, 'discount', 1);
    if (p.count('shield') > 0) {
      increment(side, 'shield', -1);
      applyTo(hq(side), EffectType.immunity, 1);
    }
    final credit =
        p.count('income') +
        p.count('nextCredits') -
        p.count('debt') -
        p.count('guerrillas');
    if (credit != 0) supply(side, credit);
    if (p.count('nextCredits') != 0) track(side, 'nextCredits', 0);
    if (p.count('debt') > 0) track(side, 'debt', 0);
    for (var i = 0; i < p.count('guerrillas') && !finished; i++) {
      muster(side, rules['china.partisan'], 1, 1, frontFirst: true);
    }
    if (finished) return;
    if (grew) gainedSlots(side);
    if (finished) return;
    if (p.count('noDraw') < 0) track(side, 'noDraw', 1);
    if (!campaign && !automatic) return;
    final turn = p.count('ownTurns') == 0
        ? (s.turn + 1) ~/ 2
        : p.count('ownTurns') + 1;
    track(side, 'ownTurns', turn);
    if (campaign && (turn == 5 || turn == 12)) {
      search(
        side,
        (card) =>
            card.maneuver == (turn == 5 ? Maneuver.nation : Maneuver.rise),
        1,
      );
    }
    if (automatic) {
      final ids = <String>{
        for (final id in s.player(side).deck)
          if (rules[id].passives[Passive.autoDraw]?.amount == turn)
            RuleBook.printId(id),
      };
      for (final id in ids) {
        if (finished) return;
        budget.spend(1, 1 + s.player(side).deck.length ~/ 16);
        search(side, (c) => RuleBook.printId(c.id) == id, 1);
      }
    }
  }

  void closeCampaignTurn(Side side) {
    final p = s.player(side);
    if (!tracking &&
        p.count('noDraw') != 1 &&
        p.count('discount') == 0 &&
        !rules.quickActions) {
      return;
    }
    for (final key in ['victory', 'discount', 'sunan']) {
      if (p.count(key) > 0) track(side, key, 0);
    }
    if (p.count('noDraw') == 1) track(side, 'noDraw', 0);
    if (p.count('sphere') > 0) {
      final enemy = s.player(side.other);
      final deck = enemy.deck.toList();
      for (var i = 0; i < p.count('sphere'); i++) {
        final index = deck.indexWhere(
          (id) =>
              rules[id].maneuver == Maneuver.sphere ||
              RuleBook.printId(id) == 'china.sphere',
        );
        if (index < 0) break;
        discard(side.other, deck.removeAt(index));
      }
      player(side.other, s.player(side.other).copyWith(deck: deck));
      track(side, 'sphere', 0);
    }
    for (final u in troops(side)) {
      if (u.mark('op') > 0) {
        setOperation(u, u.mark('op') - 1);
        var next = s.piece(u.uid)!.marked('op', 0);
        if (u.mark('blitz') != 0) {
          next = next
              .marked('blitz', 0)
              .copyWith(traits: next.traits.difference({Trait.blitz}));
        }
        replace(next);
      }
    }
  }

  void publicCards() {
    if ((!tracking && !rules.passiveKinds.contains(Passive.visible)) ||
        s.phase == Phase.mulligan) {
      return;
    }
    for (final side in Side.values) {
      final p = s.player(side);
      final known = {...p.revealed};
      for (final (i, id) in p.hand.indexed) {
        final m = rules[id].maneuver;
        if (m == Maneuver.august ||
            m == Maneuver.youth ||
            rules[id].hasPassive(Passive.visible)) {
          known.add(i);
        }
      }
      if (known.length > p.revealed.length) {
        player(side, p.copyWith(revealed: known));
      }
    }
  }

  void checkReinforcements() {
    if ((!tracking && !rules.passiveKinds.contains(Passive.autoDeploy)) ||
        finished ||
        s.phase != Phase.battle) {
      return;
    }
    for (final side in Side.values) {
      while (space(side, Lane.support) > 0 && !finished) {
        final p = s.player(side);
        final units = troops(side);
        final i = p.hand.indexWhere((id) {
          final c = rules[id];
          if (c.maneuver == Maneuver.armed) {
            return units.where((u) => u.has(Trait.resistance)).length >= 4;
          }
          final passive = c.passives[Passive.autoDeploy];
          return passive != null &&
              units
                      .where(
                        (u) => fits(passive.match, rules[u.cardId], piece: u),
                      )
                      .length >=
                  passive.amount;
        });
        if (i < 0) break;
        player(side, p.withoutCard(i));
        summon(side, rules[p.hand[i]], 1);
      }
    }
  }

  // Match only the newest eligible counter. Reuse the same hidden hand-slot
  // bookkeeping as ordinary enemy-play and enemy-attack reactions.
  bool reveal(Side side, Maneuver rule, {Piece? source}) {
    if (side == s.active || finished) return false;
    final p = s.player(side);
    final i = p.secrets.lastIndexWhere((id) => rules[id].maneuver == rule);
    if (i < 0) return false;
    final id = p.secrets[i];
    final next = p.revealCounter(i);
    final held = next.secrets.fold(0, (sum, id) => sum + rules[id].cost);
    player(side, next.copyWith(coveredCost: min(next.coveredCost, held)));
    discard(side, id);
    events.add(
      GameEvent(EventType.reveal, side: side, cardId: id, source: source?.uid),
    );
    return true;
  }

  void gainedSlots(Side side, {int gained = 1, int depth = 0}) {
    final audience = s.pieces;
    reaction(Trigger.enemyGrowth, side.other, depth, value: gained);
    if (finished) return;
    if (reveal(side.other, Maneuver.parity)) {
      final p = s.player(side.other);
      final target = s.player(side).capacity;
      player(side.other, p.copyWith(capacity: target));
      events.add(
        GameEvent(
          EventType.capacity,
          side: side.other,
          value: target - p.capacity,
        ),
      );
    }
    announce(
      null,
      Trigger.enemyGrowth,
      side,
      depth,
      value: gained,
      audience: audience,
    );
  }

  void quiet(Side side) {
    final puppets = troops(side)
        .where(
          (p) =>
              rules[p.cardId].maneuver == Maneuver.puppet ||
              RuleBook.printId(p.cardId) == 'china.puppet',
        )
        .toList();
    if (puppets.isNotEmpty) {
      remove(puppets.map((p) => p.uid).toSet());
      final now = s.player(side);
      player(
        side,
        now.copyWith(deck: [for (final p in puppets) p.cardId, ...now.deck]),
      );
    }
    drop(side);
  }

  void onMarch(Piece mover) {
    final side = mover.owner.other;
    final audience = s.pieces;
    reaction(Trigger.enemyMarch, side, 0, source: mover);
    if (finished || s.piece(mover.uid) == null) return;
    if (reveal(side, Maneuver.zhou, source: mover)) {
      final n = min(space(side, Lane.support), rules[mover.cardId].operation);
      for (var i = 0; i < n; i++) {
        summon(side, rules['china.intelligence'], 1);
      }
    }
    if (s.player(side).count('mines') > 0) {
      increment(side, 'mines', -1);
      strikeAll(mover.owner, 2, 1);
      slots(side, -1, 1);
    }
    for (final gun in troops(side)) {
      final live = s.piece(mover.uid);
      if (live == null || finished) return;
      if (activeRule(rules, gun, Maneuver.mountainGun)) {
        strike([live], 1, 1, source: gun);
      }
    }
    announce(
      Trigger.allyMarch,
      Trigger.enemyMarch,
      mover.owner,
      0,
      source: mover,
      audience: audience,
    );
  }

  void smokeLifted(Piece unit, {int depth = 0}) {
    if (rules[unit.cardId].listens(Trigger.smokeLifted)) {
      fire(unit, Trigger.smokeLifted, source: unit, depth: depth + 1);
      if (finished || s.piece(unit.uid) == null) return;
      unit = s.piece(unit.uid)!;
    }
    if (!activeRule(rules, unit, Maneuver.cadre)) return;
    replace(unit.marked('steadfast', 1));
    give(unit, Trait.guard, 1);
  }

  void resist(Side side, int depth, {int? only}) {
    for (final old in troops(side)) {
      if (finished) return;
      final u = s.piece(old.uid);
      if (u == null ||
          u.owner != side ||
          u.resistance == 0 ||
          only != null && u.uid != only) {
        continue;
      }
      budget.spend(depth);
      if (troops(side).any((v) => v.uid != u.uid && v.has(Trait.resistance))) {
        boost(u, 0, u.resistance, code: Trait.resistance.name);
      } else {
        hits([(u, u.resistance, u)], depth + 1, ignoreArmor: true, fixed: true);
      }
      onResistance(side, depth + 1, source: u);
    }
  }

  void onResistance(Side side, int depth, {Piece? source}) {
    final audience = s.pieces;
    for (final original in troops(side)) {
      if (finished) return;
      final p = s.piece(original.uid);
      if (p == null || !activeRule(rules, p, Maneuver.pk36)) continue;
      final power = troops(side).fold(0, (n, u) => n + u.attack);
      strike(targetsOf(side.other), power, depth, source: p, divide: true);
    }
    announce(
      Trigger.resistance,
      null,
      side,
      depth,
      source: source,
      excludeSource: false,
      value: source?.resistance ?? 0,
      audience: audience,
    );
  }

  void lastWords(Piece piece, int depth) {
    final side = piece.owner;
    if (piece.mark('slotLoss') > 0) slots(side, -1, depth);
    for (var i = 0; i < piece.mark('salvo') && !finished; i++) {
      final targets = targetsOf(side.other);
      strike([targets[roll(targets.length)]], 1, depth, source: piece);
    }
  }
}
