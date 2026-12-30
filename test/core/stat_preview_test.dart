import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import '../../tool/bundled_pack.dart';
import 'fixture.dart';

void main() {
  final rules = expandedCatalog().rules;
  final g = GameEngine(rules);
  MatchState table({
    String defender = 'ridge.ditch',
    String order = 'tide.flags',
    List<String> deck = const ['tide.guard', 'tide.tern'],
    int handSize = 1,
  }) => MatchState(
    phase: Phase.battle,
    turn: 5,
    nextUid: 6,
    rng: 8,
    a: Commander(
      faction: 'tide',
      credits: 10,
      capacity: 10,
      deck: deck,
      hand: [order, ...List.filled(handSize - 1, 'tide.guard')],
    ),
    b: Commander(faction: 'ridge', deck: ['ridge.puma']),
    pieces: [
      unit(1, Side.a, 'tide.hq', 0, game: g),
      unit(2, Side.b, 'ridge.hq', 0, game: g),
      unit(3, Side.a, 'tide.marines', 0, front: true, game: g),
      unit(4, Side.b, defender, 1, game: g),
      unit(5, Side.a, 'tide.eel', 1, game: g),
    ],
  );
  ActionPreview check(MatchState s, GameAction action) {
    final result = previewAction(rules, g.view(s, Side.a), action);
    final after = act(s, action, game: g).state;
    for (final p in s.pieces) {
      final current = after.piece(p.uid);
      final stats = result.stats[p.uid];
      expect(
        stats?.defense ?? 0,
        (current?.health ?? 0) - p.health,
        reason: 'defense ${p.cardId}',
      );
      if (current != null) {
        expect(
          stats?.attack ?? 0,
          current.attack - p.attack,
          reason: 'attack ${p.cardId}',
        );
      }
    }
    for (final side in Side.values) {
      final spent = action is Play && side == Side.a ? 1 : 0;
      expect(
        result.draws[side]?.cards ?? 0,
        after.player(side).handSize - s.player(side).handSize + spent,
      );
    }
    return result;
  }

  test('集结旗语只强化步兵，漫天尘沙只减敌军攻击，部署医疗队不产生总部攻击', () {
    final flags = check(table(), const Play(0));
    expect(flags.stats.keys, [3]);
    expect(flags.stats[3], (attack: 1, defense: 1, uncertain: false));
    expect(flags.draws[Side.a]?.cards, 1);
    expect(flags.hits, isEmpty);
    final dust = check(table(order: 'ember.dust'), const Play(0));
    expect(dust.stats[4]!.attack, -1);
    final medic = check(table(order: 'tide.medic'), const Play(0, slot: 2));
    expect(medic.stats[1], (attack: 0, defense: 2, uncertain: false));
    expect(medic.stats[5]?.defense, 1);
  });

  test('交火按原攻击反击，再预览双方受伤、加攻、总部加防和抽牌', () {
    const shot = Attack(3, 4);
    final hurt = check(table(), shot);
    expect(hurt.stats[4], (attack: 1, defense: -3, uncertain: false));
    expect(hurt.hits[3]?.loss, 1);
    expect(hurt.hits.values.any((h) => h.uncertain), isFalse);
    final heal = check(table(defender: 'river.flood'), shot);
    expect(heal.stats[2]?.defense, 1);
    expect(heal.draws[Side.a]?.cards, 1); // 海军陆战队亡计
    final bear = check(table(defender: 'pine.bear'), shot);
    expect(bear.draws[Side.b]?.cards, 1);
    expect(bear.hits[4]?.loss, 1);
  });

  test('钳击建立与断开时同步预览伙伴的攻击变化', () {
    final pair = check(
      table(order: 'tide.semaphore'),
      const Play(0, slot: 2, target: 5),
    );
    expect(pair.stats[5]?.attack, 1);
    final s = table(order: 'tide.salvo');
    final linked = s.copyWith(
      pieces: [
        for (final p in s.pieces) p.uid == 4 ? p.withLink(6, 2) : p,
        unit(6, Side.b, 'ridge.puma', 2, game: g).withLink(4, 2),
      ],
      nextUid: 7,
    );
    final broken = check(linked, const Play(0, target: 4));
    expect(broken.stats[6]?.attack, -2);
  });

  test('抵挡、抑制、致命伤均不会触发受伤加成', () {
    final s = table();
    final target = s.piece(4)!;
    for (final replacement in [
      target.copyWith(immune: true),
      target.suppress(rules[target.cardId]),
      target.copyWith(health: 2),
    ]) {
      final result = check(
        s.copyWith(
          pieces: [for (final p in s.pieces) p.uid == 4 ? replacement : p],
        ),
        const Attack(3, 4),
      );
      expect(result.stats[4]?.attack ?? 0, 0);
    }
    final lethal = check(table(order: 'tide.salvo'), const Play(0, target: 4));
    expect(lethal.hits[4]?.lethal, isTrue);
    expect(lethal.stats[4]!.attack, 0);
  });

  test('抽牌只看公开数量，先腾出打出的手牌，再计算溢出和逐次疲劳', () {
    const play = Play(0);
    final full = table(order: 'tide.radio', handSize: handLimit);
    final draw = check(full, play);
    expect(draw.draws[Side.a], (
      cards: 1,
      overflow: 1,
      fatigue: 0,
      uncertain: false,
    ));
    final hidden = full.copyWith(
      a: full.a.copyWith(deck: ['tide.night', 'ridge.puma']),
    );
    expect(
      previewAction(rules, g.view(hidden, Side.a), play).draws,
      draw.draws,
    );
    final empty = check(table(order: 'tide.radio', deck: []), play);
    expect(empty.draws[Side.a]?.fatigue, 2);
    expect(empty.hits[1]?.loss, 3);
    final paused = full.copyWith(
      a: full.a.copyWith(campaign: const {'noDraw': 1}),
    );
    expect(check(paused, play).draws, isEmpty);
  });

  test('指令脚本中的固定加成与抽牌只从语法树读取，条件效果保留问号', () {
    final script = spell('supply', []).copyWith(
      abilities: [],
      script: 'on deploy { for u in allies { buff(u, 1, 2); } draw(me, 1); if turn > 2 { draw(me, 1); } }',
    );
    expect(script.program.problem, isNull);
    final game = engine([script]);
    final state = arena(hand: ['supply'], pieces: [unit(3, Side.a, 'foot', 0)]);
    final result = previewAction(
      game.rules,
      game.view(state, Side.a),
      const Play(0),
    );
    expect(result.stats[3], (attack: 1, defense: 2, uncertain: false));
    expect(result.draws[Side.a]?.cards, 1);
    expect(result.draws[Side.a]?.uncertain, isTrue);
  });

  test('脚本负数加成和改写防御只显示净变化', () {
    final script = spell('change', []).copyWith(
      abilities: [],
      script: 'target enemy; on deploy { buff(target, -1, -2); setDefense(target, 5); }',
    );
    expect(script.program.problem, isNull);
    final game = engine([script]);
    final s = arena(hand: ['change'], pieces: [unit(3, Side.b, 'foot', 0)]);
    const play = Play(0, target: 3);
    final outcome = previewAction(game.rules, game.view(s, Side.a), play);
    expect(outcome.hits, isEmpty);
    expect(outcome.stats[3], (attack: -1, defense: 1, uncertain: false));
    final result = act(s, play, game: game).state.piece(3)!;
    expect((result.attack, result.health), (2, 5));
  });
}
