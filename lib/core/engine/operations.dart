part of 'engine.dart';

/// Shared operations for the manuscript cards. All randomness advances the
/// match RNG. Snapshot targets by uid before starting a potentially nested hit.
extension _Operations on _Resolution {
  // A historic match may replay against the current catalogue. Only
  // introduce new state fields if these cards participate in that match.
  bool get tracking {
    if (!rules.cards.containsKey('china.hq')) return false;
    bool relevant(String id) => rules.resolve(id)?.faction == 'china';
    for (final p in [s.a, s.b]) {
      if (p.faction == 'china' ||
          p.campaign.keys.any((key) => !key.startsWith('mod:')) ||
          p.lastLoss != null ||
          p.hand.any(relevant) ||
          p.deck.any(relevant) ||
          p.secrets.any(relevant) ||
          p.discard.any(relevant)) {
        return true;
      }
    }
    return s.pieces.any((u) => relevant(u.cardId));
  }

  void track(Side side, String key, int value) {
    final p = s.player(side);
    final next = {...p.campaign, key: value}..removeWhere((_, v) => v == 0);
    player(side, p.copyWith(campaign: next));
  }

  void increment(Side side, String key, int value) =>
      track(side, key, s.player(side).count(key) + value);

  int roll(int max) {
    final (index, next) = XorShift32(s.rng).take(max);
    s = s.copyWith(rng: next.state);
    return index;
  }

  List<T> shuffled<T>(Iterable<T> data) {
    final (items, next) = XorShift32(s.rng).shuffle(data);
    s = s.copyWith(rng: next.state);
    return items;
  }

  List<Piece> troops([Side? side]) => s.pieces
      .where(
        (p) => (side == null || p.owner == side) && rules[p.cardId].kind.isUnit,
      )
      .toList();

  List<Piece> targetsOf(Side side, {bool orders = false}) => s.pieces
      .where((p) => p.owner == side && (!orders || !p.has(Trait.covert)))
      .toList();

  void strike(
    Iterable<Piece> group,
    int amount,
    int depth, {
    Piece? source,
    bool divide = false,
    CardDef? order,
  }) {
    final targets = group.toList();
    if (targets.isEmpty || amount <= 0 || finished) return;
    final per = divide ? amount ~/ targets.length : amount;
    final remainder = divide ? amount % targets.length : 0;
    hits(
      [
        for (final (i, p) in targets.indexed)
          if (per > 0 || i < remainder)
            (p, per + (i < remainder ? 1 : 0), source),
      ],
      depth,
      ignoreArmor: true,
      order: order,
    );
  }

  void strikeAll(Side side, int amount, int depth, {bool divide = false}) =>
      strike(targetsOf(side, orders: true), amount, depth, divide: divide);

  void destroy(Iterable<Piece> group, int depth, {Piece? source}) {
    if (finished) return;
    final batch = <(Piece, Piece?)>[];
    for (final p in group.toList()) {
      if (s.piece(p.uid) == null || !rules[p.cardId].kind.isUnit) continue;
      budget.spend(depth);
      final dead = p.copyWith(health: 0);
      replace(dead);
      batch.add((dead, source));
    }
    if (batch.isNotEmpty) settle(batch, depth);
  }

  // Removal deliberately bypasses death abilities and casualty counts.
  void erase(Iterable<Piece> group) {
    final ids = <int>{};
    for (final u in group) {
      if (!rules[u.cardId].kind.isUnit || s.piece(u.uid) == null) continue;
      ids.add(u.uid);
      discard(u.origin, u.cardId);
      events.add(
        GameEvent(
          EventType.death,
          source: u.uid,
          side: u.owner,
          slot: u.slot,
          cardId: u.cardId,
          code: 'remove',
        ),
      );
    }
    if (ids.isNotEmpty) remove(ids);
  }

  void applyTo(
    Piece unit,
    EffectType type,
    int depth, {
    Trait? trait,
    int amount = 1,
  }) {
    final live = s.piece(unit.uid);
    if (live != null && !finished) {
      affectUnit(
        Effect(type, trait: trait, amount: amount),
        live,
        _Context(unit.owner),
        depth,
      );
    }
  }

