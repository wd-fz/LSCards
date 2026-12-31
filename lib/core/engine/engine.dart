import 'dart:math' show max, min;

import '../actions/action.dart';
import '../events/game_event.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/budget.dart';
import '../script/board.dart';
import '../script/language.dart';
import '../tcte/nodes.dart';
import 'credits.dart';
import 'development.dart';
import '../models/maneuver.dart';
import 'exchange.dart';
import 'filters.dart';
import 'legal.dart';
import 'random.dart';
import 'view.dart';

part 'combat.dart';
part '../script/actions.dart';
part 'campaign.dart';
part 'orders.dart';
part 'battalion.dart';
part 'operations.dart';
part 'signals.dart';
part 'conversion.dart';
part '../tcte/interpreter.dart';
part '../tcte/values.dart';
part '../tcte/advanced_effects.dart';
part '../tcte/observers.dart';
part '../tcte/schedules.dart';
part '../tcte/trace.dart';

typedef Loadout = ({String faction, List<String> cards});

final class GameEngine {
  const GameEngine(this.rules, {this.maxDepth = 24, this.maxSteps = 1024})
    : _creditRules = CreditRules.current,
      _historicalDeck = false;

  /// 旧规则只用于校验历史记录。新对局、沙盒和后续推演均走当前规则。
  const GameEngine.replayV2(this.rules)
    : _creditRules = CreditRules.v2,
      _historicalDeck = true,
      maxDepth = 24,
      maxSteps = 1024;
  // 仅用于恢复 1.2.0 或更早的已记录初始手牌。沿用当前交火规则。
  const GameEngine.replayV3(this.rules)
    : _creditRules = CreditRules.slotBound,
      _historicalDeck = true,
      maxDepth = 24,
      maxSteps = 1024;
  const GameEngine.replayV4(this.rules)
    : _creditRules = CreditRules.slotBound,
      _historicalDeck = false,
      maxDepth = 24,
      maxSteps = 1024;

  final CreditRules _creditRules;
  bool get _legacy => _creditRules == CreditRules.v2;
  final bool _historicalDeck;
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
      if (loadout.cards.any((id) => id.startsWith(':'))) {
        throw const FormatException('Captured copies cannot start in a deck');
      }
      if (!_historicalDeck &&
          loadout.cards.any((id) => rules[id].eliteOutside(loadout.faction))) {
        throw const FormatException(
          'Elite cards must belong to the main nation',
        );
      }
      pieces.add(
        Piece.deploy(
          side.index + 1,
          side,
          hq,
          0,
          fresh: false,
          legacy: _legacy,
        ),
      );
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

  /// 旧回放仍逐帧保留原始数值。转成可操作的续局或推演时才清理旧版溢出。
  MatchState resumeV2(MatchState state) {
    Commander normalize(Commander p) => p.copyWith(
      credits: CreditBalance(
        p,
        rules,
        edition: CreditRules.slotBound,
      ).available,
    );
    return state.copyWith(
      a: normalize(state.a),
      b: normalize(state.b),
      pieces: state.pieces.map(
        (p) => p.has(Trait.smoke) && !p.canReceiveSmoke(rules[p.cardId].kind)
            ? p.copyWith(traits: p.traits.difference({Trait.smoke}))
            : p,
      ),
    );
  }

  PlayerView view(
    MatchState state,
    Side side, {
    bool simultaneousOpening = false,
  }) {
    final legality = Legality(rules, creditRules: _creditRules);
    // Offer the other seat the same selection UI without changing the
    // authoritative actor, RNG, or the order of actions in existing replays.
    final legal =
        simultaneousOpening &&
            state.phase == Phase.mulligan &&
            state.revision == 0 &&
            side != state.active
        ? <GameAction>[...legality.openingChoices(state.player(side))]
        : legality.choices(state, side).toList();
    if (!legal.any((a) => a is CallReserve)) {
      return PlayerView.project(
        state,
        side,
        legal,
        rules: rules,
        creditRules: _creditRules,
      );
    }
    final p = state.player(side);
    final boosted = p.copyWith(
      credits: CreditBalance(p, rules, edition: _creditRules).change(1),
      reserve: false,
    );
    final projected = side == Side.a
        ? state.copyWith(a: boosted)
        : state.copyWith(b: boosted);
    return PlayerView.project(
      state,
      side,
      legal,
      rules: rules,
      creditRules: _creditRules,
      projected: legality.choices(projected, side),
    );
  }

