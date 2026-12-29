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
    if (original.has(Trait.smoke)) {
      traitEvent(original, Trait.smoke, -1);
      smokeLifted(declared);
    }

    // 宣告攻击即消耗行动次数并暴露烟幕。先反制，再结算攻击前能力。
    if (finished ||
        s.piece(action.unit) == null ||
        s.piece(action.target) == null) {
      return;
    }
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
    exchange(a, d, 0);
  }

  int power(Piece from, Piece to) => combatPower(
    rules,
    from,
    to,
    roll: roll,
    bonus: activeRule(rules, from, Maneuver.katyusha) ? 1 + roll(2) : 1,
  );

  void exchange(Piece a, Piece d, int depth) {
    final reaction = returnFire(rules, a, d);

    if (a.has(Trait.shock)) {
      replace(a.copyWith(traits: a.traits.difference({Trait.shock})));
      traitEvent(a, Trait.shock, -1);
    }
    // 伏击先打一次。攻击者若已离场，绝不能再用旧快照补伤害。
    if (reaction == ReturnFire.ambush) {
      replace(d.copyWith(ambushUsed: true));
      events.add(GameEvent(EventType.retaliate, source: d.uid, target: a.uid));
      hits([(a, power(d, a), d)], depth);
    }
    final attacker = s.piece(a.uid);
    final target = s.piece(d.uid);
    if (attacker == null ||
        target == null ||
        finished ||
        attacker.owner != a.owner ||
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
      (target, power(attacker, target), attacker),
      if (strikeBack) (attacker, power(target, attacker), target),
    ], depth);
    final survivor = s.piece(attacker.uid);
    if (survivor != null &&
        survivor.owner == attacker.owner &&
        survivor.cardId == attacker.cardId &&
        rules.listens(
          rules[survivor.cardId],
          Trigger.afterAttack,
          survivor.keywordLevels,
        )) {
      fire(
        survivor,
        Trigger.afterAttack,
        source: target,
        chosen: target.uid,
        depth: depth + 1,
      );
    }
  }

  void hits(
    List<(Piece, int, Piece?)> batch,
    int depth, {
    bool ignoreArmor = false,
    bool fixed = false,
    CardDef? order,
  }) {
    final damaged = <(Piece, Piece?)>[];
    final responses = <(Side, int)>[];
    final damage = <int, int>{};
    for (final (original, raw, source) in batch) {
      var target = s.piece(original.uid);
      if (target == null) continue;
      if (raw > 0 &&
          !target.immune &&
          rules[target.cardId].kind == CardKind.headquarters &&
          target.owner != s.active &&
          rules.customEvents.contains(Trigger.beforeHqHurt) &&
          interrupt(
            Trigger.beforeHqHurt,
            card: order ?? rules[source?.cardId ?? hq(s.active).cardId],
            source: source,
            value: raw,
            depth: depth + 1,
          )) {
        target = hq(target.owner.other);
      } else if (tracking &&
          raw > 0 &&
          !target.immune &&
          rules[target.cardId].kind == CardKind.headquarters &&
          reveal(target.owner, Maneuver.tooth, source: source)) {
        target = hq(target.owner.other);
      }
      budget.spend(depth);
      final amount = fixed
          ? raw
          : incoming(
              target,
              effectiveDamage(rules, target, raw, ignoreArmor: ignoreArmor),
              source,
              order,
              depth + 1,
            );
      if (tracking &&
          amount > 0 &&
          rules[target.cardId].kind == CardKind.headquarters) {
        if (reveal(target.owner, Maneuver.alliance, source: source)) {
          responses.add((target.owner, amount * 2));
        }
        if (amount >= 3 && s.player(target.owner.other).count('victory') > 0) {
          responses.add((target.owner.other, -3));
        }
      }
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
        damaged.removeWhere((entry) => entry.$1.uid == after.uid);
        damaged.add((after, source));
        damage[target.uid] =
            (damage[target.uid] ?? 0) + min(amount, target.health);
      }
    }
    settle(damaged, depth, order: order, damage: damage);
    for (final (side, amount) in responses) {
      if (finished) return;
      if (amount < 0) {
        boost(hq(side), 0, -amount);
      } else {
        strikeAll(side.other, amount, depth + 1);
      }
    }
  }

  void settle(
    List<(Piece, Piece?)> damaged,
    int depth, {
    CardDef? order,
    Map<int, int> damage = const {},
  }) {
    final dead = <int>{};
    for (final (piece, _) in damaged) {
      if (piece.health > 0) continue;
      if (rules[piece.cardId].kind == CardKind.headquarters) {
        win(piece.owner.other);
        return;
      }
      dead.add(piece.uid);
      if (tracking || rules.needsHistory) {
        increment(piece.owner, 'casualties', 1);
        player(
          piece.owner,
          s.player(piece.owner).copyWith(lastLoss: piece.cardId),
        );
      }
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
          value: damage[piece.uid] ?? 0,
          source: source,
          depth: depth + 1,
          neighbours: {for (final p in formation.where(piece.adjacent)) p.uid},
        );
        if (!finished && piece.marks.isNotEmpty) {
          lastWords(piece, depth + 1);
          scheduled(
            Trigger.death,
            piece.owner,
            depth + 1,
            bearer: piece,
            source: source,
            value: damage[piece.uid] ?? 0,
          );
        }
        announce(
          Trigger.allyDeath,
          Trigger.enemyDeath,
          piece.owner,
          depth,
          source: piece,
          audience: formation,
          value: damage[piece.uid] ?? 0,
        );
      } else {
        final alive = s.piece(piece.uid);
        if (alive != null) {
          final lost = damage[piece.uid] ?? 0;
          fire(
            alive,
            Trigger.hurt,
            source: source,
            depth: depth + 1,
            value: lost,
            played: order,
          );
          if (lost > 0 &&
              rules[piece.cardId].kind == CardKind.headquarters &&
              (rules.customEvents.contains(Trigger.hqHurt) ||
                  rules.customEvents.contains(Trigger.enemyHqHurt))) {
            woundedHq(piece.owner, source, order, lost, depth, formation);
          }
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
          !rules.listens(
            rules[source.cardId],
            Trigger.kill,
            source.keywordLevels,
          )) {
        continue;
      }
      final live = s.piece(source.uid);
      if (live != null &&
          live.owner == source.owner &&
          live.cardId == source.cardId) {
        fire(
          live,
          Trigger.kill,
          source: live,
          scriptTarget: victim,
          depth: depth + 1,
        );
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
