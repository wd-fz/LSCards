import 'dart:math' show max, min;

import '../actions/action.dart';
import '../events/game_event.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/budget.dart';
import '../tcte/nodes.dart';
import 'exchange.dart';
import 'legal.dart';
import 'random.dart';
import 'view.dart';

part 'combat.dart';
part '../tcte/interpreter.dart';

typedef Loadout = ({String faction, List<String> cards});

final class GameEngine {
  const GameEngine(this.rules, {this.maxDepth = 24, this.maxSteps = 1024});
  final RuleBook rules;
  final int maxDepth, maxSteps;

  MatchState start(
    Loadout a,
    Loadout b, {
    required int seed,
    Side first = Side.a,
  }) {
    var rng = XorShift32(seed);
    final pieces = <Piece>[];

    Commander deal(Loadout loadout, Side side, int count) {
      final hq = rules[rules.primary(loadout.faction).hq];
      pieces.add(Piece.deploy(side.index + 1, side, hq, 0, fresh: false));
      final (shuffled, next) = rng.shuffle(loadout.cards);
      rng = next;
      return Commander(
        faction: loadout.faction,
        reserve: side != first,
        hand: shuffled.take(count),
        deck: shuffled.skip(count),
      );
    }

    // 后手多一张起手牌，双方第一个行动回合都不再抽牌。
    final left = deal(a, Side.a, first == Side.a ? 4 : 5);
    final right = deal(b, Side.b, first == Side.b ? 4 : 5);
    return MatchState(
      a: left,
      b: right,
      active: first,
      rng: rng.state,
      pieces: pieces,
    );
  }

  PlayerView view(MatchState state, Side side) {
    final legality = Legality(rules);
    final legal = legality.choices(state, side).toList();
    if (!legal.any((a) => a is CallReserve)) {
      return PlayerView.project(state, side, legal);
    }
    final p = state.player(side);
    final boosted = p.copyWith(credits: p.credits + 1, reserve: false);
    final projected = side == Side.a
        ? state.copyWith(a: boosted)
        : state.copyWith(b: boosted);
    return PlayerView.project(
      state,
      side,
      legal,
      projected: legality.choices(projected, side),
    );
  }

  Transition apply(MatchState state, Side actor, GameAction action) {
    Transition rejected(String code) => Transition(state, [
      GameEvent(EventType.error, side: actor, code: code),
    ]);

    if (!Legality(rules).accepts(state, actor, action)) {
      return rejected('illegal');
    }
    final resolution = _Resolution(
      state,
      rules,
      ExecutionBudget(maxDepth: maxDepth, steps: maxSteps),
    );
    try {
      resolution.run(action);
      return Transition(
        resolution.s.copyWith(revision: state.revision + 1),
        resolution.events,
      );
    } on Exhausted catch (e) {
      // 整条操作回滚，连费用、随机数和已生成的表现事件一起丢弃。
      return rejected(e.code);
    }
  }
}

/// This transient transaction is local to one apply(). All published states,
/// including every value that can be retained by a replay, are immutable.
final class _Resolution {
  _Resolution(this.s, this.rules, this.budget);
  MatchState s;
  final RuleBook rules;
  final ExecutionBudget budget;
  final events = <GameEvent>[];

  bool get finished => s.phase == Phase.finished;
  Piece hq(Side side) => s.pieces.firstWhere(
    (p) => p.owner == side && rules[p.cardId].kind == CardKind.headquarters,
  );

  void player(Side side, Commander next) {
    s = side == Side.a ? s.copyWith(a: next) : s.copyWith(b: next);
  }

  void replace(Piece piece) {
    s = s.copyWith(
      pieces: [for (final p in s.pieces) p.uid == piece.uid ? piece : p],
    );
  }

  void discard(Side side, String id) {
    final p = s.player(side);
    player(side, p.copyWith(discard: [...p.discard, id]));
  }

  void remove(Set<int> ids) {
    final old = s.front;
    s = s.copyWith(pieces: s.pieces.where((p) => !ids.contains(p.uid)));
    if (old != s.front) events.add(GameEvent(EventType.capture, side: s.front));
  }

