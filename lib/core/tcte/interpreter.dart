part of '../engine/engine.dart';

final class _Context {
  _Context(
    this.side, {
    this.self,
    this.source,
    this.chosen,
    this.held,
    this.played,
    this.orderCard,
    this.option,
    this.neighbours,
    this.order = false,
  });
  final Set<int>? neighbours;
  final bool order;
  final Side side;
  final Piece? self, source;
  final int? chosen, held;
  final CardDef? played, orderCard;
  final String? option;
  bool cancelled = false;
}

extension _Interpreter on _Resolution {
  void fire(
    Piece unit,
    Trigger trigger, {
    Piece? source,
    int? chosen,
    int? held,
    String? option,
    Set<int>? neighbours,
    int depth = 0,
  }) {
    if (unit.suppressed || finished) return;
    execute(
      rules[unit.cardId],
      trigger,
      _Context(
        unit.owner,
        self: unit,
        source: source,
        chosen: chosen,
        held: held,
        option: option,
        neighbours: neighbours,
      ),
      depth,
    );
  }

  void execute(CardDef card, Trigger trigger, _Context ctx, int depth) {
    if (card.maneuver case final rule?) {
      budget.spend(depth);
      if (ctx.self != null) {
        battalion(rule, trigger, ctx, depth + 1);
      } else if (trigger == Trigger.deploy) {
        resolveOrder(rule, ctx, depth + 1);
      }
    }
    // A summoned unit has no interactive command. Resolve one option with
    // the match RNG, as for the historic deployment-choice cards.
    Ability? selected;
    if (trigger == Trigger.deploy && card.options.isNotEmpty) {
      selected = ctx.option == null
          ? card.options.values.elementAt(roll(card.options.length))
          : card.options[ctx.option];
    }
    Ability? random;
    if (trigger == Trigger.deploy &&
        card.abilities.any((a) => a.branch == Branch.random)) {
      final pool = card.abilities
          .where((a) => a.branch == Branch.random)
          .toList();
      random = pool[roll(pool.length)];
    }
    for (final a in matching(
      card,
      trigger,
      ctx,
      depth,
      selected: selected,
      random: random,
    )) {
      effects(a, ctx, depth + 1);
    }
  }

  // Lazy for ordered effects, snapshotted by interrupt before revealing a
  // counter. Fallback observes the original result even if effects changed it.
  Iterable<Ability> matching(
    CardDef card,
    Trigger trigger,
    _Context ctx,
    int depth, {
    Ability? selected,
    Ability? random,
  }) sync* {
    var failed = false;
    for (final a in card.abilities) {
      budget.spend(depth);
      if (finished) return;
      final fallback = failed;
      failed = false;
      if (!a.trigger.respondsTo(trigger)) continue;
      if (a.branch == Branch.fallback) {
        if (fallback) yield a;
        continue;
      }
      if (a.branch == Branch.choice && !identical(selected, a) ||
          a.branch == Branch.random && !identical(random, a)) {
        continue;
      }
      if (passes(a.condition, ctx, depth + 1)) {
        yield a;
      } else {
        failed = a.branch == Branch.sequence;
      }
    }
  }

