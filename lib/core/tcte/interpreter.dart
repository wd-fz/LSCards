part of '../engine/engine.dart';

final class _Context {
  _Context(
    this.side, {
    this.self,
    this.source,
    this.chosen,
    this.scriptTarget,
    this.held,
    this.played,
    this.orderCard,
    this.option,
    this.neighbours,
    this.order = false,
    this.value = 0,
  });
  final Set<int>? neighbours;
  final bool order;
  final Side side;
  final Piece? self, source;
  final int? chosen, held;
  final CardDef? played, orderCard;
  final String? option;
  bool cancelled = false, redirected = false;
  final int value;
  CardDef? executing;
  Ability? current;
  int step = 0;
  Piece? selected;
  // Keep the public event target separate from manual effect selectors.
  // Legacy counters must not be assigned a new implicit manual target.
  final Piece? scriptTarget;
  List<int> previous = const [];
}

extension _Interpreter on _Resolution {
  void fire(
    Piece unit,
    Trigger trigger, {
    Piece? source,
    int? chosen,
    Piece? scriptTarget,
    int? held,
    String? option,
    Set<int>? neighbours,
    int depth = 0,
    int value = 0,
    CardDef? played,
  }) {
    if (unit.suppressed || finished) return;
    execute(
      rules[unit.cardId],
      trigger,
      _Context(
        unit.owner,
        self: unit,
        value: value,
        played: played,
        source: source,
        chosen: chosen,
        scriptTarget: scriptTarget,
        held: held,
        option: option,
        neighbours: neighbours,
      ),
      depth,
    );
  }