  void run(GameAction action) {
    final side = s.active;
    switch (action) {
      case Mulligan(:final indices):
        final p = s.player(side);
        final returned = <String>[];
        final hand = p.hand.toList();
        // 换出的牌先放在一旁，补满之后才洗回牌库。
        for (final i in indices.toList()..sort()) {
          returned.add(hand[i]);
          hand[i] = p.deck[returned.length - 1];
        }
        if (returned.isNotEmpty) {
          final (deck, next) = XorShift32(s.rng)
              .shuffle([...p.deck.skip(returned.length), ...returned]);
          player(side, p.copyWith(hand: hand, deck: deck));
          s = s.copyWith(rng: next.state);
        }
        events.add(
          GameEvent(EventType.mulligan, side: side, value: indices.length),
        );
        // 两次换牌按先后手进行。第二次完成后由先手开始，不交换视角。
        if (s.revision == 0) {
          s = s.copyWith(active: side.other);
        } else {
          begin(side.other);
        }
      case Play():
        play(action);
      case Advance(:final unit, :final slot):
        final u = s.piece(unit)!;
        final capture = s.front == null;
        pay(side, rules[u.cardId].operation);
        final moved = u.copyWith(
          lane: Lane.front,
          slot: slot,
          moved: true,
          traits: u.traits.difference({Trait.smoke}),
        );
        s = s.copyWith(pieces: insertInLine(s.pieces, moved));
        events.add(
          GameEvent(EventType.advance, side: side, source: unit, slot: slot),
        );
        if (capture) {
          events.add(GameEvent(EventType.capture, side: side, source: unit));
          fire(moved, Trigger.capture, source: moved);
        }
      case Attack():
        fight(action);
      case Disarm(:final index):
        final p = s.player(side);
        final secrets = p.secrets.toList();
        final id = secrets.removeAt(index);
        final credits = min(
          max(p.creditCeiling, p.credits),
          p.credits + rules[id].cost,
        );
        player(
          side,
          p.copyWith(hand: [...p.hand, id], secrets: secrets, credits: credits),
        );
        events.add(
          GameEvent(
            EventType.credits,
            side: side,
            code: 'disarm',
            value: credits - p.credits,
          ),
        );
      case CallReserve():
        // 后手可在任一己方行动回合调用一次预备补给，不改变永久上限。
        final p = s.player(side);
        player(side, p.copyWith(reserve: false, credits: p.credits + 1));
        events.add(
          GameEvent(EventType.credits, side: side, value: 1, code: 'reserve'),
        );
      case EndTurn():
        turnTriggers(side, Trigger.turnEnd);
        if (!finished) begin(side.other);
      case Resign():
        win(side.other);
    }
  }

  void win(Side side) {
    if (finished) return;
    s = s.copyWith(phase: Phase.finished, winner: side);
    events.add(GameEvent(EventType.victory, side: side));
  }

  void turnTriggers(Side side, Trigger trigger) {
    // 只处理阶段开始时还在场的单位。新召唤的单位不能重复插队。
    for (final original in s.pieces.where((p) => p.owner == side)) {
      if (finished) return;
      final unit = s.piece(original.uid);
      if (unit != null) fire(unit, trigger, source: unit);
    }
  }

  void begin(Side side) {
    final p = s.player(side);
    final capacity = min(creditLimit, p.capacity + 1);
    // A counter protects the next opposing turn only. Return untriggered
    // cards before drawing. They already occupied hand capacity.
    player(
      side,
      p.copyWith(
        credits: capacity,
        capacity: capacity,
        hand: [...p.hand, ...p.secrets],
        secrets: const [],
      ),
    );
    s = s.copyWith(
      turn: s.turn + 1,
      phase: Phase.battle,
      active: side,
      pieces: s.pieces.map(
        (u) => u.owner != side
            ? u.ambushUsed
                  ? u.copyWith(ambushUsed: false)
                  : u
            : u.copyWith(moved: false, attacks: 0, fresh: false),
      ),
    );
    events.add(GameEvent(EventType.turn, side: side, value: s.turn));
    if (s.turn > 2) draw(side, 1, 0);
    if (finished) return;
    for (final u in s.pieces.where(
      (p) => p.owner == side && p.has(Trait.mobilize),
    )) {
      replace(
        u.copyWith(
          attack: u.attack + 1,
          health: u.health + 1,
          maxHealth: u.maxHealth + 1,
        ),
      );
      events.add(
        GameEvent(EventType.buff, side: side, target: u.uid, value: 1),
      );
    }
    turnTriggers(side, Trigger.turnStart);
  }