  bool interrupt(
    Trigger trigger, {
    required CardDef card,
    Piece? source,
    int? target,
  }) {
    final side = s.active.other;
    final ctx = _Context(side, source: source, played: card, order: true);
    // 后盖先开。条件不符仍然保密，取消后不再消耗更早的反制。
    for (var i = s.player(side).secrets.length - 1; i >= 0; i--) {
      final playerNow = s.player(side);
      final secret = rules[playerNow.secrets[i]];
      final matches = matching(secret, trigger, ctx, 0).toList();
      final special =
          secret.maneuver == Maneuver.blue && trigger == Trigger.enemyAttack ||
          secret.maneuver == Maneuver.quiet &&
              trigger == Trigger.enemyPlay &&
              card.kind == CardKind.order;
      if (matches.isEmpty && !special) continue;
      final revealed = playerNow.revealCounter(i);
      final remaining = revealed.secrets.fold<int>(
        0,
        (n, id) => n + rules[id].cost,
      );
      player(
        side,
        revealed.copyWith(coveredCost: min(remaining, revealed.coveredCost)),
      );
      discard(side, secret.id);
      events.add(
        GameEvent(
          EventType.reveal,
          side: side,
          cardId: secret.id,
          source: source?.uid,
          target: target,
        ),
      );
      if (special) {
        if (secret.maneuver == Maneuver.blue) {
          strikeAll(side.other, card.operation + 2, 1);
        } else {
          quiet(side);
          ctx.cancelled = true;
        }
      }
      for (final a in matches) {
        effects(a, ctx, 1);
      }
      // A lethal counter has already emitted the final victory event.
      if (finished) return true;
      if (ctx.cancelled) {
        events.add(
          GameEvent(EventType.cancel, side: side, source: source?.uid),
        );
        return true;
      }
      if (source != null && s.piece(source.uid) == null) {
        return true;
      }
    }
    return false;
  }

  bool passes(Condition? condition, _Context ctx, int depth) {
    budget.spend(depth);
    if (condition == null) return true;
    switch (condition) {
      case Group(:final join, :final children):
        bool ok(Condition c) => passes(c, ctx, depth + 1);
        return switch (join) {
          Junction.all => children.every(ok),
          Junction.any => children.any(ok),
          Junction.not => children.length == 1 && !ok(children.first),
        };
      case Check c:
        final side = c.side == Allegiance.enemy ? ctx.side.other : ctx.side;
        final subject = ctx.chosen != null
            ? s.piece(ctx.chosen!)
            : ctx.source ?? ctx.self;
        final card = subject == null ? ctx.played : rules[subject.cardId];
        return switch (c.test) {
          Predicate.marks => c.compare.test(
            s.player(side).marks(c.key),
            c.value,
          ),
          Predicate.handSize => c.compare.test(
            s.player(side).handSize,
            c.value,
          ),
          Predicate.capacity => c.compare.test(
            s.player(side).capacity,
            c.value,
          ),
          Predicate.namedUnits => c.compare.test(
            s.pieces
                .where(
                  (u) =>
                      u.uid != ctx.self?.uid &&
                      u.owner == side &&
                      !u.masked &&
                      !u.suppressed &&
                      rules[u.cardId].kind.isUnit &&
                      rules[u.cardId].abilities.any((a) => a.skill == c.key),
                )
                .length,
            c.value,
          ),
          Predicate.frontline =>
            s.front == (c.side == Allegiance.any ? null : side),
          Predicate.unitCount => c.compare.test(
            s.pieces
                .where(
                  (p) =>
                      (c.side == Allegiance.any || p.owner == side) &&
                      rules[p.cardId].kind.isUnit,
                )
                .length,
            c.value,
          ),
          Predicate.kind => card?.kind == c.kind && c.kind != null,
          Predicate.trait =>
            (subject?.traits ?? card?.traits)?.contains(c.trait) ?? false,
          Predicate.hqHealth => c.compare.test(hq(side).health, c.value),
          Predicate.health =>
            subject != null && c.compare.test(subject.health, c.value),
          Predicate.inFront => subject?.lane == Lane.front,
          Predicate.knownCards => c.compare.test(
            s.player(ctx.side.other).revealed.length,
            c.value,
          ),
        };
    }
  }