  void execute(CardDef card, Trigger trigger, _Context ctx, int depth) {
    ctx.executing = card;
    if (ctx.chosen != null) ctx.selected = s.piece(ctx.chosen!);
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
      if (a.bound) {
        bind(card, a, ctx);
      } else {
        effects(a, ctx, depth + 1);
      }
    }
    final event = trigger == Trigger.capture ? Trigger.enterFront : trigger;
    runScripts(card, event.name, ctx, depth + 1);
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
      ctx.step = 0;
      budget.spend(depth);
      if (finished) return;
      final fallback = failed;
      failed = false;
      if (a.bound) {
        if (trigger == Trigger.deploy) yield a;
        continue;
      }
      if (!a.trigger.respondsTo(trigger)) continue;
      if (a.branch == Branch.fallback) {
        if (fallback && useAbility(a, card, ctx)) yield a;
        continue;
      }
      if (a.branch == Branch.choice && !identical(selected, a) ||
          a.branch == Branch.random && !identical(random, a)) {
        continue;
      }
      ctx.current = a;
      if (passes(a.condition, ctx, depth + 1)) {
        if (useAbility(a, card, ctx)) {
          yield a;
        } else if (trace != null) {
          record(ctx, a, RuleStage.limited);
        }
      } else {
        if (trace != null) record(ctx, a, RuleStage.condition);
        failed = a.branch == Branch.sequence;
      }
    }
  }

  bool interrupt(
    Trigger trigger, {
    required CardDef card,
    Piece? source,
    int? target,
    Piece? scriptTarget,
    int value = 0,
    int depth = 0,
  }) {
    final side = s.active.other;
    final ctx = _Context(
      side,
      source: source,
      played: card,
      order: true,
      scriptTarget: scriptTarget ?? (target == null ? null : s.piece(target)),
      value: value,
    );
    // 后盖先开。条件不符仍然保密，取消后不再消耗更早的反制。
    for (var i = s.player(side).secrets.length - 1; i >= 0; i--) {
      final playerNow = s.player(side);
      if (i >= playerNow.secrets.length) continue;
      final secret = rules[playerNow.secrets[i]];
      ctx.executing = secret;
      final matches = matching(secret, trigger, ctx, depth).toList();
      final special =
          secret.maneuver == Maneuver.blue && trigger == Trigger.enemyAttack ||
          secret.maneuver == Maneuver.quiet &&
              trigger == Trigger.enemyPlay &&
              card.kind == CardKind.order;
      // An opponent moving a card to the private counter zone is not
      // observable even by an unconditional scripted enemyPlay handler.
      final programs =
          trigger == Trigger.enemyPlay && card.kind == CardKind.counter
          ? const <_PendingScript>[]
          : scriptHandlers(
              secret,
              trigger.name,
              ctx,
              depth + 1,
              checkNow: true,
            );
      if (matches.isEmpty && programs.isEmpty && !special) continue;
      final revealed = s.player(side).revealCounter(i);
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
        effects(a, ctx, depth + 1);
      }
      if (programs.isNotEmpty) {
        runScripts(secret, trigger.name, ctx, depth + 1, pending: programs);
      }
      // A lethal counter has already emitted the final victory event.
      if (finished) return true;
      if (ctx.redirected) return true;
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
        final valid = switch (c.test) {
          Predicate.measure =>
            c.measure != null &&
                c.compare.test(measure(c.measure!, ctx, depth + 1), c.value),
          Predicate.targetNation =>
            subject != null && s.player(subject.owner).faction == c.key,
          Predicate.nation => s.player(side).faction == c.key,
          Predicate.selfTrait =>
            ctx.self != null &&
                (s.piece(ctx.self!.uid) ?? ctx.self!).has(c.trait!),
          Predicate.cardTrait =>
            ctx.executing?.traits.contains(c.trait) ?? false,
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
        if (trace != null && ctx.current != null) {
          record(ctx, ctx.current!, RuleStage.checked, check: c, passed: valid);
        }
        return valid;
    }
  }

  List<Piece> targets(Selector selector, _Context ctx, {int depth = 0}) {
    final side = ctx.side;
    final target = selector.target;
    final center = selector.radius == 0 || ctx.chosen == null
        ? null
        : s.piece(ctx.chosen!);
    final options = s.pieces.where((u) {
      // 既检查手动目标，也过滤随机与范围指令。单位触发的能力仍可命中。
      if (ctx.order && u.has(Trait.covert)) return false;
      // Lock an explicitly filtered manual target at selection time. A
      // preceding death ability may change its traits. Neighbours and new
      // area searches still use their live state, and a missing UID is gone.
      final subject =
          target == Target.manual &&
              selector.where != null &&
              ctx.selected?.uid == u.uid
          ? ctx.selected!
          : u;
      if (!Legality(rules).matches(selector, side, subject, self: ctx.self)) {
        return false;
      }
      final area = !selector.includeHq && !rules[u.cardId].kind.isUnit;
      return switch (target) {
        Target.matching =>
          !area &&
              ctx.selected != null &&
              ctx.selected!.owner == u.owner &&
              RuleBook.printId(ctx.selected!.cardId) ==
                  RuleBook.printId(u.cardId),
        Target.all => !area,
        Target.previous => ctx.previous.contains(u.uid) && !area,
        Target.manual =>
          !area &&
              (u.uid == ctx.chosen ||
                  center != null &&
                      u.owner == center.owner &&
                      u.lane == center.lane &&
                      (u.slot - center.slot).abs() <= selector.radius),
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
    // Preserve the order of a sampled group when it is reused, including
    // for the remainder of split damage. The same unit can be struck many
    // times by distribute, but is still a single target on the next step.
    if (target == Target.previous && options.length > 1) {
      options.sort(
        (l, r) =>
            ctx.previous.indexOf(l.uid).compareTo(ctx.previous.indexOf(r.uid)),
      );
    }
    if (target == Target.all &&
        selector.includeHq &&
        options.length == 2 &&
        options.every((p) => rules[p.cardId].kind == CardKind.headquarters) &&
        options.first.owner != side) {
      options.add(options.removeAt(0));
    }
    if (options.isNotEmpty &&
        (target == Target.randomAlly || target == Target.randomEnemy)) {
      final (index, rng) = XorShift32(s.rng).take(options.length);
      s = s.copyWith(rng: rng.state);
      return [options[index]];
    }
    if (!selector.extended) return options;
    if (center != null && options.remove(center)) options.insert(0, center);
    final ordered = selector.shuffled ? shuffled(options) : options;
    final take = selector.takeFrom == null
        ? (selector.take == 0 ? ordered.length : selector.take)
        : measure(
            selector.takeFrom!,
            ctx,
            depth,
            RuleInput.take,
          ).clamp(0, ordered.length);
    final result = ordered.skip(selector.skip).take(take);
    if (!selector.union) return result.toList();
    return <Piece>{
      for (final uid in ctx.previous)
        if (s.piece(uid) case final live?)
          if ((!ctx.order || !live.has(Trait.covert)) &&
              (selector.includeHq || rules[live.cardId].kind.isUnit))
            live,
      ...result,
    }.toList();
  }

  void effects(Ability ability, _Context ctx, int depth) {
    ctx.current = ability;
    ctx.previous = const [];
    ctx.step = 0;
    for (final step in ability.effects) {
      ctx.step++;
      if (finished) return;
      final times = step.repeat == null
          ? 1
          : measure(step.repeat!, ctx, depth, RuleInput.repeat).clamp(0, 999);
      if (times == 0) {
        ctx.previous = const [];
        if (trace != null) record(ctx, ability, RuleStage.zero, effect: step);
      }
      for (var iteration = 0; iteration < times; iteration++) {
        if (finished) return;
        budget.spend(depth);
        final e = evaluate(step, ctx, depth);
        if (e == null) {
          if (trace != null) record(ctx, ability, RuleStage.zero, effect: step);
          ctx.previous = const [];
          continue;
        }
        if (trace != null &&
            (!e.type.boardEffect || e.type == EffectType.convert)) {
          record(ctx, ability, RuleStage.resolved, effect: e);
        }
        if (e.type == EffectType.eraseRemembered) {
          final owner = ctx.self;
          final id = owner == null
              ? 0
              : (s.piece(owner.uid) ?? owner).mark('target:${e.key}');
          final victim = s.piece(id);
          if (victim != null) erase([victim]);
          ctx.previous = victim == null ? const [] : [id];
          continue;
        }
        if (e.type == EffectType.convert) {
          convert(e, ctx, depth + 1);
          ctx.previous = const [];
          continue;
        }
        if (e.type == EffectType.intel) {
          intel(ctx.side, e.amount, depth + 1);
          ctx.previous = const [];
          continue;
        }
        if (e.type == EffectType.redirect) {
          ctx.redirected = true;
          continue;
        }
        if (e.type == EffectType.cancel) {
          ctx.cancelled = true;
          ctx.previous = const [];
          continue;
        }
        final selector = e.selector;
        final options = targets(selector, ctx, depth: depth);
        if (trace != null && e.type.boardEffect) {
          record(ctx, ability, RuleStage.resolved, effect: e, targets: options);
        }
        if (e.type == EffectType.distribute) {
          final struck = <int>[];
          for (var i = 0; i < e.amount && !finished; i++) {
            budget.spend(depth);
            final pool = i == 0
                ? options
                : targets(selector, ctx, depth: depth);
            if (pool.isEmpty) break;
            final target = pool[roll(pool.length)];
            struck.add(target.uid);
            hits(
              [(target, 1, ctx.self)],
              depth + 1,
              ignoreArmor: true,
              order: ctx.orderCard,
            );
          }
          ctx.previous = struck;
          continue;
        }
        ctx.previous = [for (final p in options) p.uid];
        if (e.type == EffectType.select) continue;
        if (e.type == EffectType.topDeck || e.type == EffectType.redeploy) {
          relocate(e, options, ctx, depth + 1);
        } else if (e.type == EffectType.erase) {
          erase(options);
        } else if (e.type == EffectType.split || e.type == EffectType.volley) {
          strike(
            options,
            e.amount,
            depth + 1,
            source: ctx.self,
            divide: e.type == EffectType.split,
            order: ctx.orderCard,
          );
        } else if (e.type == EffectType.barrage ||
            e.type == EffectType.destroy) {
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
          final sides =
              e.origin == CopySource.chosen &&
                  selector.target == Target.manual &&
                  ctx.selected != null
              ? {ctx.selected!.owner}
              : selector.target == Target.self
              ? {ctx.side}
              : options.map((p) => p.owner).toSet();
          ctx.previous = [];
          for (final side in sides) {
            if (!finished) affectSide(e, side, depth + 1, ctx: ctx);
          }
        } else {
          if (e.type == EffectType.duplicate || e.type == EffectType.control) {
            ctx.previous = [];
          }
          for (final original in options) {
            if (finished) return;
            budget.spend(depth);
            // 上一段连锁可能已移除此目标，绝不让选择器命中新占位者。
            // Copies read the entire selected group before deploying the
            // first copy. A copy can destroy another source during deployment.
            final current = e.type == EffectType.duplicate
                ? original
                : s.piece(original.uid);
            if (current != null) affectUnit(e, current, ctx, depth + 1);
          }
        }
      }
    }
  }

  void affectSide(Effect e, Side side, int depth, {_Context? ctx}) {
    budget.spend(depth);
    if (e.type.extended ||
        e.type == EffectType.create &&
            (e.adjust != null ||
                e.origin != CopySource.specified ||
                e.extra.isNotEmpty)) {
      advancedSide(e, side, ctx!, depth);
      return;
    }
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
        gainedSlots(side, gained: gained, depth: depth);
        if (finished) return;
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
        if (tracking || rules.needsHistory) increment(side, "lost", lost);
      case EffectType.credits:
        supply(side, e.amount);
      case EffectType.summon:
        final token = rules[e.token!];
        for (var n = 0; n < e.amount && !finished; n++) {
          final count = s.pieces
              .where((p) => p.owner == side && p.lane == Lane.support)
              .length;
          if (count >= laneSize) return;
          final uid = s.nextUid;
          deploy(side, token, count, depth);
          if (ctx != null) ctx.previous.add(uid);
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
    if (e.type.extended) {
      advancedUnit(e, p, ctx, depth);
      return;
    }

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
        if (canTakeCommand(s, ctx.side, p)) {
          takeCommand(p, ctx.side);
          ctx.previous.add(p.uid);
        }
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
                Trait.resistance => min(
                  rules.definitions[ScriptKeyword.resistanceId]?.maxStacks ??
                      999,
                  previous + max(1, e.amount),
                ),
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
        if (trait == Trait.resistance) {
          stacksChanged(p.uid, trait.name, stacks - previous, ctx, depth);
        }
        if (p.has(Trait.smoke) && !next.contains(Trait.smoke)) {
          smokeLifted(s.piece(p.uid)!, depth: depth);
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
        if (owner.handSize < handLimit &&
            rules.listens(base, Trigger.recalled, p.keywordLevels)) {
          fire(
            p.copyWith(owner: recipient),
            Trigger.recalled,
            source: p,
            depth: depth + 1,
          );
        }
        if (activeRule(rules, p, Maneuver.is2) && owner.handSize < handLimit) {
          summon(recipient, base, depth + 1);
        }
      case EffectType.suppress:
        if (!base.kind.isUnit ||
            p.mark('steadfast') > 0 ||
            passiveOn(rules, p, Passive.suppressProof)) {
          return;
        }
        if (p.has(Trait.covert)) expose(p);
        unlinkPartners({target});
        replace(p.suppress(base).copyWith(marks: const {}));
        events.add(GameEvent(EventType.suppress, side: side, target: target));
      default:
        throw StateError('Expected piece effect');
    }
  }
}