  void draw(Side side, int count, int depth) {
    for (var i = 0; i < count && !finished; i++) {
      budget.spend(depth);
      final p = s.player(side);
      if (p.deck.isEmpty) {
        final penalty = p.fatigue + 1;
        player(side, p.copyWith(fatigue: penalty));
        events.add(GameEvent(EventType.fatigue, side: side, value: penalty));
        hits([(hq(side), penalty, null)], depth, ignoreArmor: true);
      } else {
        final overflow = p.handSize >= handLimit;
        player(
          side,
          p.copyWith(
            deck: p.deck.skip(1),
            hand: overflow ? p.hand : [...p.hand, p.deck.first],
          ),
        );
        if (overflow) discard(side, p.deck.first);
        events.add(
          GameEvent(
            overflow ? EventType.overdraw : EventType.draw,
            side: side,
            cardId: overflow ? p.deck.first : null,
          ),
        );
      }
    }
  }

  void pay(Side side, int amount) {
    final p = s.player(side);
    player(side, p.copyWith(credits: p.credits - amount));
    if (amount > 0) {
      events.add(GameEvent(EventType.credits, side: side, value: -amount));
    }
  }

  void play(Play action) {
    final side = s.active;
    final p = s.player(side);
    final hand = p.hand.toList();
    final card = rules[hand.removeAt(action.index)];
    player(side, p.copyWith(hand: hand));
    pay(side, card.cost);
    // 先支付并离手，再进入反制窗口。被取消的卡直接进弃牌区。
    if (interrupt(Trigger.enemyPlay, card: card) || finished) {
      discard(side, card.id);
      return;
    }
    switch (card.kind) {
      case CardKind.counter:
        final now = s.player(side);
        player(side, now.copyWith(secrets: [...now.secrets, card.id]));
        events.add(GameEvent(EventType.secretSet, side: side));
      case CardKind.order:
        discard(side, card.id);
        events.add(
          GameEvent(
            EventType.order,
            side: side,
            cardId: card.id,
            target: action.target,
          ),
        );
        execute(card, Trigger.deploy, _Context(side, chosen: action.target), 0);
      default:
        deploy(side, card, action.slot!, 0, chosen: action.target);
    }
  }

  void deploy(Side side, CardDef card, int slot, int depth, {int? chosen}) {
    budget.spend(depth);
    // A counter may change the formation between selection and resolution.
    final count = s.pieces
        .where((p) => p.owner == side && p.lane == Lane.support)
        .length;
    if (count >= laneSize) {
      discard(side, card.id);
      return;
    }
    slot = min(slot, count);
    var unit = Piece.deploy(s.nextUid, side, card, slot);
    if (unit.has(Trait.mountain)) {
      final n = s.pieces
          .where((p) => p.owner == side && p.has(Trait.mountain))
          .length;
      unit = unit.copyWith(
        attack: unit.attack + n,
        health: unit.health + n,
        maxHealth: unit.maxHealth + n,
      );
    }
    s = s.copyWith(
      nextUid: s.nextUid + 1,
      pieces: insertInLine(s.pieces, unit),
    );
    events.add(
      GameEvent(
        EventType.deploy,
        side: side,
        source: unit.uid,
        slot: slot,
        cardId: unit.cardId,
      ),
    );
    fire(unit, Trigger.deploy, source: unit, chosen: chosen, depth: depth + 1);
  }
}
