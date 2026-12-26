import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

List<int> line(MatchState s, Side side, [Lane lane = Lane.support]) {
  final pieces =
      s.pieces.where((p) => p.owner == side && p.lane == lane).toList()
        ..sort((a, b) => a.slot.compareTo(b.slot));
  expect(pieces.map((p) => p.slot), List.generate(pieces.length, (i) => i));
  return pieces.map((p) => p.uid).toList();
}

void main() {
  test('a tank can clear the line and advance without refreshing its shot', () {
    MatchState clear(String kind, int cp, {bool another = false}) {
      final before = arena(
        cp: cp,
        pieces: [
          unit(3, Side.a, kind, 0),
          unit(4, Side.b, 'foot', 0, front: true).copyWith(health: 1),
          if (another) unit(5, Side.b, 'foot', 1, front: true),
        ],
      );
      illegal(before, const Advance(3, 0));
      return act(before, const Attack(3, 4)).state;
    }

    final ready = clear('tank', 3);
    expect(ready.front, isNull);
    expect(ready.a.credits, 2);
    final pushed = act(ready, const Advance(3, 0)).state;
    expect(pushed.a.credits, 1);
    expect(pushed.front, Side.a);
    expect(pushed.piece(3)!.attacks, 1);
    illegal(pushed, const Attack(3, 2));
    illegal(pushed, const Advance(3, 0));
    illegal(clear('foot', 3), const Advance(3, 0));
    illegal(clear('tank', 1), const Advance(3, 0));
    illegal(clear('tank', 2, another: true), const Advance(3, 0));
  });

  test('arming and refunding counters hide their cost in views and events', () {
    final g = engine([
      card(
        'expensive',
        CardKind.counter,
        cost: 3,
        abilities: [
          Ability(Trigger.enemyAttack, [cancel]),
        ],
      ),
    ]);
    MatchState start(String first) => arena(
      hand: [first, 'counter', 'foot'],
      pieces: [unit(3, Side.b, 'plane', 0)],
      cp: 6,
    );

    final cheap = act(start('counter'), const Play(0), game: g);
    final dear = act(start('expensive'), const Play(0), game: g);
    expect(g.view(cheap.state, Side.a).me.credits, 5);
    expect(g.view(dear.state, Side.a).me.credits, 3);
    expect(g.view(cheap.state, Side.b).opponent.credits, 6);
    expect(g.view(dear.state, Side.b).opponent.credits, 6);
    expect(
      cheap.events.map((e) => e.toJson()),
      dear.events.map((e) => e.toJson()),
    );
    expect(dear.events, isEmpty);
    expect(g.view(dear.state, Side.a).me.secretCount, 1);
    expect(g.view(dear.state, Side.b).opponent.secretCount, 0);
    expect(g.view(dear.state, Side.b).opponent.handCount, 3);

    final both = act(dear.state, const Play(0), game: g).state;
    final visible = act(both, const Play(0, slot: 0), game: g);
    expect(g.view(visible.state, Side.a).me.credits, 1);
    expect(g.view(visible.state, Side.b).opponent.credits, 5);
    expect(visible.events.first.value, -1);

    final undo = act(visible.state, const Disarm(0), game: g);
    expect(g.view(undo.state, Side.a).me.credits, 4);
    expect(g.view(undo.state, Side.b).opponent.credits, 5);
    expect(undo.events, isEmpty);
    expect(g.view(visible.state, Side.b).opponent.handCount, 2);
    expect(g.view(undo.state, Side.b).opponent.handCount, 2);
    final next = act(undo.state, const EndTurn(), game: g).state;
    expect(g.view(next, Side.b).opponent.credits, 5);
    final fire = act(next, const Attack(3, 1), game: g);
    expect(g.view(fire.state, Side.b).opponent.credits, 4);
    expect(
      fire.events.any(
        (e) => e.type == EventType.reveal && e.cardId == 'counter',
      ),
      isTrue,
    );
    expect(g.view(fire.state, Side.b).opponent.secretCount, 0);
  });

  test(
    'insert on both sides of HQ and in the middle until the row is full',
    () {
      var state = arena(hand: List.filled(5, 'tank'));
      expect(line(state, Side.a), [1]);
      for (final (rank, gap) in [1, 0, 2, 1].indexed) {
        final valid = e
            .view(state, Side.a)
            .legal
            .whereType<Play>()
            .where((a) => a.index == 0);
        expect(valid.map((v) => v.slot), List.generate(rank + 2, (i) => i));
        state = act(state, Play(0, slot: gap)).state;
      }
      expect(line(state, Side.a), [21, 23, 1, 22, 20]);
      expect(e.view(state, Side.a).legal.whereType<Play>(), isEmpty);
      illegal(state, const Play(0, slot: 2));
      state = act(state, const Advance(23, 0)).state;
      expect(line(state, Side.a), [21, 1, 22, 20]);
      state = act(state, const Advance(20, 0)).state;
      expect(line(state, Side.a, Lane.front), [20, 23]);
      expect(line(state, Side.a), [21, 1, 22]);
      state = act(state, const Advance(22, 1)).state;
      expect(line(state, Side.a, Lane.front), [20, 22, 23]);
      expect(line(state, Side.a), [21, 1]);
      expect(MatchState.fromJson(state.toJson()).hash, state.hash);
    },
  );

  test('removing the unit between guard and HQ protects HQ immediately', () {
    final s = arena(
      hand: ['strike'],
      pieces: [
        unit(3, Side.b, 'shield', 0),
        unit(4, Side.b, 'foot', 1).copyWith(health: 2),
        unit(5, Side.a, 'plane', 4),
      ],
    );
    expect(line(s, Side.b), [3, 4, 2]);
    expect(act(s, const Attack(5, 2)).state.piece(2)!.health, 6);
    final next = act(s, const Play(0, target: 4)).state;
    expect(line(next, Side.b), [3, 2]);
    illegal(next, const Attack(5, 2));
    expect(line(s, Side.b), [3, 4, 2]);
  });

  test(
    'death resolves against actual neighbours, even after immediate compaction',
    () {
      final g = engine([
        card(
          'signal',
          CardKind.infantry,
          hp: 1,
          abilities: [
            Ability(Trigger.death, [
              const Effect(
                EffectType.buff,
                selector: Selector(Target.adjacent),
                amount: 2,
              ),
            ]),
          ],
        ),
      ]);
      final s = arena(
        hand: ['strike'],
        pieces: [
          unit(3, Side.b, 'foot', 0),
          unit(4, Side.b, 'foot', 1),
          unit(5, Side.b, 'signal', 3, game: g),
          unit(6, Side.b, 'tank', 4),
        ],
      );
      final t = act(s, const Play(0, target: 5), game: g).state;
      expect(line(t, Side.b), [3, 4, 2, 6]);
      expect(t.piece(6)!.attack, 5);
      expect(t.piece(4)!.attack, 3);
      expect(t.piece(2)!.attack, 0);
    },
  );

  test('an order may target smoke but no effect can add it on the front', () {
    final g = engine([
      spell('mist', [
        const Effect(
          EffectType.grant,
          trait: Trait.smoke,
          selector: Selector(Target.manual, side: Allegiance.ally),
        ),
        const Effect(
          EffectType.buff,
          amount: 0,
          defense: 1,
          selector: Selector(Target.manual, side: Allegiance.ally),
        ),
      ]),
    ]);
    final s = arena(
      hand: ['mist'],
      pieces: [unit(3, Side.a, 'fog', 2, front: true)],
    );
    expect(s.piece(3)!.has(Trait.smoke), isFalse);
    final result = act(s, const Play(0, target: 3), game: g);
    expect(result.state.piece(3)!.traits, isEmpty);
    expect(result.state.piece(3)!.health, 5);
    expect(result.events.map((e) => e.type), isNot(contains(EventType.trait)));
    final plane = arena(
      pieces: [
        unit(4, Side.a, 'plane', 0).copyWith(traits: [Trait.smoke]),
      ],
    );
    final shot = act(plane, const Attack(4, 2)).state;
    expect(shot.piece(4)!.has(Trait.smoke), isFalse);
  });

  test('interception is local to a line and bombers never return fire', () {
    final s = arena(
      pieces: [
        unit(3, Side.a, 'bomb', 0),
        unit(4, Side.a, 'plane', 1),
        unit(5, Side.b, 'plane', 0, front: true),
        unit(6, Side.b, 'foot', 1, front: true),
        unit(7, Side.b, 'bomb', 0),
        unit(8, Side.b, 'shield', 1),
      ],
    );
    illegal(s, const Attack(3, 6));
    expect(act(s, const Attack(3, 5)).state.piece(3)!.health, 1);
    expect(act(s, const Attack(3, 2)).state.piece(2)!.health, 6);
    illegal(s, const Attack(4, 2));
    final free = s.copyWith(pieces: s.pieces.where((p) => p.uid != 8));
    const attack = Attack(4, 7);
    expect(estimateFire(e.rules, e.view(free, Side.a), attack).taken, 0);
    expect(act(free, attack).state.piece(4)!.health, 4);
    for (final kind in ['plane', 'bomb', 'gun']) {
      final advanced = act(
        arena(pieces: [unit(3, Side.a, kind, 0)]),
        const Advance(3, 0),
      ).state;
      illegal(advanced, const Attack(3, 2));
    }
  });

  test('HQ and unit defense both grow beyond their printed values', () {
    final g = engine([
      spell('aid', [
        const Effect(
          EffectType.heal,
          amount: 4,
          selector: Selector(Target.ownHq),
        ),
        const Effect(
          EffectType.heal,
          amount: 4,
          selector: Selector(Target.allAllies),
        ),
      ]),
    ]);
    final s = arena(
      hand: ['aid', 'aid'],
      pieces: [unit(3, Side.a, 'foot', 0).copyWith(health: 3)],
    );
    var t = act(s, const Play(0), game: g).state;
    expect(t.piece(1)!.health, 13);
    expect(t.piece(1)!.maxHealth, 13);
    expect(t.piece(3)!.health, 7);
    expect(t.piece(3)!.maxHealth, 7);
    t = act(t, const Play(0), game: g).state;
    expect(t.piece(1)!.health, 17);
    expect(t.piece(3)!.health, 11);
    expect(t.piece(3)!.maxHealth, 11);
  });

  test('shock cancels one return shot, ambush comes back next round', () {
    final s = arena(
      pieces: [
        unit(
          3,
          Side.a,
          'tank',
          0,
        ).copyWith(traits: [Trait.shock, Trait.doubleStrike], attack: 1),
        unit(4, Side.b, 'trap', 0, front: true),
        unit(5, Side.a, 'foot', 1),
      ],
    );
    final t = act(s, const Attack(3, 4)).state;
    expect(t.piece(3)!.health, 4);
    expect(t.piece(3)!.has(Trait.shock), isFalse);
    final lost = act(t, const Attack(3, 4)).state;
    expect(lost.piece(3), isNull);
    expect(lost.piece(4)!.ambushUsed, isTrue);
    expect(
      returnFire(e.rules, lost.piece(5)!, lost.piece(4)!),
      ReturnFire.simultaneous,
    );
    final fresh = act(act(lost, const EndTurn()).state, const EndTurn()).state;
    expect(
      returnFire(e.rules, fresh.piece(5)!, fresh.piece(4)!),
      ReturnFire.ambush,
    );
  });

  test('activation can be undone, occupies hand capacity and expires before drawing', () {
    final s = arena(hand: ['counter', ...List.filled(8, 'gun')]);
    final armed = act(s, const Play(0)).state;
    expect(armed.a.handSize, 9);
    expect(armed.a.credits, s.a.credits - 1);
    final restored = act(
      armed,
      GameAction.fromJson(const Disarm(0).toJson()),
    ).state;
    expect(restored.a.credits, s.a.credits);
    expect(restored.a.secrets, isEmpty);
    expect(restored.a.hand.last, 'counter');
    illegal(restored, const Disarm(0));
    final next = act(act(armed, const EndTurn()).state, const EndTurn()).state;
    expect(next.a.secrets, isEmpty);
    expect(next.a.hand.length, 9);
    expect(next.a.hand.last, 'counter');
    expect(next.a.discard, ['foot']);
    final sandbox = arena(cp: 99, hand: ['counter']);
    final active = act(sandbox, const Play(0)).state;
    expect(act(active, const Disarm(0)).state.a.credits, 99);
  });

  test('mobilize survives absorbed damage only and mountain counts other friendly units', () {
    final g = engine([
      card(
        'alpine',
        CardKind.infantry,
        traits: [Trait.mountain, Trait.mobilize],
      ),
    ]);
    final s = arena(
      hand: ['alpine'],
      pieces: [
        unit(3, Side.a, 'alpine', 1, game: g),
        unit(4, Side.a, 'alpine', 1, game: g, front: true),
        unit(5, Side.b, 'alpine', 1, game: g),
        unit(6, Side.b, 'gun', 0).copyWith(attack: 1),
      ],
    );
    final t = act(s, const Play(0, slot: 1), game: g).state;
    expect(t.piece(20)!.attack, 5);
    final other = act(t, const EndTurn(), game: g).state;
    final armored = other.copyWith(
      pieces: [
        for (final p in other.pieces)
          if (p.uid == 20)
            p.copyWith(traits: {...p.traits, Trait.armor}, armor: 1)
          else
            p,
      ],
    );
    final absorbed = act(armored, const Attack(6, 20), game: g).state;
    expect(absorbed.piece(20)!.has(Trait.mobilize), isTrue);
    expect(act(absorbed, const EndTurn(), game: g).state.piece(20)!.attack, 6);
    final damaged = act(other, const Attack(6, 20), game: g).state;
    expect(damaged.piece(20)!.has(Trait.mobilize), isFalse);
    final end = act(damaged, const EndTurn(), game: g).state;
    expect(end.piece(20)!.attack, 5);
    expect(end.piece(4)!.attack, 4);
    expect(end.piece(4)!.health, 5);
  });
}
