import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import '../../tool/credit_audit.dart';
import 'fixture.dart';

void main() {
  final g = engine([
    card('big', CardKind.tank, cost: 2, op: 2),
    card(
      'costlyCounter',
      CardKind.counter,
      cost: 2,
      abilities: [
        Ability(Trigger.enemyAttack, [cancel]),
      ],
    ),
    spell('fuel', [const Effect(EffectType.credits, amount: 4)]),
    spell('drain', [const Effect(EffectType.credits, amount: -9)]),
  ]);

  test('旧版第一回合 2/1 的入口对两个座位和每档人机均关闭', () {
    final army = (faction: 'n', cards: List.filled(39, 'big'));
    for (final first in Side.values) {
      var s = g.start(army, army, seed: 12345, first: first);
      for (final a in [Mulligan(), Mulligan(), const EndTurn()]) {
        s = act(s, a, game: g).state;
      }
      final side = first.other;
      final view = g.view(s, side);
      expect(view.me.reserve, isTrue);
      expect((view.me.credits, view.me.capacity), (1, 1));
      expect(view.afterReserve, isEmpty);
      expect(view.legal.whereType<Play>(), isEmpty);
      for (final level in Difficulty.values) {
        expect(Opponent(g.rules, level: level).choose(view), isA<EndTurn>());
      }
      for (final a in [const CallReserve(), const Play(0, slot: 0)]) {
        final t = g.apply(s, side, a);
        expect(t.accepted, isFalse);
        expect(t.state, same(s));
      }
    }
  });

  test('人机保留无收益的补给，有缺口并可接续出牌时才使用', () {
    for (final level in Difficulty.values) {
      final ai = Opponent(g.rules, level: level);
      GameAction choose(MatchState s) => ai.choose(g.view(s, Side.a));
      var s = arena(cp: 2, hand: ['fuel', 'big']);
      expect((choose(s) as Play).index, 1);
      s = s.copyWith(a: s.a.copyWith(credits: 1));
      expect((choose(s) as Play).index, 0);
      final refueled = act(s, choose(s), game: g).state;
      expect(refueled.a.credits, 2);
      expect((choose(refueled) as Play).index, 0);
      final unused = s.copyWith(a: s.a.copyWith(hand: ['fuel']));
      expect(choose(unused), isA<EndTurn>());
      final reserved = s.copyWith(a: s.a.copyWith(secrets: ['counter']));
      expect(choose(reserved), isA<EndTurn>());
    }
  });

  test(
    'a restored overfilled wallet cannot authorize a card, move or attack',
    () {
      final s = arena(
        cp: 1,
        hand: ['big'],
        pieces: [
          unit(3, Side.a, 'big', 0, game: g),
          unit(4, Side.a, 'big', 0, front: true, game: g),
        ],
      );
      final invalid = s.copyWith(a: s.a.copyWith(credits: 3, reserve: true));
      for (final a in [
        const Play(0, slot: 0),
        const Attack(4, 2),
        const Advance(3, 1),
        const CallReserve(),
      ]) {
        expect(g.apply(invalid, Side.a, a).accepted, isFalse);
      }
      expect(g.view(invalid, Side.a).me.credits, 1);
      expect(g.view(invalid, Side.b).opponent.credits, 1);
    },
  );

  test(
    'refill caps at usable slots and cannot duplicate an armed counter refund',
    () {
      final start = arena(
        cp: 4,
        hand: ['costlyCounter', 'counter', 'fuel', 'drain'],
      );
      var s = start.copyWith(a: start.a.copyWith(reserve: true));
      for (var i = 0; i < 2; i++) {
        final armed = act(s, const Play(0), game: g);
        expect(armed.events.where((e) => e.type == EventType.credits), isEmpty);
        s = armed.state;
      }
      expect(s.a.credits, 1);
      expect(g.view(s, Side.b).opponent.credits, 4);
      expect(g.apply(s, Side.a, const CallReserve()).accepted, isFalse);
      final fueled = act(s, const Play(0), game: g);
      s = fueled.state;
      expect(
        fueled.events
            .where((e) => e.type == EventType.credits)
            .map((e) => e.value),
        [-1, 1],
      );
      expect(s.a.credits, 1);
      expect(g.view(s, Side.b).opponent.credits, 4);
      s = act(s, const Disarm(0), game: g).state;
      expect(s.a.credits, 3);
      s = act(s, const Disarm(0), game: g).state;
      expect(s.a.credits, 4);
      final drained = act(s, const Play(0), game: g);
      expect(drained.state.a.credits, 0);
      expect(drained.events.last.value, -3);
      expect(
        g
            .view(drained.state, Side.a)
            .afterReserve
            .whereType<Play>()
            .map((a) => a.index),
        [1],
      );
      final refilled = act(drained.state, const CallReserve(), game: g).state;
      expect(refilled.a.credits, 1);
      expect(g.apply(refilled, Side.a, const CallReserve()).accepted, isFalse);
    },
  );

  test('credits earned by capture cannot unlock a unit above capacity', () {
    final engine2 = engine([
      card(
        'scout',
        CardKind.infantry,
        abilities: [
          Ability(Trigger.capture, [
            const Effect(EffectType.credits, amount: 4),
          ]),
        ],
      ),
      card('heavy', CardKind.infantry, cost: 3),
    ]);
    final s = arena(
      cp: 2,
      hand: ['heavy'],
      pieces: [unit(3, Side.a, 'scout', 1, game: engine2)],
    );
    final t = act(s, const Advance(3, 0), game: engine2);
    expect(t.state.a.credits, 2);
    expect(t.events.last.value, 1);
    expect(
      engine2.apply(t.state, Side.a, const Play(0, slot: 0)).accepted,
      isFalse,
    );
  });

  test(
    'all AI levels use the same ledger for every paired starter, in both seats',
    () {
      final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
      final rules = pack.rules;
      final match = GameEngine(rules);
      final audit = CreditAudit(rules);
      final decks = [
        for (final f in rules.mainFactions) Deck.starter(rules, f.id, f.id),
        ...presets(pack, strict: true),
      ];
      for (final difficulty in Difficulty.values) {
        final bot = Opponent(rules, level: difficulty);
        for (final (i, deck) in decks.indexed) {
          for (final first in Side.values) {
            var state = match.start(
              deck.loadout,
              decks[(i + 1) % decks.length].loadout,
              seed: 12345 + i * 977,
              first: first,
            );
            while (state.winner == null) {
              if (state.revision >= 500) fail('stalled match');
              final v = match.view(state, state.active);
              final a = bot.choose(v);
              final t = match.apply(state, v.side, a);
              audit.check(state, v, a, t);
              state = t.state;
            }
          }
        }
      }
      expect(audit.plays, greaterThan(500));
      expect(audit.operations, greaterThan(500));
      expect(audit.reserves, isPositive);
      expect(audit.supplies, isPositive);
      expect(audit.counters, isPositive);
    },
  );
}