  Transition apply(
    MatchState state,
    Side actor,
    GameAction action, {
    bool allowOffTurnResign = false,
    bool replayOldPk36 = false,
    List<RuleTrace>? trialTrace,
  }) {
    Transition rejected(String code) => Transition(state, [
      GameEvent(EventType.error, side: actor, code: code),
    ]);

    // Only an authenticated friend match can concede from the waiting seat.
    final concede =
        allowOffTurnResign &&
        actor != state.active &&
        state.phase != Phase.finished &&
        action is Resign;
    if (!concede &&
        !Legality(
          rules,
          creditRules: _creditRules,
        ).accepts(state, actor, action)) {
      return rejected('illegal');
    }
    final resolution = _Resolution(
      state,
      rules,
      ExecutionBudget(maxDepth: maxDepth, steps: maxSteps),
      _creditRules,
      trialTrace,
      replayOldPk36,
    );
    try {
      if (concede) {
        resolution.win(actor.other);
      } else {
        resolution.run(action);
        resolution.checkReinforcements();
        resolution.publicCards();
      }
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
  _Resolution(
    this.s,
    this.rules,
    this.budget,
    this.creditRules,
    this.trace,
    this.replayOldPk36,
  );
  final bool replayOldPk36;
  final List<RuleTrace>? trace;
  final CreditRules creditRules;
  bool get legacy => creditRules == CreditRules.v2;
  int _pendingCounter = 0;
  CreditBalance balance(Side side) => CreditBalance(
    s.player(side),
    rules,
    pending: side == s.active ? _pendingCounter : 0,
    edition: creditRules,
  );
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

  void traitEvent(Piece p, Trait trait, int amount) {
    if (amount == 0) return;
    events.add(
      GameEvent(
        EventType.trait,
        side: p.owner,
        target: p.uid,
        code: trait.name,
        value: amount,
      ),
    );
  }

  void discard(Side side, String id) {
    final p = s.player(side);
    player(side, p.copyWith(discard: [...p.discard, id]));
  }

  void unlinkPartners(Set<int> leaving) {
    for (final u in s.pieces) {
      if (u.links.isEmpty || leaving.contains(u.uid)) continue;
      var next = u;
      for (final e in u.links.entries) {
        if (!leaving.contains(e.key)) continue;
        next = next.withLink(e.key, 0);
        events.add(
          GameEvent(
            EventType.link,
            side: u.owner,
            source: e.key,
            target: u.uid,
            value: -e.value,
          ),
        );
      }
      if (next != u) replace(next);
    }
  }

  void remove(Set<int> ids) {
    final old = s.front;
    unlinkPartners(ids);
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
        // 两份换牌选择按先后手顺序结算，双方确认后才开始第一回合。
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
        if (u.has(Trait.smoke)) traitEvent(u, Trait.smoke, -1);
        if (capture) {
          events.add(GameEvent(EventType.capture, side: side, source: unit));
        }
        if (u.has(Trait.smoke)) smokeLifted(moved);
        onMarch(moved);
        if (finished || s.piece(unit) == null) return;
        // Only the advancing unit entered the line. A change of command or
        // an in-place conversion may change ownership or identity, not lane.
        fire(
          s.piece(unit)!,
          capture ? Trigger.capture : Trigger.enterFront,
          source: moved,
        );
      case Attack():
        fight(action);
      case Disarm(:final index):
        // Only the historical action validator can reach this case.
        assert(creditRules != CreditRules.current);
        final p = s.player(side);
        final secrets = p.secrets.toList();
        final id = secrets.removeAt(index);
        final credits = CreditBalance(
          p.copyWith(secrets: secrets),
          rules,
          edition: creditRules,
        ).change(rules[id].cost);
        player(side, p.disarm(index, credits));
      case CallReserve():
        supply(side, 1, reserve: true);
      case EndTurn():
        turnTriggers(side, Trigger.turnEnd);
        if (finished) return;
        // 压制持续至该单位拥有者的下一个回合结束，期间仍可反击。
        for (final u in s.pieces.where(
          (p) => p.owner == side && p.pinned && p.pinnedUntil <= s.turn,
        )) {
          replace(u.copyWith(pinnedUntil: 0));
          events.add(
            GameEvent(EventType.pin, side: side, target: u.uid, value: 0),
          );
        }
        closeCampaignTurn(side);
        clearLimits();
        expireRules();
        begin(side.other);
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
    final present = s.pieces;
    scheduled(trigger, side, 0);
    for (final original in present.where((p) => p.owner == side)) {
      if (finished) return;
      final unit = s.piece(original.uid);
      if (unit != null &&
          unit.owner == side &&
          unit.cardId == original.cardId) {
        fire(unit, trigger, source: unit);
      }
    }
  }

  void begin(Side side) {
    // Skipped turns do not refresh cards, slots or actions. Use the actual
    // active seat instead of relying on global turn parity.
    while (s.player(side).count('skip') > 0) {
      increment(side, 'skip', -1);
      side = side.other;
    }
    final p = s.player(side);
    final capacity = nextTurnCapacity(p.capacity);
    // A counter protects the next opposing turn only. Return untriggered
    // cards before drawing. They already occupied hand capacity.
    player(
      side,
      p.copyWith(
        credits: capacity,
        capacity: capacity,
        coveredCost: 0,
        formation: s.startingFormation(rules, side),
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
    // 免疫持续至该方下回合开始。先解除，再结算抽空伤害和回合开始能力。
    for (final u in s.pieces.where((p) => p.owner == side && p.immune)) {
      replace(u.copyWith(immune: false));
      events.add(
        GameEvent(EventType.immunity, side: side, target: u.uid, value: 0),
      );
    }
    scheduled(Trigger.refill, side, 0);
    if (finished) return;
    openCampaignTurn(side, grew: capacity > p.capacity);
    if (finished) return;
    if (s.turn > 2) draw(side, 1, 0);
    if (finished) return;
    for (final u in s.pieces.where(
      (p) => p.owner == side && p.has(Trait.mobilize),
    )) {
      boost(u, 1, 1, code: Trait.mobilize.name);
    }
    turnTriggers(side, Trigger.turnStart);
  }

  Piece boost(Piece unit, int power, int defense, {String? code}) {
    final changed = unit.boost(
      (rules[unit.cardId].kind == CardKind.headquarters ||
              activeRule(rules, unit, Maneuver.puppet) ||
              passiveOn(rules, unit, Passive.fixedAttack))
          ? 0
          : power,
      defense,
    );
    replace(changed);
    final attackDelta = changed.attack - unit.attack;
    final defenseDelta = changed.health - unit.health;
    if (attackDelta != 0 || defenseDelta != 0) {
      events.add(
        GameEvent(
          EventType.buff,
          side: unit.owner,
          target: unit.uid,
          value: attackDelta,
          defense: defenseDelta,
          code: code,
        ),
      );
    }
    return changed;
  }

  void draw(Side side, int count, int depth) {
    if (s.player(side).count("noDraw") != 0) return;
    for (var i = 0; i < count && !finished; i++) {
      budget.spend(depth);
      final p = s.player(side);
      if (p.deck.isEmpty) {
        final penalty = p.fatigue + 1;
        player(side, p.copyWith(fatigue: penalty));
        events.add(GameEvent(EventType.fatigue, side: side, value: penalty));
        hits([(hq(side), penalty, null)], depth, ignoreArmor: true);
      } else {
        if (onDraw(side, p.deck.first, depth)) continue;
        final overflow = p.handSize >= handLimit;
        final event = GameEvent(
          overflow ? EventType.overdraw : EventType.draw,
          side: side,
          cardId: overflow ? p.deck.first : null,
        );
        final deck = p.deck.skip(1);
        if (overflow) {
          player(side, p.copyWith(deck: deck));
          discard(side, p.deck.first);
        } else {
          player(side, p.withDraw(p.deck.first, event, deck: deck));
        }
        events.add(event);
      }
    }
  }

  void pay(Side side, int amount, {bool concealed = false}) {
    final p = s.player(side);
    player(side, p.copyWith(credits: balance(side).available - amount));
    if (amount > 0 && !concealed) {
      events.add(GameEvent(EventType.credits, side: side, value: -amount));
    }
  }

  void play(Play action) {
    final side = s.active;
    final p = s.player(side);
    final card = rules[p.hand[action.index]];
    final selected = action.handTarget;
    final held = selected == null
        ? null
        : selected > action.index
        ? selected - 1
        : selected;
    // Only the preview may fall back to the printed cost. Paying a broken
    // scripted price must reject the entire action and report its source.
    final price = inHand(
      rules,
      s,
      side,
      card.id,
      budget: budget,
      logger: trace == null ? null : (b) => scriptLogger(card, b, 'price'),
    ).cost;
    player(side, p.withoutCard(action.index));
    // 反制的扣费与退款不写入公共事件。己方从自己的视角读取余额。
    pay(side, price, concealed: card.kind == CardKind.counter);
    if (card.kind == CardKind.order && p.count('discount') > 0) {
      track(side, 'discount', 0);
    }
    // 协力是手牌打出时的代价。援军、复制及其他召唤不计入，先于反制结算。
    final cost = cooperationCost(card, p.formation, p.morale);
    if (cost > 0) {
      moraleHit(side, cost);
      if (finished) {
        discard(side, card.id);
        return;
      }
    }
    final declaration = events.length;
    // 反制还未入列时，在反应窗口内也要对对手隐藏这笔支付。
    if (card.kind == CardKind.counter) _pendingCounter = card.cost;
    // 先支付并离手，再进入反制窗口。被取消的卡直接进弃牌区。
    final cancelled = interrupt(
      Trigger.enemyPlay,
      card: card,
      scriptTarget: action.target == null ? null : s.piece(action.target!),
    );
    _pendingCounter = 0;
    // 指令先亮牌。未被取消时，先播完反制，再在棋盘上表现原指令。
    if (card.kind == CardKind.order) {
      events.insert(
        declaration,
        GameEvent(
          EventType.order,
          side: side,
          cardId: card.id,
          target: action.target,
          responseEvents: cancelled || finished
              ? 0
              : events.length - declaration,
        ),
      );
    }
    if (cancelled || finished) {
      discard(side, card.id);
      return;
    }
    switch (card.kind) {
      case CardKind.counter:
        final now = s.player(side);
        // A private zone transfer produces no public event, including on
        // disarm. Only a successful interrupt publishes the card.
        player(side, now.armFrom(p, action.index));
      case CardKind.order:
        discard(side, card.id);
        final audience = s.pieces;
        execute(
          card,
          Trigger.deploy,
          _Context(
            side,
            chosen: action.target,
            order: true,
            held: held,
            orderCard: card,
            option: action.option,
          ),
          0,
        );
        announce(
          Trigger.allyOrder,
          Trigger.enemyOrder,
          side,
          0,
          card: card,
          audience: audience,
        );
      default:
        deploy(
          side,
          card,
          action.slot!,
          0,
          chosen: action.target,
          held: held,
          option: action.option,
        );
    }
  }

  void deploy(
    Side side,
    CardDef card,
    int slot,
    int depth, {
    int? chosen,
    int? held,
    String? option,
    Lane lane = Lane.support,
  }) {
    budget.spend(depth);
    // A counter may change the formation between selection and resolution.
    final count = s.pieces
        .where((p) => p.owner == side && p.lane == lane)
        .length;
    if (count >= laneSize) {
      discard(side, card.id);
      return;
    }
    slot = min(slot, count);
    final audience = s.pieces;
    var unit = Piece.deploy(s.nextUid, side, card, slot, legacy: legacy);
    if (lane == Lane.front) {
      if (s.front == null) {
        events.add(GameEvent(EventType.capture, side: side, source: unit.uid));
      }
      unit = unit.copyWith(lane: lane);
    }
    // 召唤多个单位时依次入场。前一个已在队形中，后一个可以计入它。
    final entry = entryDefense(
      s.pieces,
      side,
      card,
      rules: rules,
      budget: budget,
      depth: depth,
      logger: trace == null ? null : (b) => scriptLogger(card, b, 'entry'),
    );
    final n = legacy && unit.has(Trait.mountain)
        ? s.pieces.where((p) => p.owner == side && p.has(Trait.mountain)).length
        : mountainBonus(rules, s.pieces, side, card);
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
        code: lane == Lane.front ? "front" : null,
        cardId: unit.has(Trait.covert) ? null : unit.cardId,
      ),
    );
    if (n > 0) unit = boost(unit, n, n, code: Trait.mountain.name);
    if (entry > 0) {
      unit = boost(
        unit,
        0,
        entry,
        code: card.resistance > 0 ? Trait.resistance.name : null,
      );
    } else if (entry < 0) {
      // 抵抗自伤按能力伤害结算，和受伤、亡计、死亡补位共用一次事务。
      hits([(unit, -entry, unit)], depth + 1, ignoreArmor: true, fixed: true);
      if (finished) return;
      final live = s.piece(unit.uid);
      if (live == null || live.cardId != card.id) return;
      unit = live;
    }
    if (card.resistance > 0) {
      onResistance(side, depth + 1, source: unit);
      if (finished || s.piece(unit.uid) == null) return;
      unit = s.piece(unit.uid)!;
    }
    fire(
      unit,
      Trigger.deploy,
      source: unit,
      chosen: chosen,
      held: held,
      option: option,
      depth: depth + 1,
    );
    announce(
      Trigger.allyDeploy,
      Trigger.enemyDeploy,
      side,
      depth,
      source: unit,
      audience: audience,
    );
  }
}
