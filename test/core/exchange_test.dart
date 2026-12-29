import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test('总部只接受防御变化，不能被低攻击筛选或发起反击', () {
    final game = engine([
      spell('boost', const [
        Effect(EffectType.buff, selector: enemy, amount: 4, defense: 2),
        Effect(EffectType.buff, selector: own, amount: 5),
      ]),
    ]);
    expect(game.rules['hq'].copyWith(attack: 6).attack, 0);
    final s = arena(
      pieces: [unit(3, Side.a, 'foot', 0, front: true)],
      hand: ['boost'],
    );
    final play = act(s, const Play(0), game: game);
    final home = play.state.piece(1)!;
    final hq = play.state.piece(2)!;
    final foot = play.state.piece(3)!;
    expect((home.attack, home.health), (0, 9));
    expect((hq.attack, hq.health), (0, 11));
    final buff = play.events.singleWhere((e) => e.type == EventType.buff);
    expect((buff.target, buff.value, buff.defense), (2, 0, 2));
    for (final selector in const [
      Selector(Target.manual, includeHq: true, maxAttack: 3),
      Selector(Target.manual, includeHq: true, where: CardFilter(maxAttack: 3)),
    ]) {
      final legal = Legality(game.rules);
      expect(legal.matches(selector, Side.a, hq), isFalse);
      expect(legal.matches(selector, Side.a, foot), isTrue);
    }
    expect(returnFire(game.rules, foot, hq), ReturnFire.none);
    expect(combatPower(game.rules, hq.copyWith(attack: 6), foot), 0);
    final view = game.view(play.state, Side.a);
    expect(view.legal.whereType<Attack>().any((a) => a.unit == 1), isFalse);
    const hit = Attack(3, 2);
    final estimate = estimateFire(game.rules, view, hit);
    expect((estimate.dealt, estimate.taken), (3, 0));
    final battle = act(play.state, hit, game: game);
    expect(battle.state.piece(2)!.health, 8);
    expect(battle.state.piece(3)!.health, foot.health);
  });

  test('public forecasts match real combat across reach, armor, ambush and overkill', () {
    var cases = 0;
    for (final attacker in ['foot', 'tank', 'gun', 'bomb', 'plane', 'armor']) {
      for (final target in [
        'foot',
        'armor',
        'shield',
        'trap',
        'plane',
        'bomb',
        'gun',
      ]) {
        for (final health in [1, 4]) {
          final fromFront = !e.rules[attacker].kind.isAir && attacker != 'gun';
          final s = arena(
            pieces: [
              unit(
                3,
                Side.a,
                attacker,
                0,
                front: fromFront,
              ).copyWith(health: health),
              unit(
                4,
                Side.b,
                target,
                0,
                front: !fromFront && e.rules[target].kind.isGround,
              ),
            ],
          );
          final v = e.view(s, Side.a);
          for (final attack in v.legal.whereType<Attack>()) {
            final before = s.hash;
            final forecast = estimateFire(e.rules, v, attack);
            expect(forecast.conditional, isFalse);
            expect(s.hash, before);
            final after = act(s, attack).state;
            int loss(int uid) =>
                s.piece(uid)!.health - (after.piece(uid)?.health ?? 0);
            expect(forecast.taken, loss(attack.unit));
            expect(forecast.dealt, loss(attack.target));
            cases++;
          }
        }
      }
    }
    expect(cases, greaterThan(120));
  });
  test('仅当交火会使单位阵亡时，预估才提示指令赋予的亡计', () {
    const attack = Attack(3, 4);
    for (final attacker in [true, false]) {
      for (final mark in ['salvo', 'slotLoss']) {
        for (final lethal in [true, false]) {
          final from = unit(3, Side.a, 'tank', 0, front: true);
          final to = unit(4, Side.b, 'foot', 0);
          final marked = (attacker ? from : to)
              .copyWith(health: lethal ? 3 : 4, suppressed: mark == 'slotLoss')
              .marked(mark, 1);
          final s = arena(
            pieces: [attacker ? marked : from, attacker ? to : marked],
          );
          final before = s.hash;
          final preview = estimateFire(e.rules, e.view(s, Side.a), attack);
          expect(preview, (dealt: 3, taken: 3, conditional: lethal));
          expect(s.hash, before);
        }
      }
    }
  });

  test(
    'different hidden hands, seeds, and counter types show identical estimates',
    () {
      const order = Attack(3, 2);
      final a = arena(
        pieces: [unit(3, Side.a, 'tank', 0, front: true)],
        secrets: ['counter'],
      );
      final b = a.copyWith(
        rng: 44,
        b: a.b.copyWith(secrets: ['stop'], hand: ['counter']),
      );
      for (final s in [a, b, a.copyWith(b: a.b.copyWith(secrets: const []))]) {
        final v = e.view(s, Side.a);
        expect(estimateFire(e.rules, v, order), (
          dealt: 3,
          taken: 0,
          conditional: false,
        ));
      }
      expect(act(a, order).state.piece(2)!.health, 9);
      expect(act(b, order).state.piece(2)!.health, 6);
    },
  );
  test('before-attack, hurt and death triggers are flagged, suppression removes the flag', () {
    final g = engine([
      card(
        'heavy',
        CardKind.tank,
        abilities: [
          Ability(Trigger.beforeAttack, [ping]),
        ],
      ),
      card(
        'pilot',
        CardKind.fighter,
        abilities: [
          Ability(Trigger.hurt, [ping]),
        ],
      ),
    ]);
    for (final pair in [
      ('heavy', 'foot'),
      ('tank', 'pilot'),
      ('tank', 'dead'),
    ]) {
      for (final suppressed in [true, false]) {
        final s = arena(
          pieces: [
            unit(
              3,
              Side.a,
              pair.$1,
              0,
              game: g,
              front: true,
            ).copyWith(suppressed: suppressed),
            unit(
              4,
              Side.b,
              pair.$2,
              0,
              game: g,
            ).copyWith(suppressed: suppressed),
          ],
        );
        final forecast = estimateFire(
          g.rules,
          g.view(s, Side.a),
          const Attack(3, 4),
        );
        expect(forecast.conditional, !suppressed);
      }
    }
  });
}
