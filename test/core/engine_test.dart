import 'dart:convert';

import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test(
    'second player reserve is optional, temporary and can only be spent once',
    () {
      final army = (faction: 'n', cards: List.filled(24, 'foot'));
      var s = e.start(army, army, seed: 135);
      illegal(s, const CallReserve());
      s = act(act(s, Mulligan()).state, Mulligan()).state;
      illegal(s, const CallReserve());
      s = act(s, const EndTurn()).state;
      expect(e.view(s, Side.b).me.reserve, isTrue);
      expect(e.view(s, Side.a).afterReserve, isEmpty);
      expect(e.view(s, Side.b).afterReserve.whereType<CallReserve>(), isEmpty);
      final boosted = act(s, const CallReserve()).state;
      expect((boosted.b.credits, boosted.b.capacity), (2, 1));
      illegal(boosted, const CallReserve());
      s = act(s, const Play(0, slot: 0)).state;
      expect(s.b.credits, 0);
      expect(e.view(s, Side.b).afterReserve.whereType<Play>(), isNotEmpty);
      s = act(s, const CallReserve()).state;
      expect(s.b.credits, 1);
      expect(s.b.capacity, 1);
      illegal(s, const CallReserve());
      s = act(act(s, const EndTurn()).state, const EndTurn()).state;
      expect(s.b.credits, 2);
      expect(s.b.capacity, 2);
      illegal(s, const CallReserve());
    },
  );
  test('complete game: mulligan, deployment, movement, repeated attacks, HQ victory', () {
    final army = (faction: 'n', cards: List.filled(24, 'tank'));
    List<String> run() {
      var s = e.start(army, army, seed: 516);
      final hashes = [s.hash];
      expect(s.a.hand.length, 4);
      expect(s.b.hand.length, 5);
      final commands = <GameAction>[
        Mulligan([0, 2]),
        Mulligan(),
        const Play(0, slot: 1),
        const EndTurn(),
        const EndTurn(),
        const Advance(3, 0),
        const Attack(3, 2),
        const EndTurn(),
        const EndTurn(),
        const Attack(3, 2),
        const EndTurn(),
        const EndTurn(),
        const Attack(3, 2),
      ];
      for (final action in commands) {
        final before = s.hash;
        final transition = act(s, GameAction.fromJson(action.toJson()));
        expect(s.hash, before);
        s = MatchState.fromJson(
          asJson(jsonDecode(jsonEncode(transition.state.toJson()))),
        );
        hashes.add(s.hash);
      }
      expect(s.phase, Phase.finished);
      expect(s.winner, Side.a);
      expect(s.piece(2)!.health, 0);
      illegal(s, const EndTurn());
      return hashes;
    }

    expect(run(), run());
  });

  test(
    'mulligan rejects duplicates and only returns replaced cards after drawing',
    () {
      const army = (
        faction: 'n',
        cards: ['tank', 'foot', 'bomb', 'plane', 'armor', 'fog', 'gun', 'dead'],
      );
      final s = e.start(army, army, seed: 8);
      illegal(s, Mulligan([1, 1]));
      illegal(s, Mulligan([-1]));
      illegal(s, const Play(0, slot: 1));
      final done = act(s, Mulligan([3, 0])).state;
      expect(done.a.hand[0], s.a.deck.first);
      expect(done.a.hand[3], s.a.deck[1]);
      expect(done.a.deck, containsAll([s.a.hand[0], s.a.hand[3]]));
      expect(done.hash, act(s, Mulligan([0, 3])).state.hash);
    },
  );

  test('guard protects adjacent HQ and unit, indirect fire bypasses it', () {
    for (final type in ['foot', 'tank', 'gun', 'bomb']) {
      final s = arena(
        pieces: [
          unit(3, Side.a, type, 0, front: type == 'foot' || type == 'tank'),
          unit(4, Side.b, 'shield', 1),
          unit(5, Side.b, 'foot', 0),
        ],
      );
      if (type == 'foot' || type == 'tank') {
        illegal(s, const Attack(3, 2));
        illegal(s, const Attack(3, 5));
        expect(act(s, const Attack(3, 4)).state.piece(4)!.health, 1);
      } else {
        expect(act(s, const Attack(3, 2)).state.piece(2)!.health, 6);
        expect(act(s, const Attack(3, 5)).state.piece(3)!.health, 4);
      }
    }
  });

  test('air, support, front and retaliation matrix', () {
    final s = arena(
      pieces: [
        unit(3, Side.a, 'plane', 0),
        unit(4, Side.a, 'bomb', 1),
        unit(5, Side.a, 'foot', 3),
        unit(6, Side.b, 'foot', 0, front: true),
        unit(7, Side.b, 'plane', 4),
      ],
    );
    expect(act(s, const Attack(3, 2)).state.piece(2)!.health, 6);
    illegal(
      s,
      const Attack(4, 2),
    ); // The fighter in the support line intercepts.
    illegal(s, const Attack(5, 2));
    illegal(s, const Advance(5, 4));
    expect(act(s, const Attack(5, 6)).state.piece(5)!.health, 1);
    expect(act(s, const Attack(3, 6)).state.piece(3)!.health, 1);
    expect(act(s, const Attack(3, 7)).state.piece(3)!.health, 1);
    expect(act(s, const Attack(4, 7)).state.piece(4)!.health, 1);
    expect(act(s, const Attack(4, 6)).state.piece(4)!.health, 4);
    illegal(s, const Advance(4, 2));
  });

  test(
    'ambush removes attacker before damage and ordinary lethal hits trade',
    () {
      final s = arena(
        pieces: [
          unit(3, Side.a, 'foot', 0),
          unit(4, Side.b, 'trap', 1, front: true),
        ],
      );
      final first = act(s, const Attack(3, 4));
      expect(first.state.piece(3), isNull);
      expect(first.state.piece(4)!.health, 4);
      expect(first.state.piece(4)!.ambushUsed, isTrue);
      expect(first.state.piece(4)!.has(Trait.ambush), isTrue);
      expect(
        first.events.map((e) => e.type),
        isNot(contains(EventType.attack)),
      );
      final trade = act(
        arena(
          pieces: [
            unit(3, Side.a, 'foot', 1).copyWith(health: 1),
            unit(4, Side.b, 'dead', 0, front: true),
          ],
        ),
        const Attack(3, 4),
      );
      expect(trade.state.pieces.length, 2);
      expect(trade.state.front, isNull);
      expect(trade.state.piece(1)!.health, 8);
      expect(
        trade.events.map((e) => e.type),
        containsAllInOrder([
          EventType.death,
          EventType.death,
          EventType.capture,
          EventType.damage,
        ]),
      );
    },
  );

  test('smoke prevents unit attacks but allows targeted orders', () {
    final s = arena(
      hand: ['strike'],
      pieces: [unit(3, Side.a, 'gun', 1), unit(4, Side.b, 'fog', 0)],
    );
    illegal(s, const Attack(3, 4));
    expect(act(s, const Play(0, target: 4)).state.piece(4)!.health, 1);
    final moved = act(s.copyWith(active: Side.b), const Advance(4, 0)).state;
    expect(moved.piece(4)!.has(Trait.smoke), isFalse);
    final open = act(moved, const EndTurn()).state;
    expect(act(open, const Play(0, target: 4)).state.piece(4)!.health, 1);
  });

  test('armor applies per hit and fully absorbed damage does not hurt', () {
    final s = arena(
      hand: ['strike'],
      pieces: [
        unit(3, Side.a, 'gun', 1).copyWith(attack: 2),
        unit(4, Side.b, 'armor', 0),
      ],
    );
    expect(act(s, const Play(0, target: 4)).state.piece(4)!.health, 1);
    final t = act(s, const Attack(3, 4));
    expect(t.state.piece(4)!.health, 4);
    expect(t.events.last.value, 0);
  });

  test(
    'deployment and each tank action charge independently; reject stale slots',
    () {
      final s = arena(hand: ['tank', 'foot'], cp: 3);
      illegal(s, const Play(0, slot: 2));
      illegal(s, const Play(0, slot: -1));
      illegal(s, const Play(0, slot: 5));
      illegal(s, const Play(0, target: 2, slot: 0));
      illegal(s, const Play(0));
      final tank = act(s, const Play(0, slot: 0)).state;
      illegal(tank, const Play(0, slot: 3));
      expect(act(tank, const Play(0, slot: 0)).state.piece(20)!.slot, 1);
      final front = act(tank, const Advance(20, 0)).state;
      expect(front.a.credits, 1);
      expect(front.front, Side.a);
      final shot = act(front, const Attack(20, 2)).state;
      expect(shot.a.credits, 0);
      illegal(shot, const Attack(20, 2));
      illegal(shot, const Play(0, slot: 1));
      final foot = act(s, const Play(1, slot: 1)).state;
      illegal(foot, const Advance(20, 0));
      expect(e.apply(s, Side.b, const Resign()).accepted, isFalse);
      expect(act(s, const Resign()).state.winner, Side.b);
    },
  );

  test(
    'last in, first out secrets interrupt after payment and never leak on set',
    () {
      final s = arena(
        hand: ['tank', 'foot'],
        secrets: ['counter', 'stop', 'stop'],
      );
      final t = act(s, const Play(0, slot: 1));
      expect(t.state.b.secrets, ['counter', 'stop']);
      expect(t.state.a.credits, 7);
      expect(t.state.a.hand, ['foot']);
      expect(t.state.a.discard, ['tank']);
      expect(t.events.last.type, EventType.cancel);
      expect(t.state.piece(20), isNull);
      final kept = act(t.state, const Play(0, slot: 1)).state;
      expect(kept.b.secrets, ['counter', 'stop']);
      final set = act(
        arena(hand: ['counter'], pieces: [unit(3, Side.b, 'gun', 0)]),
        const Play(0),
      );
      expect(
        jsonEncode(set.events.map((x) => x.toJson()).toList()),
        isNot(contains('counter')),
      );
      final switched = act(set.state, const EndTurn()).state;
      final shot = act(switched, const Attack(3, 1));
      expect(shot.state.piece(1)!.health, 9);
      expect(shot.state.piece(3)!.health, 3);
      expect(shot.state.piece(3)!.attacks, 1);
      expect(shot.state.a.secrets, isEmpty);
      expect(
        shot.events.map((e) => e.type),
        containsAllInOrder([
          EventType.reveal,
          EventType.damage,
          EventType.cancel,
        ]),
      );
    },
  );

  test(
    'projection exposes neither opponent identities, pile ordering nor RNG',
    () {
      final s = arena(hand: ['gun'], secrets: ['stop'], enemyHand: ['strike']);
      final v = e.view(s, Side.a);
      expect(v.hand, ['gun']);
      expect(v.secrets, isEmpty);
      expect(v.opponent.secretCount, 0);
      expect(v.opponent.handCount, 2);
      expect(e.view(s, Side.b).me.secretCount, 1);
      expect(v.opponent.deckCount, 2);
      final other = s.copyWith(
        b: s.b.copyWith(
          hand: ['armor'],
          deck: s.b.deck.reversed,
          secrets: ['counter'],
        ),
        rng: 5678,
      );
      expect(
        e.view(other, Side.a).legal.map((x) => x.toJson()),
        v.legal.map((x) => x.toJson()),
      );
      expect(e.view(s, Side.b).legal, isEmpty);
      expect(e.view(s, Side.b).secrets, ['stop']);
      expect(() => v.hand.add('tank'), throwsUnsupportedError);
      expect(() => v.legal.clear(), throwsUnsupportedError);
    },
  );
}
