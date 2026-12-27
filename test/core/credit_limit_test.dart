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

  test('后手在 1/1 可用一次补给到 2/1，双方和三档人机都按可用点数支付', () {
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
      expect(view.legal.whereType<Play>(), isEmpty);
      expect(view.afterReserve.whereType<Play>(), isNotEmpty);
      expect(g.apply(s, side, const Play(0, slot: 0)).accepted, isFalse);
      for (final level in Difficulty.values) {
        expect(
          Opponent(g.rules, level: level).choose(view),
          isA<CallReserve>(),
        );
      }
      s = act(s, const CallReserve(), game: g).state;
      expect((s.player(side).credits, s.player(side).capacity), (2, 1));
      expect(g.apply(s, side, const CallReserve()).accepted, isFalse);
      expect(
        act(s, const Play(0, slot: 0), game: g).state.player(side).credits,
        0,
      );
    }
  });

  test('人机用纯补给解锁高费牌，不为空手浪费补给', () {
    for (final level in Difficulty.values) {
      final ai = Opponent(g.rules, level: level);
      GameAction choose(MatchState s) => ai.choose(g.view(s, Side.a));
      var s = arena(cp: 2, hand: ['fuel', 'big']);
      expect((choose(s) as Play).index, 1);
      s = s.copyWith(a: s.a.copyWith(credits: 1));
      expect((choose(s) as Play).index, 0);
      final refueled = act(s, choose(s), game: g).state;
      expect(refueled.a.credits, 4);
      expect((choose(refueled) as Play).index, 0);
      final unused = s.copyWith(a: s.a.copyWith(hand: ['fuel']));
      expect(choose(unused), isA<EndTurn>());
    }
  });

  test('临时点数能支付部署、推进和攻击，但不能超出现有点数', () {
    final start = arena(
      cp: 1,
      hand: ['fuel', 'big'],
      pieces: [
        unit(3, Side.a, 'big', 0, game: g),
        unit(4, Side.a, 'big', 0, front: true, game: g),
      ],
    );
    final s = act(start, const Play(0), game: g).state;
    expect((s.a.credits, s.a.capacity), (4, 1));
    for (final action in [
      const Play(0, slot: 0),
      const Advance(3, 1),
      const Attack(4, 2),
    ]) {
      expect(act(s, action, game: g).state.a.credits, 2);
      final poor = s.copyWith(a: s.a.copyWith(credits: 1));
      expect(g.apply(poor, Side.a, action).accepted, isFalse);
    }
    final normal = act(
      act(s, const EndTurn(), game: g).state,
      const EndTurn(),
      game: g,
    ).state;
    expect((normal.a.credits, normal.a.capacity), (2, 2));
  });

  test('已激活的反制无法手动取回，补给可到24，公开余额不会在付款时泄露反制', () {
    final start = arena(
      cp: 24,
      hand: ['costlyCounter', 'counter', 'fuel', 'big', 'drain'],
    );
    var s = start.copyWith(a: start.a.copyWith(reserve: true));
    for (var i = 0; i < 2; i++) {
      final armed = act(s, const Play(0), game: g);
      expect(armed.events, isEmpty);
      s = armed.state;
      expect(g.view(s, Side.b).opponent.credits, 24);
      expect(g.apply(s, Side.a, Disarm(i)).accepted, isFalse);
    }
    expect(s.a.credits, 21);
    final fueled = act(s, const Play(0), game: g);
    s = fueled.state;
    expect(s.a.credits, 24);
    expect(
      fueled.events
          .where((e) => e.type == EventType.credits)
          .map((e) => e.value),
      [-1, 1],
    );
    expect(g.apply(s, Side.a, const CallReserve()).accepted, isFalse);
    expect(MatchState.fromJson(s.toJson()).hash, s.hash);
    s = act(s, const Play(0, slot: 0), game: g).state;
    expect(s.a.credits, 22);
    expect(g.view(s, Side.b).opponent.credits, 22);
    s = act(s, const Play(0), game: g).state;
    expect(s.a.credits, 12);
    expect(g.view(s, Side.b).opponent.credits, 12);
    s = act(s, const EndTurn(), game: g).state;
    expect(s.a.secrets, ['costlyCounter', 'counter']);
    s = act(s, const EndTurn(), game: g).state;
    expect((s.a.credits, s.a.capacity, s.a.coveredCost), (24, 24, 0));
    expect(s.a.secrets, isEmpty);
    expect(s.a.hand, ['costlyCounter', 'counter', 'foot']);
  });

  test('负补给最低为零，补给与预备补给都以24为硬上限', () {
    var s = arena(cp: 2, hand: ['drain', 'fuel']);
    s = act(s, const Play(0), game: g).state;
    expect(s.a.credits, 0);
    s = s.copyWith(a: s.a.copyWith(credits: 23, reserve: true));
    expect(act(s, const CallReserve(), game: g).state.a.credits, 24);
    final t = act(s, const Play(0), game: g);
    expect(t.state.a.credits, 24);
    expect(t.events.last.value, 2);
    expect(g.view(t.state, Side.a).afterReserve, isEmpty);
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