  List<Piece> targets(Selector selector, _Context ctx) {
    final side = ctx.side;
    final target = selector.target;
    final options = s.pieces.where((u) {
      // 既检查手动目标，也过滤随机与范围指令。单位触发的能力仍可命中。
      if (ctx.order && u.has(Trait.covert)) return false;
      if (!Legality(rules).matches(selector, side, u)) return false;
      final area = !selector.includeHq && !rules[u.cardId].kind.isUnit;
      return switch (target) {
        Target.manual => u.uid == ctx.chosen && !area,
        Target.self => u.uid == ctx.self?.uid,
        Target.source => u.uid == ctx.source?.uid,
        Target.ownHq => u.uid == hq(side).uid,
        Target.enemyHq => u.uid == hq(side.other).uid,
        Target.allAllies || Target.randomAlly => !area && u.owner == side,
        Target.allEnemies || Target.randomEnemy => !area && u.owner != side,
        Target.adjacent =>
          !area &&
              (ctx.neighbours?.contains(u.uid) ??
                  (ctx.self == null
                      ? false
                      : s.piece(ctx.self!.uid)?.adjacent(u) ?? false)),
      };
    }).toList();
    if (options.isNotEmpty &&
        (target == Target.randomAlly || target == Target.randomEnemy)) {
      final (index, rng) = XorShift32(s.rng).take(options.length);
      s = s.copyWith(rng: rng.state);
      return [options[index]];
    }
    return options;
  }

  void effects(Ability ability, _Context ctx, int depth) {
    for (final e in ability.effects) {
      if (finished) return;
      budget.spend(depth);
      if (e.type == EffectType.convert) {
        convert(e, ctx, depth + 1);
        continue;
      }
      if (e.type == EffectType.intel) {
        intel(ctx.side, e.amount, depth + 1);
        continue;
      }
      if (e.type == EffectType.cancel) {
        ctx.cancelled = true;
        continue;
      }
      final selector = e.selector;
      final options = targets(selector, ctx);
      if (e.type == EffectType.barrage || e.type == EffectType.destroy) {
        // Freeze all eligible units before any hurt/death abilities or
        // formation changes. Never sweep a replacement summoned mid-effect.
        final units = options.where((p) => rules[p.cardId].kind.isUnit);
        if (e.type == EffectType.barrage) {
          hits(
            [for (final u in units) (u, e.amount, ctx.self)],
            depth + 1,
            ignoreArmor: true,
            order: ctx.orderCard,
          );
        } else {
          final casualties = <(Piece, Piece?)>[];
          for (final u in units) {
            budget.spend(depth);
            final dead = u.copyWith(health: 0);
            replace(dead);
            casualties.add((dead, ctx.self));
          }
          settle(casualties, depth + 1, order: ctx.orderCard);
        }
      } else if (e.type.playerEffect) {
        // 玩家效果对每方只结算一次。指令、亡计没有场上实体，self 仍指施放者。
        final sides = selector.target == Target.self
            ? {ctx.side}
            : options.map((p) => p.owner).toSet();
        for (final side in sides) {
          if (!finished) affectSide(e, side, depth + 1);
        }
      } else {
        for (final original in options) {
          if (finished) return;
          budget.spend(depth);
          // 上一段连锁可能已移除此目标，绝不让选择器命中新占位者。
          final current = s.piece(original.uid);
          if (current != null) affectUnit(e, current, ctx, depth + 1);
        }
      }
    }
  }

  void affectSide(Effect e, Side side, int depth) {
    budget.spend(depth);
    switch (e.type) {
      case EffectType.mark:
        track(
          side,
          'mod:${e.key}',
          (s.player(side).marks(e.key) + e.amount).clamp(0, 999),
        );
      case EffectType.create:
        for (var i = 0; i < e.amount && !finished; i++) {
          budget.spend(depth);
          receive(side, e.token!);
        }
      case EffectType.draw:
        draw(side, e.amount, depth);
      case EffectType.capacity:
      case EffectType.filledCapacity:
        final p = s.player(side);
        final slots = (p.capacity + e.amount).clamp(p.capacity, creditLimit);
        final gained = slots - p.capacity;
        if (gained == 0) return;
        player(side, p.copyWith(capacity: slots));
        events.add(GameEvent(EventType.capacity, side: side, value: gained));
        gainedSlots(side);
        // A filled slot pays only for slots actually created, even at 23/24.
        if (e.type == EffectType.filledCapacity) supply(side, gained);
      case EffectType.destroyCapacity:
        final p = s.player(side);
        final lost = min(p.capacity, e.amount);
        if (lost <= 0) return;
        // A slot controls future refills. It is independent of spendable
        // credits, including temporary supply and concealed counter costs.
        player(side, p.copyWith(capacity: p.capacity - lost));
        events.add(GameEvent(EventType.capacity, side: side, value: -lost));
        if (tracking) increment(side, "lost", lost);
      case EffectType.credits:
        supply(side, e.amount);
      case EffectType.summon:
        final token = rules[e.token!];
        for (var n = 0; n < e.amount && !finished; n++) {
          final count = s.pieces
              .where((p) => p.owner == side && p.lane == Lane.support)
              .length;
          if (count >= laneSize) return;
          deploy(side, token, count, depth);
        }
      default:
        throw StateError('Expected player effect');
    }
  }

