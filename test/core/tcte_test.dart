import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test(
    'self-healing damage loop aborts on depth and returns the original state',
    () {
      final loop = card(
        'loop',
        CardKind.infantry,
        abilities: [
          Ability(Trigger.deploy, [const Effect(EffectType.damage)]),
          Ability(Trigger.hurt, [
            const Effect(EffectType.heal),
            const Effect(EffectType.damage),
          ]),
        ],
      );
      final g = engine([loop]);
      final s = arena(hand: ['loop']);
      final t = g.apply(s, Side.a, const Play(0, slot: 1));
      expect(t.state, same(s));
      expect(t.accepted, isFalse);
      expect(t.events.single.code, 'budget.depth');
      expect(t.state.a.credits, 8);
      expect(t.state.nextUid, 20);
    },
  );

  test(
    'breadth budget discards partial events, damage and random consumption',
    () {
      final g = engine([
        spell(
          'wide',
          List.filled(
            2000,
            const Effect(
              EffectType.damage,
              selector: Selector(Target.randomEnemy),
              amount: 1,
            ),
          ),
        ),
      ]);
      final s = arena(hand: ['wide'], pieces: [unit(3, Side.b, 'armor', 1)]);
      final t = g.apply(s, Side.a, const Play(0));
      expect(t.state, same(s));
      expect(t.events.single.code, 'budget.steps');
      expect(t.state.rng, 12345);
    },
  );

  test('a death can summon and kill another token, but cannot run forever', () {
    final g = engine([
      card(
        'cycle',
        CardKind.infantry,
        hp: 1,
        abilities: [
          Ability(Trigger.deploy, [const Effect(EffectType.damage)]),
          Ability(Trigger.death, [
            const Effect(EffectType.summon, token: 'cycle'),
          ]),
        ],
      ),
    ]);
    final s = arena(hand: ['cycle']);
    final t = g.apply(s, Side.a, const Play(0, slot: 1));
    expect(t.state, same(s));
    expect(t.events.single.code, 'budget.depth');
  });

  test(
    'nested checks, manual intersections, trait filters and HQ thresholds',
    () {
      const armored = Selector(
        Target.manual,
        side: Allegiance.enemy,
        kind: CardKind.tank,
        trait: Trait.armor,
      );
      final g = engine([
        spell(
          'precision',
          [
            const Effect(
              EffectType.remove,
              selector: armored,
              trait: Trait.armor,
            ),
            strike,
          ],
          condition: Group(Junction.all, [
            Group(Junction.not, [const Check(Predicate.frontline)]),
            Group(Junction.any, [
              const Check(Predicate.inFront),
              const Check(Predicate.kind, kind: CardKind.tank),
            ]),
            const Check(Predicate.trait, trait: Trait.armor),
            const Check(Predicate.unitCount, side: Allegiance.enemy, value: 2),
            const Check(Predicate.hqHealth, compare: Compare.atMost, value: 9),
            const Check(Predicate.health, compare: Compare.equal, value: 4),
          ]),
        ),
      ]);
      final s = arena(
        hand: ['precision'],
        pieces: [unit(3, Side.b, 'armor', 1), unit(4, Side.b, 'foot', 0)],
      );
      expect(g.view(s, Side.a).legal.whereType<Play>().single.target, 3);
      final t = act(s, const Play(0, target: 3), game: g);
      expect(t.state.piece(3)!.armor, 0);
      expect(t.state.piece(3)!.health, 1);
      final low = s.copyWith(pieces: s.pieces.take(3));
      expect(
        act(low, const Play(0, target: 3), game: g).state.piece(3)!.health,
        4,
      );
    },
  );

  test(
    'multi-step effects include summon, buff, adjacent, grant and resources',
    () {
      final g = engine([
        card(
          'officer',
          CardKind.infantry,
          abilities: [
            Ability(Trigger.deploy, [
              const Effect(EffectType.summon, token: 'foot'),
              const Effect(
                EffectType.buff,
                amount: 2,
                defense: 1,
                selector: Selector(Target.adjacent),
              ),
              const Effect(
                EffectType.grant,
                trait: Trait.armor,
                amount: 3,
                selector: Selector(Target.allAllies),
              ),
              const Effect(EffectType.draw),
              const Effect(EffectType.credits, amount: -3, selector: enemy),
            ]),
          ],
        ),
      ]);
      final s = arena(hand: ['officer'], pieces: [unit(3, Side.a, 'tank', 4)]);
      final t = act(s, const Play(0, slot: 1), game: g);
      expect(t.state.a.hand, ['foot']);
      expect(t.state.a.deck, ['gun']);
      expect(t.state.b.credits, 0);
      // The officer inserted between the HQ and tank, then the token
      // joined on the far right. Only the tank is an adjacent unit.
      expect(t.state.piece(21)!.attack, 3);
      expect(t.state.piece(21)!.health, 4);
      expect(t.state.piece(3)!.attack, 5);
      expect(t.state.piece(3)!.health, 5);
      for (final id in [3, 20, 21]) {
        expect(t.state.piece(id)!.armor, 3);
      }
      expect(t.state.piece(1)!.armor, 0);
    },
  );

  test('capture, attack, hurt, end and start triggers run in order; suppress and recall', () {
    final g = engine([
      card(
        'scout',
        CardKind.tank,
        abilities: [
          Ability(Trigger.capture, [ping]),
          Ability(Trigger.beforeAttack, [const Effect(EffectType.buff)]),
          Ability(Trigger.turnEnd, [
            const Effect(EffectType.credits, amount: 2),
          ]),
          Ability(Trigger.turnStart, [const Effect(EffectType.heal)]),
        ],
      ),
      card(
        'reflect',
        CardKind.infantry,
        hp: 6,
        power: 1,
        abilities: [
          Ability(Trigger.hurt, [
            const Effect(EffectType.damage, selector: Selector(Target.source)),
          ]),
        ],
      ),
      spell('silence', [const Effect(EffectType.suppress, selector: manual)]),
      spell('recall', [const Effect(EffectType.recall, selector: manual)]),
    ]);
    var s = arena(
      pieces: [
        unit(3, Side.a, 'scout', 1, game: g),
        unit(4, Side.b, 'reflect', 1, game: g),
      ],
      enemyHand: ['silence', 'recall'],
    );
    s = act(s, const Advance(3, 0), game: g).state;
    expect(s.piece(2)!.health, 8);
    s = act(s, const Attack(3, 4), game: g).state;
    expect(s.piece(4)!.health, 2);
    expect(s.piece(3)!.health, 2);
    expect(s.piece(3)!.attack, 4);
    s = act(s, const EndTurn(), game: g).state;
    expect(s.a.credits, 8);
    final healed = act(s, const EndTurn(), game: g).state;
    expect(healed.piece(3)!.health, 3);
    s = act(s, const Play(0, target: 3), game: g).state;
    expect(s.piece(3)!.attack, 3);
    expect(s.piece(3)!.suppressed, isTrue);
    expect(act(s, const EndTurn(), game: g).state.piece(3)!.health, 2);
    s = act(s, const Play(0, target: 3), game: g).state;
    expect(s.piece(3), isNull);
    expect(s.front, isNull);
    expect(s.a.hand, ['scout']);
  });

  test('random selection uses state RNG and area damage can reveal no hidden names', () {
    final g = engine([
      spell('scatter', [
        const Effect(EffectType.damage, selector: Selector(Target.randomEnemy)),
        const Effect(EffectType.damage, selector: Selector(Target.allEnemies)),
      ]),
    ]);
    final s = arena(
      hand: ['scatter'],
      pieces: [unit(3, Side.b, 'foot', 0), unit(4, Side.b, 'fog', 1)],
    );
    final a = act(s, const Play(0), game: g).state;
    expect(a.rng, isNot(s.rng));
    expect(a.piece(3)!.health + a.piece(4)!.health, 5);
    expect(act(s, const Play(0), game: g).state.hash, a.hash);
  });

  test(
    'fatigue terminates an empty game, CP tops at 12 and full hands burn draws',
    () {
      var s = arena(hand: List.filled(handLimit, 'foot'), cp: 12);
      s = act(act(s, const EndTurn()).state, const EndTurn()).state;
      expect(s.a.hand.length, handLimit);
      expect(s.a.discard, ['foot']);
      expect(s.a.capacity, 12);
      expect(s.a.credits, 12);
      s = s.copyWith(
        a: s.a.copyWith(deck: []),
        b: s.b.copyWith(deck: []),
      );
      for (var n = 0; n < 10 && s.phase != Phase.finished; n++) {
        s = act(s, const EndTurn()).state;
      }
      expect(s.winner, Side.a);
      expect(s.b.fatigue, 4);
      expect(s.piece(2)!.health, 0);
    },
  );

  test('second strike is limited to two attacks; fresh infantry waits', () {
    final s = arena(
      pieces: [
        unit(3, Side.a, 'gun', 0).copyWith(traits: [Trait.doubleStrike]),
      ],
    );
    final a = act(s, const Attack(3, 2)).state;
    final b = act(a, const Attack(3, 2)).state;
    illegal(b, const Attack(3, 2));
    expect(b.piece(2)!.health, 3);
    final infantry = arena(pieces: [unit(4, Side.a, 'foot', 0)]);
    final moved = act(infantry, const Advance(4, 0)).state;
    illegal(moved, const Attack(4, 2));
  });
}
