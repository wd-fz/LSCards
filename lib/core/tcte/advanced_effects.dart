part of '../engine/engine.dart';

extension _AdvancedEffects on _Resolution {
  /// Copies are encoded by RuleBook.variant, so a saved match or a second
  /// peer can reconstruct them without a mutable table of generated ids.
  CardDef adjusted(CardDef c, Adjustment? change) {
    if (change == null || c.kind == CardKind.headquarters) return c;
    int? value(int old, int? n) =>
        n == null ? null : (change.absolute ? n : old + n);
    final unit = c.kind.isUnit;
    final traits = <Trait>{
      if (unit && change.grant != null) change.grant!,
      if (unit && change.second != null) change.second!,
    };
    return rules.variant(
      c,
      cost: value(c.cost, change.cost),
      operation: unit ? value(c.operation, change.operation) : null,
      attack: unit ? value(c.attack, change.attack) : null,
      health: unit ? value(c.health, change.health) : null,
      resistance: unit ? value(c.resistance, change.resistance) : null,
      grant: traits,
    );
  }

  void enlist(Side side, CardDef c, Effect e, _Context ctx, int depth) {
    var remaining = e.amount;
    final lanes = switch (e.destination) {
      Destination.support => [Lane.support],
      Destination.front => [Lane.front],
      Destination.supportFirst => [Lane.support, Lane.front],
      Destination.frontFirst => [Lane.front, Lane.support],
    };
    for (final lane in lanes) {
      final count = min(remaining, space(side, lane));
      for (var i = 0; i < count && !finished; i++) {
        final uid = s.nextUid;
        summon(side, c, depth, lane: lane);
        if (s.nextUid > uid) ctx.previous.add(uid);
      }
      remaining -= count;
    }
  }

  void advancedSide(Effect e, Side side, _Context ctx, int depth) {
    final playerNow = s.player(side);
    switch (e.type) {
      case EffectType.create || EffectType.shuffleIn || EffectType.reinforce:
        final id = switch (e.origin) {
          CopySource.specified => e.token,
          CopySource.self => ctx.executing?.id,
          CopySource.lastLoss => playerNow.lastLoss,
          CopySource.chosen => ctx.selected?.cardId,
        };
        if (id == null) return;
        final card = adjusted(rules[id], e.adjust);
        if (card.kind == CardKind.headquarters) return;
        if (e.type == EffectType.shuffleIn) {
          // Do not permit runaway growth or repeated expensive reshuffles.
          final n = min(e.amount + e.extra.length, 256 - playerNow.deck.length);
          if (n <= 0) return;
          budget.spend(depth, n + playerNow.deck.length ~/ 16);
          shuffleIn(
            side,
            [
              ...List<String>.filled(e.amount, card.id),
              for (final id in e.extra) adjusted(rules[id], e.adjust).id,
            ].take(n),
          );
        } else if (e.type == EffectType.create) {
          for (var i = 0; i < e.amount && !finished; i++) {
            budget.spend(depth);
            final pick = e.extra.isEmpty ? 0 : roll(e.extra.length + 1);
            receive(
              side,
              pick == 0
                  ? card.id
                  : adjusted(rules[e.extra[pick - 1]], e.adjust).id,
            );
          }
        } else if (card.kind.isUnit) {
          enlist(side, card, e, ctx, depth);
        }
      case EffectType.discover:
        if (ctx.option != null) {
          receive(side, adjusted(rules[ctx.option!], e.adjust).id);
        }
      case EffectType.orderDiscount:
        track(side, 'discount', e.amount.clamp(0, creditLimit));
      case EffectType.victory:
        win(side);
      case EffectType.seek:
        for (var i = 0; i < e.amount && !finished; i++) {
          final before = s.player(side).deck;
          budget.spend(depth, 1 + before.length ~/ 16);
          search(side, (c) => fits(e.match, c), depth);
          if (identical(s.player(side).deck, before)) break;
        }
      case EffectType.discard:
        if (e.zone == Zone.deck) {
          final deck = playerNow.deck.toList();
          final removed = <String>[];
          budget.spend(depth, 1 + deck.length ~/ 16);
          deck.removeWhere((id) {
            if (removed.length >= e.amount || !fits(e.match, rules[id])) {
              return false;
            }
            removed.add(id);
            return true;
          });
          if (removed.isNotEmpty) {
            player(
              side,
              playerNow.copyWith(
                deck: deck,
                discard: [...playerNow.discard, ...removed],
              ),
            );
          }
        } else if (e.amount >= handLimit) {
          drop(side, all: true, match: e.match);
        } else {
          for (var i = 0; i < e.amount; i++) {
            budget.spend(depth);
            drop(side, match: e.match);
          }
        }
      case EffectType.modifyCards:
        final deck = e.zone != Zone.hand;
        budget.spend(depth, 1 + (deck ? playerNow.deck.length : 0));
        var changed = 0;
        changeCards(
          side,
          (card) {
            if (!fits(e.match, card)) return card;
            final copy = adjusted(card, e.adjust);
            if (!card.kind.isUnit || changed >= e.traits.length) return copy;
            return rules.variant(copy, grant: {e.traits[changed++]});
          },
          hand: e.zone != Zone.deck,
          deck: deck,
        );
      case EffectType.setCapacity:
        final delta = e.amount.clamp(0, creditLimit) - playerNow.capacity;
        slots(side, delta, depth);
      case EffectType.nextCredits:
        track(
          side,
          'nextCredits',
          (playerNow.count('nextCredits') + e.amount).clamp(
            -creditLimit,
            creditLimit,
          ),
        );
      case EffectType.income:
        track(
          side,
          'income',
          (playerNow.count('income') + e.amount).clamp(
            -creditLimit,
            creditLimit,
          ),
        );
      case EffectType.skipDraw:
        track(side, 'noDraw', -1);
      case EffectType.skipTurn:
        track(side, 'skip', (playerNow.count('skip') + e.amount).clamp(0, 3));
      default:
        throw StateError('Expected a commander operation');
    }
  }

