part of 'engine.dart';

extension _Conversion on _Resolution {
  void convert(Effect effect, _Context ctx, int depth) {
    final into = rules[effect.token!];
    if (!effect.scope.board) {
      _convertCards(effect, into, ctx, depth);
      return;
    }

    // Snapshot the formation once. A converted neighbour must not become a
    // second centre, and an order cannot reach covert neighbours indirectly.
    final centres = targets(
      effect.selector,
      ctx,
    ).where((p) => rules[p.cardId].kind.isUnit).toList();
    final ids = <int>{
      for (final u in centres) u.uid,
      if (effect.scope == ConvertScope.formation)
        for (final piece in s.pieces)
          if (centres.any((u) => u.adjacent(piece))) piece.uid,
    };
    for (final id in ids) {
      budget.spend(depth);
      final p = s.piece(id);
      if (p == null ||
          !rules[p.cardId].kind.isUnit ||
          !into.kind.isUnit ||
          (ctx.order && p.has(Trait.covert))) {
        continue;
      }

      // A conversion is neither a death nor a new deployment. Keep identity,
      // control and this turn's spent actions, but rebuild the printed body.
      unlinkPartners({id});
      final next =
          Piece.deploy(
            id,
            p.owner,
            into,
            p.slot,
            origin: p.origin,
            fresh: p.fresh,
          ).copyWith(
            lane: p.lane,
            moved: p.moved,
            attacks: p.attacks,
            ambushUsed: p.ambushUsed,
          );
      replace(next);
      final hidden = next.has(Trait.covert);
      events.add(
        GameEvent(
          EventType.convert,
          source: id,
          side: p.owner,
          code: 'unit',
          cardId: hidden ? null : next.cardId,
          exposed: hidden ? null : next,
        ),
      );
    }
  }

  void _convertCards(Effect effect, CardDef into, _Context ctx, int depth) {
    final mode = effect.scope;
    final owner = effect.selector.side == Allegiance.enemy
        ? ctx.side.other
        : ctx.side;
    final p = s.player(owner);
    // Only unarmed hand cards participate. A revealed position follows its
    // replacement, including a slot next to an unrevealed countermeasure.
    final cards = (mode.hand ? p.hand : p.deck).toList();
    if (cards.isEmpty || into.kind == CardKind.headquarters) return;
    final chosen = ctx.held;
    final positions = <int>[];
    if (mode == ConvertScope.chosenHand) {
      if (owner != ctx.side ||
          chosen == null ||
          chosen < 0 ||
          chosen >= cards.length) {
        return;
      }
      positions.add(chosen);
    } else if (mode.random) {
      var rng = XorShift32(s.rng);
      final pool = List.generate(cards.length, (i) => i);
      for (var n = 0; n < effect.amount && pool.isNotEmpty; n++) {
        final (index, next) = rng.take(pool.length);
        rng = next;
        positions.add(pool.removeAt(index));
      }
      s = s.copyWith(rng: rng.state);
    } else {
      final length = mode == ConvertScope.topDeck
          ? min(effect.amount, cards.length)
          : cards.length;
      for (var i = 0; i < length; i++) {
        positions.add(i);
      }
    }
    for (final i in positions) {
      budget.spend(depth);
      cards[i] = into.id;
    }
    player(
      owner,
      mode.hand ? p.copyWith(hand: cards) : p.copyWith(deck: cards),
    );
    // No names, positions, or private pile contents in the public stream.
    events.add(
      GameEvent(
        EventType.convert,
        side: owner,
        code: mode.hand ? 'hand' : 'deck',
        value: positions.length,
      ),
    );
  }
}
