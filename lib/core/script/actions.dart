part of '../engine/engine.dart';

typedef _PendingScript = ({BoundScript binding, ScriptHandler handler});

/// All script effects use the same transaction as an ordinary effect. A
/// stored unit is a uid reference, never permission to mutate a stale Piece.
final class _ActionHost extends ScriptBoard {
  _ActionHost(
    this.tx,
    this.ctx,
    CardDef card,
    BoundScript binding,
    String event,
    int depth, {
    int? input,
  }) : super(
         rules: tx.rules,
         card: card,
         side: ctx.side,
         event: event,
         budget: tx.budget,
         self: ctx.self,
         target:
             ctx.scriptTarget ??
             ctx.selected ??
             switch (event) {
               'afterAttack' => ctx.source,
               'beforeHqHurt' || 'hqHurt' => tx.hq(ctx.side),
               'enemyHqHurt' => tx.hq(ctx.side.other),
               'hurt' || 'incoming' => ctx.self,
               _ => null,
             },
         source: ctx.source,
         played: ctx.played,
         order: ctx.order,
         depth: depth,
         state: () => tx.s,
         value: input ?? ctx.value,
         level: binding.level,
         pending: tx._pendingCounter,
         log: tx.scriptLogger(card, binding, event),
       );
  final _Resolution tx;
  final _Context ctx;
  @override
  bool get stopped => tx.finished;

  @override
  Object? call(String name, List<Object?> args) {
    if (ScriptApi.functions[name]?.pure == true) return super.call(name, args);
    final arg = args.firstOrNull;
    int number(int i) => (args[i] as int).clamp(-999, 999);
    int positive(int i) => max(0, number(i));
    final d = depth + 1;
    if (stopped) return null;
    switch (name) {
      case 'roll':
        return (arg as int) > 0 ? tx.roll(arg) : 0;
      case 'pick':
        final items = arg as List<Piece>;
        return items.isEmpty ? null : items[tx.roll(items.length)];
      case 'shuffle':
        return tx.shuffled(arg as List<Piece>);
      case 'cancel':
        ctx.cancelled = true;
        return null;
      case 'redirect':
        ctx.redirected = true;
        return null;
      case 'emit':
        tx.scriptSignal(
          side,
          arg as String,
          number(1),
          d,
          from: ctx.self,
          card: card,
        );
        return null;
      case 'set' || 'add':
        final key = args[1] as String;
        final n = ((name == 'add' ? counter(arg, key) : 0) + number(2)).clamp(
          0,
          999,
        );
        if (arg is Side) {
          tx.track(arg, 'mod:$key', n);
        } else if (current(arg as Piece?) case final u?) {
          tx.replace(u.marked('mod:$key', n));
        }
        return null;
      case 'blast':
        final group = (arg as List<Piece>).map(current).whereType<Piece>();
        tx.strike(
          group,
          positive(1),
          d,
          source: ctx.self,
          order: ctx.orderCard,
        );
        return null;
    }

    if (arg is Side) {
      switch (name) {
        case 'draw':
          tx.draw(arg, min(handLimit, positive(1)), d);
        case 'discard':
          tx.drop(arg);
        case 'credits':
          tx.supply(arg, number(1));
        case 'slots':
          tx.slots(arg, number(1), d);
        case 'filledSlots':
          tx.affectSide(
            Effect(EffectType.filledCapacity, amount: positive(1)),
            arg,
            d,
          );
        case 'intel':
          tx.intel(arg, min(handLimit, positive(1)), d);
        case 'create':
          tx.receive(arg, args[1] as String);
        case 'shuffleIn':
          tx.shuffleIn(arg, [args[1] as String]);
        case 'summon':
          return tx.summon(arg, tx.rules[args[1] as String], d);
        default:
          throw const Exhausted('script.call');
      }
      return null;
    }
    final piece = current(arg as Piece?);
    if (piece == null) return null;
    final unit = tx.rules[piece.cardId].kind.isUnit;
    void effect(EffectType type, {int amount = 1, int defense = 0}) =>
        tx.affectUnit(
          Effect(type, amount: amount, defense: defense),
          piece,
          ctx,
          d,
        );
    switch (name) {
      case 'damage':
        if (positive(1) > 0) effect(EffectType.damage, amount: positive(1));
      case 'heal':
        if (positive(1) > 0) effect(EffectType.heal, amount: positive(1));
      case 'destroy':
        if (unit) tx.destroy([piece], d, source: ctx.self);
      case 'buff':
        effect(
          EffectType.buff,
          amount: unit ? number(1) : 0,
          defense: number(2),
        );
      case 'setAttack':
        if (unit) effect(EffectType.setAttack, amount: positive(1));
      case 'setDefense':
        effect(EffectType.setDefense, amount: positive(1));
      case 'setOperation':
        if (unit) effect(EffectType.setOperation, amount: positive(1));
      case 'control':
        if (unit && piece.owner != side) tx.takeCommand(piece, side);
      case 'convert':
        if (unit) {
          tx.convert(
            Effect(
              EffectType.convert,
              token: args[1] as String,
              selector: const Selector(Target.source),
            ),
            _Context(
              side,
              source: piece,
              self: ctx.self,
              order: ctx.order,
              orderCard: ctx.orderCard,
            ),
            d,
          );
        }
      case 'link':
        if (unit) effect(EffectType.link, amount: positive(1));
      case 'suppress':
        if (unit) effect(EffectType.suppress);
      case 'pin':
        if (unit) effect(EffectType.pin);
      case 'recall':
        if (unit) effect(EffectType.recall);
      case 'retreat':
        if (unit) effect(EffectType.retreat);
      case 'ready':
        if (unit) {
          tx.replace(piece.copyWith(fresh: false, moved: false, attacks: 0));
        }
      case 'immune':
        effect(EffectType.immunity);
      case 'activate':
        if (!piece.suppressed && piece.stacks(args[1] as String) > 0) {
          tx.activateKeyword(piece, args[1] as String, d, source: ctx.self);
        }
      case 'grant' || 'remove':
        final add = name == 'grant';
        final key = args[1] as String;
        final n = args.length > 2 ? positive(2) : (add ? 1 : piece.stacks(key));
        if (n > 0 && (unit || tx.rules.keywords.containsKey(key))) {
          tx.changeKeyword(piece, key, add ? n : -n, ctx, d);
        }
      default:
        throw const Exhausted('script.call');
    }
    return null;
  }
}