  void supply(Side side, int delta, {bool reserve = false}) {
    final p = s.player(side);
    final wallet = balance(side);
    final amount = wallet.change(delta);
    final actual = amount - p.credits;
    final visible = creditRules == CreditRules.current
        ? wallet.visibleChange(delta)
        : actual;
    player(
      side,
      p.copyWith(
        credits: amount,
        reserve: reserve ? false : p.reserve,
        coveredCost: p.coveredCost + actual - visible,
      ),
    );
    // Even at the hard cap, a public supply event must not reveal a counter.
    events.add(
      GameEvent(
        EventType.credits,
        side: side,
        value: visible,
        code: reserve ? 'reserve' : 'effect',
      ),
    );
  }

  void affectUnit(Effect e, Piece p, _Context ctx, int depth) {
    final base = rules[p.cardId];
    final side = p.owner;
    final source = ctx.self;
    final target = p.uid;

    switch (e.type) {
      case EffectType.promote:
        if (!base.kind.isUnit || p.has(Trait.veteran) || p.suppressed) return;
        final veteran = p.copyWith(
          attack: e.amount,
          health: e.defense,
          maxHealth: e.defense,
          traits: {...p.traits, Trait.veteran},
        );
        replace(veteran);
        events.add(
          GameEvent(
            EventType.promote,
            side: side,
            target: target,
            value: veteran.attack,
            defense: veteran.health,
          ),
        );
      case EffectType.control:
        takeCommand(p, ctx.side);
      case EffectType.damage:
        hits(
          [(p, e.amount, source)],
          depth,
          ignoreArmor: true,
          order: ctx.orderCard,
        );
      case EffectType.heal:
        // 恢复防御与总部一致，溢出部分保留为新的防御记录。
        final amount = !legacy || base.kind == CardKind.headquarters
            ? max(0, e.amount)
            : min(p.maxHealth - p.health, max(0, e.amount));
        replace(p.gainDefense(amount));
        events.add(
          GameEvent(EventType.heal, side: side, target: target, value: amount),
        );
      case EffectType.buff:
        final changed = boost(p, e.amount, e.defense);
        if (changed.health <= 0) {
          settle([(changed, source)], depth, order: ctx.orderCard);
        }
      case EffectType.grant || EffectType.remove:
        final trait = e.trait!;
        final grant = e.type == EffectType.grant;
        if (trait == Trait.cooperation || trait.runtimeOnly) return;
        if (trait == Trait.covert) {
          if (!base.kind.isUnit) return;
          if (!grant) {
            expose(p);
            return;
          }
        }
        if (grant &&
            trait == Trait.smoke &&
            (legacy ? p.lane == Lane.front : !p.canReceiveSmoke(base.kind))) {
          return;
        }
        final next = grant
            ? {...p.traits, trait}
            : p.traits.difference({trait});
        if (!legacy &&
            grant &&
            (trait == Trait.guard || trait == Trait.covert) &&
            next.remove(Trait.smoke)) {
          traitEvent(p, Trait.smoke, -1);
        }
        if (trait == Trait.resistance && !base.kind.isUnit) return;
        final previous = switch (trait) {
          Trait.armor => p.armor,
          Trait.resistance => p.resistance,
          _ => p.has(trait) ? 1 : 0,
        };
        final int stacks = !grant
            ? 0
            : switch (trait) {
                Trait.armor => min(3, previous + max(1, e.amount)),
                Trait.resistance => previous + max(1, e.amount),
                _ => 1,
              };
        if (p.has(trait) == grant && stacks == previous) return;
        replace(
          p.copyWith(
            traits: next,
            armor: trait == Trait.armor ? stacks : null,
            resistance: trait == Trait.resistance ? stacks : null,
          ),
        );
        traitEvent(p, trait, stacks - previous);
        if (p.has(Trait.smoke) && !next.contains(Trait.smoke)) {
          smokeLifted(s.piece(p.uid)!);
        }
      case EffectType.immunity:
        if (p.immune) return;
        replace(p.copyWith(immune: true));
        events.add(
          GameEvent(EventType.immunity, side: side, target: target, value: 1),
        );
      case EffectType.link:
        final origin = source == null ? null : s.piece(source.uid);
        if (origin == null ||
            origin.uid == target ||
            origin.owner != side ||
            !base.kind.isUnit ||
            !rules[origin.cardId].kind.isUnit ||
            origin.links.containsKey(target) ||
            e.amount < 1) {
          return;
        }
        replace(origin.withLink(target, e.amount));
        replace(p.withLink(origin.uid, e.amount));
        events.add(
          GameEvent(
            EventType.link,
            side: side,
            source: origin.uid,
            target: target,
            value: e.amount,
          ),
        );
      case EffectType.pin:
        if (!base.kind.isUnit) return;
        final until = s.turn + (s.active == side ? 2 : 1);
        if (p.pinnedUntil >= until) return;
        replace(p.copyWith(pinnedUntil: until));
        events.add(
          GameEvent(EventType.pin, side: side, target: target, value: until),
        );
      case EffectType.retreat || EffectType.recall:
        if (!base.kind.isUnit) return;
        // 撤退优先返回支援线，原单位保留状态，不再触发部署或山地。
        if (e.type == EffectType.retreat && p.lane == Lane.front) {
          final slot = s.pieces
              .where((u) => u.owner == side && u.lane == Lane.support)
              .length;
          if (slot < laneSize) {
            final moved = p.copyWith(lane: Lane.support, slot: slot);
            s = s.copyWith(pieces: insertInLine(s.pieces, moved));
            events.add(
              GameEvent(
                EventType.retreat,
                side: side,
                source: target,
                slot: slot,
              ),
            );
            if (s.front == null) events.add(const GameEvent(EventType.capture));
            return;
          }
        }
        remove({target});
        // 撤回手牌和溢出弃牌都归原持有者，绝不转交临时控制者。
        final recipient = p.origin;
        final owner = s.player(recipient);
        events.add(
          GameEvent(
            EventType.recall,
            side: recipient,
            target: target,
            cardId: p.has(Trait.covert) ? null : p.cardId,
            code: e.type.name,
          ),
        );
        if (owner.handSize >= handLimit) {
          discard(recipient, p.cardId);
          events.add(
            GameEvent(EventType.overdraw, side: recipient, cardId: p.cardId),
          );
        } else {
          player(recipient, owner.copyWith(hand: [...owner.hand, p.cardId]));
        }
        if (activeRule(rules, p, Maneuver.is2) && owner.handSize < handLimit) {
          summon(recipient, base, depth + 1);
        }
      case EffectType.suppress:
        if (!base.kind.isUnit || p.mark('steadfast') > 0) return;
        if (p.has(Trait.covert)) expose(p);
        unlinkPartners({target});
        replace(p.suppress(base).copyWith(marks: const {}));
        events.add(GameEvent(EventType.suppress, side: side, target: target));
      default:
        throw StateError('Expected piece effect');
    }
  }
}
