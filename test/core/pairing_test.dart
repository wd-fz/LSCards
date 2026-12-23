import 'dart:convert';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/linter.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  const ally = Selector(Target.manual, side: Allegiance.ally);
  const link = Effect(EffectType.link, selector: ally, amount: 2);
  final g = engine([
    card(
      'duo',
      CardKind.infantry,
      power: 1,
      hp: 2,
      abilities: [
        Ability(Trigger.deploy, [link]),
      ],
    ),
    card(
      'duoPlus',
      CardKind.infantry,
      abilities: [
        Ability(Trigger.deploy, [
          link,
          const Effect(EffectType.heal, selector: ally),
        ]),
      ],
    ),
    card(
      'growth',
      CardKind.infantry,
      traits: [Trait.mobilize],
      abilities: [
        Ability(Trigger.hurt, [ping]),
      ],
    ),
    spell('support', [
      const Effect(EffectType.buff, selector: ally, amount: 3, defense: 1),
    ]),
    spell('immune', [const Effect(EffectType.immunity, selector: ally)]),
    spell('shelter', [const Effect(EffectType.immunity, selector: own)]),
    spell('fire', [ping]),
    spell('silence', [const Effect(EffectType.suppress, selector: manual)]),
    spell('bounce', [const Effect(EffectType.recall, selector: manual)]),
    spell('retreat', [const Effect(EffectType.retreat, selector: manual)]),
    spell('destroy', [
      const Effect(EffectType.damage, selector: manual, amount: 9),
    ]),
  ]);
  Transition go(MatchState s, GameAction a) => act(s, a, game: g);
  MatchState prepare({
    List<String> hand = const ['duo'],
    List<String> enemyHand = const [],
    bool front = false,
  }) => arena(
    hand: hand,
    enemyHand: enemyHand,
    pieces: [
      unit(3, Side.a, 'foot', 0, front: front),
      unit(4, Side.b, 'tank', 0),
    ],
  );
  MatchState play(MatchState s) =>
      go(s, const Play(0, slot: 1, target: 3)).state;
  List<Play> plays(MatchState s) =>
      g.view(s, s.active).legal.whereType<Play>().toList();
  test('钳击可单独部署，只能与其他友方单位连接，不能跳过其他必选目标', () {
    final empty = arena(hand: ['duo']);
    expect(plays(empty).every((a) => a.target == null), isTrue);
    final solo = go(empty, const Play(0, slot: 0));
    expect(solo.state.piece(20)!.attack, 1);
    final start = prepare();
    expect(plays(start).map((p) => p.target).toSet(), {null, 3});
    for (final id in [1, 2, 4, 20]) {
      expect(
        g.apply(start, Side.a, Play(0, slot: 0, target: id)).accepted,
        isFalse,
      );
    }
    expect(plays(prepare(hand: ['duoPlus'])).map((p) => p.target).toSet(), {3});
    expect(go(start, const Play(0, slot: 1)).state.piece(3)!.attack, 3);
    final paired = play(start);
    expect(paired.piece(3)!.attack, 5);
    expect(paired.piece(20)!.attack, 3);
    expect(paired.piece(3)!.links, {20: 2});
    expect(() => paired.piece(3)!.links.clear(), throwsUnsupportedError);
    expect(start.piece(3)!.attack, 3);
    for (final level in Difficulty.values) {
      final bot = Opponent(g.rules, level: level);
      expect(
        (bot.choose(
          g.view(start, Side.a),
          exclude: {
            for (final a in g.view(start, Side.a).legal)
              if (a is! Play) canonicalJson(a.toJson()),
          },
        ) as Play).target,
        3,
      );
    }
  });
  test('钳击按单位实例独立叠加，伙伴退回手牌、阵亡不影响其他增益', () {
    var s = play(
      play(
        prepare(
          hand: ['duo', 'duo', 'support'],
          enemyHand: ['bounce', 'destroy'],
        ),
      ),
    );
    s = go(s, const Play(0, target: 3)).state;
    expect(s.piece(3)!.attack, 10);
    expect(s.piece(3)!.links, {20: 2, 21: 2});
    final restored = MatchState.fromJson(
      asJson(jsonDecode(canonicalJson(s.toJson()))),
    );
    expect(restored.hash, s.hash);
    expect(restored.piece(3)!.attack, 10);
    expect(restored.piece(20)!.links, {3: 2});
    s = go(restored, const EndTurn()).state;
    final bounce = go(s, const Play(0, target: 20));
    expect(bounce.state.piece(3)!.attack, 8);
    expect(bounce.state.piece(3)!.links, {21: 2});
    expect(
      bounce.events.singleWhere((e) => e.type == EventType.link).value,
      -2,
    );
    final kill = go(bounce.state, const Play(0, target: 21));
    expect(kill.state.piece(3)!.attack, 6);
    expect(kill.state.piece(3)!.links, isEmpty);
    expect(kill.state.piece(3)!.health, 5);
    expect(kill.events.where((e) => e.type == EventType.death), hasLength(1));
  });
  test('推进与撤退保留钳击，抑制一方解除双方效果并移除免疫', () {
    var s = play(
      prepare(hand: ['duo', 'immune'], enemyHand: ['retreat', 'silence']),
    );
    s = go(s, const Play(0, target: 3)).state;
    s = go(s, const Advance(3, 0)).state;
    expect(s.piece(3)!.links, {20: 2});
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0, target: 3)).state;
    expect(s.piece(3)!.lane, Lane.support);
    expect(s.piece(3)!.attack, 5);
    expect(s.piece(3)!.immune, isTrue);
    s = go(s, const Play(0, target: 3)).state;
    expect(s.piece(3)!.immune, isFalse);
    expect(s.piece(3)!.attack, 3);
    expect(s.piece(20)!.attack, 1);
    expect(s.pieces.every((u) => u.links.isEmpty), isTrue);
  });
  test('免疫挡下伏击、指令和反击，不触发动员丢失或受伤能力', () {
    var s = arena(
      hand: ['immune', 'immune'],
      enemyHand: ['strike'],
      pieces: [
        unit(3, Side.a, 'growth', 0, front: true, game: g),
        unit(4, Side.b, 'trap', 0),
        unit(5, Side.b, 'tank', 1),
      ],
    );
    s = go(s, const Play(0, target: 3)).state;
    final again = go(s, const Play(0, target: 3));
    expect(again.events.where((e) => e.type == EventType.immunity), isEmpty);
    const attack = Attack(3, 4);
    expect(estimateFire(g.rules, g.view(again.state, Side.a), attack).taken, 0);
    final hit = go(again.state, attack);
    expect(hit.events.any((e) => e.code == 'immune' && e.value == 0), isTrue);
    expect(hit.state.piece(4)!.health, 1);
    s = go(hit.state, const EndTurn()).state;
    s = go(s, const Play(0, target: 3)).state;
    s = go(s, const Attack(5, 3)).state;
    expect(s.piece(3)!.health, 4);
    expect(s.piece(3)!.has(Trait.mobilize), isTrue);
    expect(s.piece(2)!.health, 9);
    final next = go(s, const EndTurn());
    expect(next.state.piece(3)!.immune, isFalse);
    expect(next.state.piece(3)!.health, 5);
    expect(
      next.events.singleWhere((e) => e.type == EventType.immunity).value,
      0,
    );
  });
  test('总部免疫不改变目标合法性，人机不会误判斩杀，解除先于抽空伤害', () {
    var s = arena(
      hand: ['shelter'],
      enemyHand: ['fire'],
      deck: [],
      pieces: [unit(3, Side.b, 'gun', 0)],
    );
    s = s.copyWith(b: s.b.copyWith(deck: ['fire']));
    s = go(s, const Play(0)).state;
    s = go(s, const EndTurn()).state;
    final view = g.view(s, Side.b);
    expect(view.hand, ['fire', 'fire']);
    expect(view.legal.whereType<Attack>().any((a) => a.target == 1), isTrue);
    expect(estimateFire(g.rules, view, const Attack(3, 1)).dealt, 0);
    for (final difficulty in Difficulty.values) {
      expect(Opponent(g.rules, level: difficulty).choose(view), isA<EndTurn>());
    }
    s = go(s, const Play(0)).state;
    s = go(s, const Attack(3, 1)).state;
    expect(s.piece(1)!.health, 9);
    final next = go(s, const EndTurn());
    expect(next.state.piece(1)!.health, 8);
    final events = next.events.map((e) => e.type).toList();
    expect(
      events.indexOf(EventType.immunity),
      lessThan(events.indexOf(EventType.fatigue)),
    );
  });

  test('工坊阻止无效钳击，提示不能获得烟幕的兵种', () {
    final broken = engine([
      spell('invalid', [link]),
      card(
        'bad',
        CardKind.infantry,
        abilities: [
          Ability(Trigger.deploy, [link, link]),
        ],
      ),
      card('airbad', CardKind.fighter, traits: [Trait.smoke]),
      card('guardbad', CardKind.infantry, traits: [Trait.guard, Trait.smoke]),
    ]);
    final issues = const CardLinter().check(broken.rules);
    expect(
      issues.where((d) => d.isError).map((d) => d.code),
      containsAll(['link.duplicate', 'link.target']),
    );
    expect(
      issues
          .where((d) => !d.isError && d.code == 'smoke.invalid')
          .map((d) => d.id),
      containsAll(['airbad', 'guardbad']),
    );
  });
}