  void give(Piece unit, Trait trait, int depth) =>
      applyTo(unit, EffectType.grant, depth, trait: trait);
  void slots(Side side, int n, int depth) {
    if (n == 0 || finished) return;
    affectSide(
      Effect(
        n > 0 ? EffectType.capacity : EffectType.destroyCapacity,
        amount: n.abs(),
      ),
      side,
      depth,
    );
  }

  void setOperation(Piece unit, int value) {
    final current = s.piece(unit.uid);
    if (current == null) return;
    final c = rules[current.cardId];
    if (c.operation != value) {
      replace(current.copyWith(cardId: rules.variant(c, operation: value).id));
    }
  }

  int space(Side side, Lane lane) {
    if (lane == Lane.front && s.front != null && s.front != side) return 0;
    return laneSize -
        s.pieces.where((p) => p.owner == side && p.lane == lane).length;
  }

  Piece? summon(
    Side side,
    CardDef card,
    int depth, {
    Lane lane = Lane.support,
  }) {
    final n = space(side, lane);
    if (n == 0 || !card.kind.isUnit || finished) return null;
    final id = s.nextUid;
    deploy(side, card, laneSize - n, depth, lane: lane);
    return s.piece(id);
  }

  void muster(
    Side side,
    CardDef card,
    int amount,
    int depth, {
    bool frontFirst = false,
  }) {
    // Bound the number even if each recruit dies on entry and reopens a slot.
    for (final lane
        in frontFirst
            ? [Lane.front, Lane.support]
            : [Lane.support, Lane.front]) {
      final n = min(amount, space(side, lane));
      for (var i = 0; i < n && !finished; i++) {
        summon(side, card, depth, lane: lane);
      }
      amount -= n;
    }
  }

  void receive(Side side, String id) {
    if (finished || rules.resolve(id) == null) return;
    final p = s.player(side);
    if (p.handSize >= handLimit) {
      discard(side, id);
      events.add(GameEvent(EventType.overdraw, side: side, cardId: id));
    } else {
      final event = GameEvent(EventType.draw, side: side);
      player(side, p.withDraw(id, event));
      events.add(event);
    }
  }

  void shuffleIn(Side side, Iterable<String> ids) {
    final p = s.player(side);
    player(side, p.copyWith(deck: shuffled([...p.deck, ...ids])));
  }

  void changeCards(
    Side side,
    CardDef Function(CardDef) change, {
    bool deck = false,
    bool hand = true,
  }) {
    final p = s.player(side);
    String apply(String id) => change(rules[id]).id;
    player(
      side,
      p.copyWith(
        hand: hand ? p.hand.map(apply) : null,
        deck: deck ? p.deck.map(apply) : null,
      ),
    );
  }

  void drop(Side side, {bool all = false, String? only, CardFilter? match}) {
    final p = s.player(side);
    final options = [
      for (final (i, id) in p.hand.indexed)
        if (rules[id].maneuver != Maneuver.puppet &&
            !rules[id].hasPassive(Passive.cannotDiscard) &&
            fits(match, rules[id]) &&
            (only == null || RuleBook.printId(id) == only))
          i,
    ];
    if (options.isEmpty) return;
    final removed = all ? options.reversed : [options[roll(options.length)]];
    for (final i in removed) {
      player(side, s.player(side).withoutCard(i));
      discard(side, p.hand[i]);
    }
  }

  void search(Side side, bool Function(CardDef) match, int depth) {
    final p = s.player(side);
    final index = p.deck.indexWhere((id) => match(rules[id]));
    if (index < 0 || p.count('noDraw') != 0 || finished) return;
    final deck = p.deck.toList();
    final id = deck.removeAt(index);
    player(side, p.copyWith(deck: [id, ...deck]));
    draw(side, 1, depth);
  }

  void setDefense(Piece unit, int value) {
    if (!finished) boost(unit, 0, value - unit.health);
  }
}