  void advancedUnit(Effect e, Piece target, _Context ctx, int depth) {
    final origin = ctx.self;
    final self = origin == null ? null : s.piece(origin.uid);
    final unit = rules[target.cardId].kind.isUnit;
    switch (e.type) {
      case EffectType.setDefense || EffectType.setAttack:
        if (!unit && e.type == EffectType.setAttack) return;
        final changed = e.type == EffectType.setAttack
            ? boost(target, e.amount - target.attack, 0)
            : boost(target, 0, e.amount - target.health);
        if (changed.health <= 0) {
          settle([(changed, origin)], depth, order: ctx.orderCard);
        }
      case EffectType.adjustUnit:
        if (!unit) return;
        final a = e.adjust!;
        final current = rules[target.cardId];
        final nextId = a.operation == null && a.cost == null
            ? current.id
            : adjusted(
                current,
                Adjustment(
                  absolute: a.absolute,
                  cost: a.cost,
                  operation: a.operation,
                ),
              ).id;
        final power = a.attack == null
            ? target.attack
            : a.absolute
            ? a.attack!
            : target.attack + a.attack!;
        final health = a.health == null
            ? target.health
            : a.absolute
            ? a.health!
            : target.health + a.health!;
        final before = target.copyWith(cardId: nextId);
        final after = boost(
          before,
          power - target.attack,
          health - target.health,
        );
        if (after.health == 0) {
          settle([(after, origin)], depth, order: ctx.orderCard);
        } else if (a.absolute && a.health != null) {
          replace(after.copyWith(maxHealth: after.health));
        }
      case EffectType.quickAction:
        if (!unit) return;
        var next = target;
        if (next.mark('op') == 0) {
          next = next.marked('op', rules[next.cardId].operation + 1);
        }
        if (!next.has(Trait.blitz)) next = next.marked('blitz', 1);
        replace(next);
        setOperation(next, e.amount);
        give(next, Trait.blitz, depth);
      case EffectType.scaleOperation:
        if (unit) {
          setOperation(
            target,
            max(e.defense, rules[target.cardId].operation * e.amount),
          );
        }
      case EffectType.randomReward:
        if (!unit) return;
        final available = e.traits.where((t) => !target.has(t)).toList();
        if (available.isEmpty || roll(2) == 0) {
          boost(target, e.amount, e.defense);
        } else {
          give(target, available[roll(available.length)], depth);
        }
      case EffectType.setOperation:
        if (unit) setOperation(target, e.amount);
      case EffectType.triggerResistance:
        if (unit && target.has(Trait.resistance)) {
          resist(target.owner, depth, only: target.uid);
        }
      case EffectType.fight:
        if (self != null &&
            self.owner != target.owner &&
            rules[self.cardId].kind.isUnit) {
          exchange(expose(self), expose(target), depth);
        }
      case EffectType.duplicate:
        if (unit) {
          enlist(
            ctx.side,
            adjusted(rules[target.cardId], e.adjust),
            e,
            ctx,
            depth,
          );
        }
      case EffectType.pieceMark:
        final key = 'mod:${e.key}';
        replace(
          target.marked(key, (target.mark(key) + e.amount).clamp(0, 999)),
        );
      case EffectType.protect:
        if (unit) replace(target.marked('steadfast', 1));
      case EffectType.remember:
        if (self != null && unit && target.uid != self.uid) {
          replace(self.marked('target:${e.key}', target.uid));
        }
      default:
        throw StateError('Expected a board operation');
    }
  }

  void relocate(Effect e, List<Piece> options, _Context ctx, int depth) {
    final group = options.where((p) => rules[p.cardId].kind.isUnit).toList();
    if (group.isEmpty) return;
    if (e.type == EffectType.topDeck) {
      remove(group.map((u) => u.uid).toSet());
      for (final side in Side.values) {
        final owner = s.player(side);
        final cards = group.where((p) => p.origin == side).map((u) => u.cardId);
        if (cards.isEmpty) continue;
        player(side, owner.copyWith(deck: [...cards, ...owner.deck]));
      }
      return;
    }
    erase(group);
    ctx.previous = [];
    for (final old in group) {
      if (finished) return;
      final piece = summon(old.owner, rules[e.token!], depth, lane: old.lane);
      if (piece != null) ctx.previous.add(piece.uid);
    }
    if (e.farewell == Farewell.none) return;
    for (final old in group) {
      if (finished) return;
      if (e.farewell != Farewell.all && old.lane.name != e.farewell.name) {
        continue;
      }
      fire(old, Trigger.death, depth: depth);
      if (!finished && old.marks.isNotEmpty) {
        lastWords(old, depth);
        scheduled(Trigger.death, old.owner, depth, bearer: old);
      }
    }
  }
}
