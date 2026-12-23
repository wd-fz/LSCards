part of 'engine.dart';

extension _Combat on _Resolution {
  void fight(Attack action) {
    final original = s.piece(action.unit)!;
    final kind = rules[original.cardId].kind;
    pay(original.owner, rules[original.cardId].operation);
    final declared = original.copyWith(
      attacks: original.attacks + 1,
      traits: original.traits.difference({Trait.smoke}),
    );
    replace(declared);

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
    if (live == null || s.piece(action.target) == null) return;
    fire(live, Trigger.beforeAttack, source: live, chosen: action.target);
    final a = s.piece(action.unit);
    final d = s.piece(action.target);
    if (a == null || d == null || finished) return;
    final defender = rules[d.cardId].kind;
    final canRetaliate =
        defender != CardKind.headquarters &&
        kind != CardKind.artillery &&
        (kind != CardKind.bomber || defender == CardKind.fighter);
    final firstStrike = canRetaliate && d.has(Trait.ambush);

    // 伏击先打一次。攻击者若已离场，绝不能再用旧快照补伤害。
    if (firstStrike) {
      replace(d.copyWith(traits: d.traits.difference({Trait.ambush})));
      events.add(GameEvent(EventType.retaliate, source: d.uid, target: a.uid));
      hits([(a, d.attack, d)], 0);
    }
    final attacker = s.piece(a.uid);
    final target = s.piece(d.uid);
    if (attacker == null || target == null || finished) return;
    events.add(GameEvent(EventType.attack, source: a.uid, target: d.uid));
    final strikeBack = canRetaliate && !firstStrike;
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
  }) {
    final damaged = <(Piece, Piece?)>[];
    for (final (target, raw, source) in batch) {
      budget.spend(depth);
      final armor = ignoreArmor || !target.has(Trait.armor) ? 0 : target.armor;
      final amount = max(0, raw - armor);
      final after = target.copyWith(health: max(0, target.health - amount));
      replace(after);
      events.add(
        GameEvent(
          EventType.damage,
          source: source?.uid,
          target: target.uid,
          side: target.owner,
          value: min(amount, target.health),
        ),
      );
      if (amount > 0) damaged.add((after, source));
    }
    settle(damaged, depth);
  }

  void settle(List<(Piece, Piece?)> damaged, int depth) {
    final dead = <int>{};
    for (final (piece, _) in damaged) {
      if (piece.health > 0) continue;
      if (rules[piece.cardId].kind == CardKind.headquarters) {
        win(piece.owner.other);
        return;
      }
      dead.add(piece.uid);
      discard(piece.owner, piece.cardId);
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
    // 先腾空所有阵亡槽位和前线归属，再按伤害顺序处理亡语与受伤。
    if (dead.isNotEmpty) remove(dead);
    for (final (piece, source) in damaged) {
      if (finished) return;
      if (dead.contains(piece.uid)) {
        fire(piece, Trigger.death, source: source, depth: depth + 1);
      } else {
        final alive = s.piece(piece.uid);
        if (alive != null) {
          fire(alive, Trigger.hurt, source: source, depth: depth + 1);
        }
      }
    }
  }
}
