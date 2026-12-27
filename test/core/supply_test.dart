import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final rules = pack.rules;
  final g = GameEngine(
    RuleBook(
      cards: [...baseCards, ...rules.cards.values],
      factions: [const Faction('n', 'hq'), ...rules.factions.values],
    ),
  );
  MatchState go(MatchState s, GameAction action) =>
      act(s, action, game: g).state;
  MatchState round(MatchState s) => go(go(s, const EndTurn()), const EndTurn());
  (int, int) wallet(MatchState s) => (s.a.credits, s.a.capacity);

  test('每个阵营新增一张跳费牌，五套联合预组各有两张', () {
    final prior = pack.beforeSupply!;
    final edition = pack.beforeManuscript!;
    final added = pack.beforeInterdiction!.rules.cards.values.where(
      (c) => !prior.rules.cards.containsKey(c.id),
    );
    expect(
      added.map((c) => c.faction),
      unorderedEquals(edition.rules.factions.keys),
    );
    for (final card in added) {
      expect(card.collectible, isTrue);
      expect(card.effects.where((e) => e.type.addsSlots), hasLength(1));
      expect(pack.description(card.id), contains('指挥点槽'));
    }
    for (final deck in presets(edition, strict: true)) {
      expect(
        deck.cards.where(added.map((card) => card.id).contains),
        hasLength(2),
      );
      expect(deck.alliedCount(rules), 12);
    }
  });

  test('沙漠油车队先扣 2 再补 4，可超槽到 24，超出的点数能继续花费', () {
    for (final (credits, slots, result) in [
      (2, 4, 4),
      (3, 3, 5),
      (3, 4, 5),
      (12, 12, 14),
      (23, 12, 24),
      (24, 24, 24),
    ]) {
      final start = arena(cp: slots, hand: ['dune.fuel', 'tide.quay']);
      final s = start.copyWith(a: start.a.copyWith(credits: credits));
      final step = act(s, const Play(0), game: g);
      expect(wallet(step.state), (result, slots));
      expect(
        step.events
            .where((e) => e.type == EventType.credits)
            .map((e) => e.value),
        [-2, result - credits + 2],
      );
      expect(g.view(step.state, Side.a).me.credits, result);
      expect(g.view(step.state, Side.b).opponent.credits, result);
      expect(
        go(step.state, const Play(0)).a.credits,
        result - 3 + (slots < 24 ? 1 : 0),
      );
    }
  });

  test('当前槽数决定自然增长，额外槽不丢失，临时点数不结转', () {
    for (var n = 0; n <= 24; n++) {
      final s = arena(cp: n, hand: ['dune.fuel']);
      for (final credits in [0, 1, 12, 24]) {
        final expected = n < 12 ? n + 1 : n;
        expect(wallet(round(s.copyWith(a: s.a.copyWith(credits: credits)))), (
          expected,
          expected,
        ));
      }
    }
    for (final (n, after, refill) in [
      (9, 11, 12),
      (10, 12, 12),
      (11, 13, 13),
      (12, 14, 14),
      (20, 22, 22),
      (23, 24, 24),
      (24, 24, 24),
    ]) {
      final played = go(arena(cp: n, hand: ['ember.works']), const Play(0));
      expect(wallet(played), (n - 3, after));
      expect(wallet(round(played)), (refill, refill));
    }
  });

  test('空槽、已填充的槽、临时补给分别结算，封顶后只计入实际新增槽', () {
    var s = arena(cp: 3, hand: ['dune.fuel', 'tide.quay'], deck: ['tide.tern']);
    s = go(s, const Play(0));
    expect(wallet(s), (5, 3));
    final t = act(s, const Play(0), game: g);
    expect(wallet(t.state), (3, 4));
    expect(t.state.a.hand, ['tide.tern']);
    expect(t.events.singleWhere((e) => e.type == EventType.capacity).value, 1);
    expect(wallet(round(t.state)), (5, 5));
    for (final (n, cp, slots) in [(11, 8, 13), (23, 19, 24), (24, 19, 24)]) {
      final start = arena(cp: n, hand: ['river.hydro']);
      final step = act(start, const Play(0), game: g);
      expect(wallet(step.state), (cp, slots));
      expect(step.state.a.hand, ['foot']);
      expect(
        step.events
            .where((e) => e.type == EventType.capacity)
            .map((e) => e.value),
        [if (n < 24) slots - n],
      );
      expect(wallet(round(step.state)), (slots, slots));
    }
    final capped = arena(cp: 24, hand: ['dune.oil', 'ember.works']);
    for (final level in Difficulty.values) {
      expect(
        Opponent(g.rules, level: level).choose(g.view(capped, Side.a)),
        isA<EndTurn>(),
      );
    }
  });

  test('单位部署、增援己方前线和亡计都按持有者增加槽', () {
    final deployed = go(
      arena(cp: 8, hand: ['pine.sappers']),
      const Play(0, slot: 0),
    );
    expect(wallet(deployed), (4, 9));
    final front = arena(
      cp: 12,
      pieces: [
        unit(3, Side.a, 'foot', 0, front: true, game: g),
        unit(4, Side.a, 'dusk.trucker', 0, game: g),
      ],
    );
    expect(wallet(go(front, const Advance(4, 1))), (12, 13));
    final victim = arena(
      cp: 12,
      pieces: [unit(3, Side.b, 'frost.hauler', 0, game: g)],
      hand: ['tide.breakwater'],
    );
    final dead = go(victim, const Play(0));
    expect(dead.piece(3), isNull);
    expect((dead.b.credits, dead.b.capacity), (3, 4));
    expect(go(dead, const EndTurn()).b.credits, 5);
  });

  test('反制取消跳费指令时保留支付，未触发的反制自动解除且不退款', () {
    final mod = engine([
      spell('expand', [const Effect(EffectType.filledCapacity, amount: 2)]),
      card(
        'vetoRamp',
        CardKind.counter,
        abilities: [
          Ability(Trigger.enemyPlay, [cancel]),
        ],
      ),
    ]);
    final start = arena(
      cp: 12,
      hand: ['expand'],
      secrets: ['counter', 'vetoRamp'],
    );
    final step = act(start, const Play(0), game: mod);
    expect(wallet(step.state), (11, 12));
    expect(step.events.where((e) => e.type == EventType.capacity), isEmpty);
    expect(step.state.b.secrets, ['counter']);
    expect(step.state.b.discard, ['vetoRamp']);
    final returned = act(step.state, const EndTurn(), game: mod).state;
    expect(returned.b.secrets, isEmpty);
    expect(returned.b.hand, ['counter', 'plane']);
    expect((returned.b.credits, returned.b.capacity), (4, 4));
  });

  test('旧版撤回可回放，续局重新保存后只在历史前缀中有效', () async {
    final prior = pack.beforeSupply!;
    final deck = Deck('海岬', 'tide', [
      'tide.radar',
      ...Deck.starter(
        prior.rules,
        'tide',
        '海岬',
      ).cards.where((id) => id != 'tide.radar').take(38),
    ]);
    final old = GameEngine.replayV4(prior.rules);
    final seed = Iterable<int>.generate(500).firstWhere(
      (i) => old
          .start(deck.loadout, deck.loadout, seed: i)
          .a
          .hand
          .contains('tide.radar'),
    );
    final setup = Lineup(a: deck, b: deck, seed: seed);
    var state = old.start(deck.loadout, deck.loadout, seed: seed);
    final history = <ActionEnvelope>[];
    void record(GameAction move) {
      history.add(
        ActionEnvelope(
          matchId: setup.matchId,
          sequence: state.revision + 1,
          playerId: state.active,
          beforeHash: state.hash,
          action: move,
        ),
      );
      state = act(state, move, game: old).state;
    }

    record(Mulligan());
    record(Mulligan());
    record(const EndTurn());
    record(const EndTurn());
    record(Play(state.a.hand.indexOf('tide.radar')));
    record(const Disarm(0));
    record(Play(state.a.hand.indexOf('tide.radar')));
    final log = MatchLog(
      setup: setup,
      rulesHash: prior.rulesHash,
      rulesRevision: 4,
      actions: history,
      finalHash: state.hash,
    );
    final game = MatchController.resume(pack, MatchLog.decode(log.code));
    addTearDown(game.close);
    expect(game.stateHash, state.hash);
    expect((await game.dispatch(Side.a, const Disarm(0))).accepted, isFalse);
    expect((await game.dispatch(Side.a, const EndTurn())).accepted, isTrue);
    expect((await game.dispatch(Side.b, const CallReserve())).accepted, isTrue);
    expect(game.view(Side.b).me.credits, 3);
    final upgraded = MatchLog.decode(game.log.code);
    expect(upgraded.cappedThrough, history.length);
    final replay = ReplayTimeline.verify(pack, upgraded);
    expect(replay.view(5, Side.a).legal.whereType<Disarm>(), isNotEmpty);
    expect(replay.view(7, Side.a).legal.whereType<Disarm>(), isEmpty);
    final again = MatchController.resume(pack, upgraded);
    addTearDown(again.close);
    expect(again.stateHash, game.stateHash);
    for (final count in [0, 5, 9, 12]) {
      final forged = MatchLog.fromJson({
        ...upgraded.toJson(),
        'cappedThrough': count,
      });
      expect(() => ReplayTimeline.verify(pack, forged), throwsFormatException);
    }
  });
}