extension _ScriptActions on _Resolution {
  ScriptLog? scriptLogger(CardDef card, BoundScript binding, String event) {
    if (trace == null) return null;
    final name = binding.keyword.isEmpty
        ? ''
        : rules.keywords[binding.keyword]?.name ?? binding.keyword;
    String show(Object? v) => switch (v) {
      Piece p => '#${p.uid}',
      Side side => side == Side.a ? '甲方' : '乙方',
      List<Object?> group => '[${group.map(show).join(', ')}]',
      null => '',
      _ => v.toString(),
    };
    return (offset, op, value) {
      if (trace!.length >= 256 && op != 'error') return;
      final at = scriptPosition(binding.code.source, offset);
      trace!.add(
        RuleTrace(
          RuleStage.script,
          card.id,
          0,
          0,
          Trigger.deploy,
          skill: name,
          granted: false,
          script: (
            event: event,
            keyword: binding.keyword,
            offset: offset,
            line: at.line,
            column: at.column,
            operation: op,
            display: show(value),
          ),
        ),
      );
    };
  }

  List<_PendingScript> scriptHandlers(
    CardDef card,
    String event,
    _Context ctx,
    int depth, {
    String? signal,
    String? only,
    bool checkNow = false,
    BoundScript? changed,
  }) {
    if (!rules.scriptedEvents.contains(event) || finished) return const [];
    final result = <_PendingScript>[];
    final bindings = changed == null
        ? rules.programs(card, levels: ctx.self?.keywordLevels)
        : [changed];
    for (final binding in bindings) {
      if (only != null && binding.keyword != only) continue;
      for (final h in binding.code.handlers) {
        if (h.event != event || signal != null && h.signal != signal) continue;
        final item = (binding: binding, handler: h);
        if (checkNow) {
          final host = _ActionHost(this, ctx, card, binding, event, depth);
          if (!_acceptScript(item, host)) continue;
        }
        result.add(item);
      }
    }
    return result;
  }

  bool _acceptScript(_PendingScript item, _ActionHost host) {
    try {
      final yes = item.binding.code.accepts(item.handler, host);
      if (item.handler.conditional) host.note(item.handler.offset, 'when', yes);
      return yes;
    } on Exhausted catch (e) {
      host.note(host.offset, 'error', e.code);
      rethrow;
    }
  }

  void runScripts(
    CardDef card,
    String event,
    _Context ctx,
    int depth, {
    String? signal,
    String? only,
    List<_PendingScript>? pending,
    BoundScript? changed,
  }) {
    if (!rules.scriptedEvents.contains(event) || finished) return;
    final items =
        pending ??
        scriptHandlers(
          card,
          event,
          ctx,
          depth,
          signal: signal,
          only: only,
          changed: changed,
        );
    for (final item in items) {
      if (finished) return;
      if (ctx.self case final old?
          when event != 'death' && event != 'recalled') {
        final live = s.piece(old.uid);
        if (live == null ||
            live.suppressed ||
            live.owner != old.owner ||
            RuleBook.printId(live.cardId) != RuleBook.printId(old.cardId)) {
          return;
        }
        if (changed == null &&
            item.binding.keyword.isNotEmpty &&
            live.stacks(item.binding.keyword) == 0) {
          continue;
        }
      }
      final host = _ActionHost(this, ctx, card, item.binding, event, depth);
      if (pending == null && !_acceptScript(item, host)) continue;
      try {
        host.note(item.handler.offset, 'on', event);
        item.binding.code.run(item.handler, host);
      } on Exhausted catch (e) {
        host.note(host.offset, 'error', e.code);
        rethrow;
      }
    }
  }

