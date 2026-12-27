part of 'engine.dart';

extension _Combat on _Resolution {
  void fight(Attack action) {
    // 攻击宣告时翻开双方，之后才进入反制窗口。反制不会把牌翻回去。
    final original = expose(s.piece(action.unit)!);
    expose(s.piece(action.target)!);
    pay(original.owner, rules[original.cardId].operation);
    final declared = original.copyWith(
      attacks: original.attacks + 1,
      traits: original.traits.difference({Trait.smoke}),
    );
    replace(declared);
    if (original.has(Trait.smoke)) traitEvent(original, Trait.smoke, -1);

    // 宣告攻击即消耗行动次数并暴露烟幕。先反制，再结算攻击前能力。
    if (interrupt(
          Trigger.enemyAttack,
          source: declared,
          card: rules[declared.cardId],
          target: action.target,
        ) ||
        finished) {
      return;
    }
    final live = s.piece(action.unit);
    if (live == null ||
        live.owner != original.owner ||
        s.piece(action.target)?.owner != original.owner.other) {
      return;
    }
    fire(live, Trigger.beforeAttack, source: live, chosen: action.target);
    final a = s.piece(action.unit);
    final d = s.piece(action.target);
    if (a == null ||
        d == null ||
        finished ||
        a.owner != original.owner ||
        d.owner == a.owner) {
      return;
    }
    final reaction = returnFire(rules, a, d);

    if (a.has(Trait.shock)) {
      replace(a.copyWith(traits: a.traits.difference({Trait.shock})));
      traitEvent(a, Trait.shock, -1);
    }
    // 伏击先打一次。攻击者若已离场，绝不能再用旧快照补伤害。
    if (reaction == ReturnFire.ambush) {
      replace(d.copyWith(ambushUsed: true));
      events.add(GameEvent(EventType.retaliate, source: d.uid, target: a.uid));
      hits([(a, d.attack, d)], 0);
    }
    final attacker = s.piece(a.uid);
    final target = s.piece(d.uid);
    if (attacker == null ||
        target == null ||
        finished ||
        attacker.owner != original.owner ||
        attacker.owner == target.owner) {
      return;
    }
    events.add(GameEvent(EventType.attack, source: a.uid, target: d.uid));
    final strikeBack = reaction == ReturnFire.simultaneous;
    if (strikeBack) {
      events.add(GameEvent(EventType.retaliate, source: d.uid, target: a.uid));
    }
    // 普通交火同时扣血，致命一击不能抹去对方已经产生的反击。
    hits([
      (target, attacker.attack, attacker),
      if (strikeBack) (attacker, target.attack, target),
    ], 0);
  }

  void hits(
    List<(Piece, int, Piece?)> batch,
    int depth, {
    bool ignoreArmor = false,
    CardDef? order,
  }) {
    final damaged = <(Piece, Piece?)>[];
    for (final (target, raw, source) in batch) {
      budget.spend(depth);
      final amount = damageAfterArmor(target, raw, ignoreArmor: ignoreArmor);
      final after = target.copyWith(
        health: max(0, target.health - amount),
        traits: amount > 0 ? target.traits.difference({Trait.mobilize}) : null,
      );
      replace(after);
      events.add(
        GameEvent(
          EventType.damage,
          source: source?.uid,
          target: target.uid,
          side: target.owner,
          value: min(amount, target.health),
          code: target.immune && raw > 0 ? 'immune' : null,
        ),
      );
      if (amount > 0) {
        if (target.has(Trait.mobilize)) traitEvent(target, Trait.mobilize, -1);
        damaged.add((after, source));
      }
    }
    settle(damaged, depth, order: order);
  }

  void settle(List<(Piece, Piece?)> damaged, int depth, {CardDef? order}) {
    final dead = <int>{};
    for (final (piece, _) in damaged) {
      if (piece.health > 0) continue;
      if (rules[piece.cardId].kind == CardKind.headquarters) {
        win(piece.owner.other);
        return;
      }
      dead.add(piece.uid);
      discard(piece.origin, piece.cardId);
      events.add(
        GameEvent(
          EventType.death,
          side: piece.owner,
          source: piece.uid,
          cardId: piece.cardId,
          slot: piece.slot,
        ),
      );
    }
    // 先让所有阵亡单位离场并补位，再按伤害顺序处理亡计与受伤。
    final formation = s.pieces;
    if (dead.isNotEmpty) {
      remove(dead);
      // Credit only the source of this batch. A death effect starts a new
      // batch, even when the original order is still resolving.
      for (final (piece, source) in damaged) {
        if (!dead.contains(piece.uid) || piece.owner == s.active) continue;
        if (source != null) {
          if (source.owner == s.active && source.has(Trait.salvage)) {
            recover(piece, rules[source.cardId].faction);
          }
        } else if (order != null && order.traits.contains(Trait.salvage)) {
          recover(piece, order.faction);
        }
      }
    }
    for (final (piece, source) in damaged) {
      if (finished) return;
      if (dead.contains(piece.uid)) {
        fire(
          piece,
          Trigger.death,
          source: source,
          depth: depth + 1,
          neighbours: {for (final p in formation.where(piece.adjacent)) p.uid},
        );
      } else {
        final alive = s.piece(piece.uid);
        if (alive != null) {
          fire(alive, Trigger.hurt, source: source, depth: depth + 1);
        }
      }
    }
    // A unit must survive the entire simultaneous exchange to earn a kill.
    // Never transfer credit to a replacement or a new controller.
    if (dead.isEmpty) return;
    for (final (victim, source) in damaged) {
      if (finished) return;
      if (source == null ||
          !dead.contains(victim.uid) ||
          source.owner == victim.owner ||
          source.suppressed ||
          !rules[source.cardId].abilities.any(
            (a) => a.trigger == Trigger.kill,
          )) {
        continue;
      }
      final live = s.piece(source.uid);
      if (live != null &&
          live.owner == source.owner &&
          live.cardId == source.cardId) {
        fire(live, Trigger.kill, source: live, depth: depth + 1);
      }
    }
  }

  void recover(Piece victim, String nation) {
    final side = s.active;
    final p = s.player(side);
    final copy = rules.salvage(nation, victim.cardId);
    if (p.handSize >= handLimit) {
      discard(side, copy.id);
      events.add(GameEvent(EventType.overdraw, side: side, cardId: copy.id));
      return;
    }
    player(side, p.copyWith(hand: [...p.hand, copy.id]));
    events.add(GameEvent(EventType.salvage, side: side, target: victim.uid));
  }
}