  void scriptSignal(
    Side side,
    String signal,
    int value,
    int depth, {
    Piece? from,
    CardDef? card,
  }) {
    budget.spend(depth);
    if (!rules.scriptedEvents.contains('signal')) return;
    for (final old in s.pieces) {
      if (finished) return;
      if (old.owner != side) continue;
      final u = s.piece(old.uid);
      if (u == null ||
          u.owner != side ||
          u.suppressed ||
          u.cardId != old.cardId) {
        continue;
      }
      runScripts(
        rules[u.cardId],
        'signal',
        _Context(side, self: u, source: from, value: value, played: card),
        depth + 1,
        signal: signal,
      );
    }
  }

  int incoming(
    Piece target,
    int raw,
    Piece? source,
    CardDef? order,
    int depth,
  ) {
    if (raw <= 0 ||
        target.suppressed ||
        !rules.scriptedEvents.contains('incoming')) {
      return raw;
    }
    var value = raw;
    final card = rules[target.cardId];
    for (final b in rules.programs(card, levels: target.keywordLevels)) {
      if (!b.code.handles('incoming')) continue;
      final host = _ActionHost(
        this,
        _Context(target.owner, self: target, source: source, played: order),
        card,
        b,
        'incoming',
        depth,
        input: value,
      );
      value = scriptQuery(b.code, host, value, strict: true).clamp(0, 999);
    }
    return value;
  }

  void changeKeyword(
    Piece target,
    String id,
    int delta,
    _Context ctx,
    int depth,
  ) {
    final trait = Trait.values.where((t) => t.name == id).firstOrNull;
    final def = rules.keywords[id];
    final old = target.stacks(id);
    if (trait != null && trait != Trait.resistance) {
      if (delta < 0 && -delta < old && trait == Trait.armor) {
        replace(target.copyWith(armor: old + delta));
        traitEvent(target, trait, delta);
      } else {
        affectUnit(
          Effect(
            delta > 0 ? EffectType.grant : EffectType.remove,
            amount: delta.abs(),
            trait: trait,
          ),
          target,
          ctx,
          depth,
        );
      }
      return;
    }
    if (def == null ||
        delta > 0 && !allowsKeyword(rules[target.cardId].kind, def)) {
      return;
    }
    final n = (old + delta).clamp(0, def.maxStacks);
    if (n == old) return;
    if (trait == Trait.resistance) {
      replace(
        target.copyWith(
          resistance: n,
          traits: {
            ...target.traits.where((t) => t != trait),
            if (n > 0) Trait.resistance,
          },
        ),
      );
      traitEvent(target, Trait.resistance, n - old);
    } else {
      replace(target.marked('kw:$id', n));
      events.add(
        GameEvent(
          EventType.trait,
          side: target.owner,
          target: target.uid,
          code: 'kw:$id',
          value: n - old,
        ),
      );
    }
    stacksChanged(target.uid, id, n - old, ctx, depth);
  }

  // A removal must still notify the removed definition once. Resolving the
  // bindings from the updated piece would discard the last transition to 0.
  void stacksChanged(int uid, String id, int delta, _Context cause, int depth) {
    if (finished ||
        delta == 0 ||
        !rules.scriptedEvents.contains('stacksChanged')) {
      return;
    }
    final piece = s.piece(uid);
    final code = rules.keywords[id]?.program;
    if (piece == null ||
        piece.suppressed ||
        code == null ||
        !code.handles('stacksChanged')) {
      return;
    }
    budget.spend(depth);
    runScripts(
      rules[piece.cardId],
      'stacksChanged',
      _Context(
        piece.owner,
        self: piece,
        source: cause.self,
        value: delta,
        played: cause.executing ?? cause.played,
      ),
      depth + 1,
      changed: (keyword: id, level: piece.stacks(id), code: code),
    );
  }

  void activateKeyword(Piece unit, String id, int depth, {Piece? source}) {
    final definition = rules.keywords[id];
    if (definition == null || unit.stacks(id) <= 0 || finished) return;
    budget.spend(depth);
    final card = rules[unit.cardId];
    if (definition.program.handles('activate')) {
      runScripts(
        card,
        'activate',
        _Context(
          unit.owner,
          self: unit,
          source: source,
          value: unit.stacks(id),
        ),
        depth + 1,
        only: id,
      );
    } else {
      final amount = entryDefense(
        s.pieces,
        unit.owner,
        card,
        rules: rules,
        existing: unit,
        only: id,
        budget: budget,
        depth: depth,
        logger: (b) => scriptLogger(card, b, 'entry'),
      );
      if (amount > 0) {
        boost(unit, 0, amount, code: id);
      } else if (amount < 0) {
        hits(
          [(unit, -amount, unit)],
          depth + 1,
          ignoreArmor: true,
          fixed: true,
        );
      }
    }
    if (id == ScriptKeyword.resistanceId && !finished) {
      onResistance(unit.owner, depth + 1, source: unit);
    }
  }
}
