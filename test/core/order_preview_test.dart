import 'package:lscards/core/core.dart';
import 'package:test/test.dart';

import '../../tool/bundled_pack.dart';
import 'fixture.dart';

void main() {
  test('脚本指令只静态读取部署伤害，保留免疫、致命与不确定标记', () {
    final spellCard = spell('script', []).copyWith(
      abilities: [],
      script: 'target enemy; on deploy { damage(target, 2); blast(allies, 2); damage(enemyHQ, 1); }',
    );
    final g = engine([spellCard]);
    expect(spellCard.program.problem, isNull);
    final state = arena(
      hand: ['script'],
      pieces: [
        unit(3, Side.a, 'foot', 0).copyWith(immune: true),
        unit(4, Side.b, 'armor', 0).copyWith(health: 2),
        unit(5, Side.a, 'foot', 1).copyWith(traits: [Trait.covert]),
      ],
    );
    const play = Play(0, target: 4);
    final hits = previewHits(g.rules, g.view(state, Side.a), play);
    expect(hits.keys, unorderedEquals([2, 3, 4]));
    expect(hits[3], (loss: 0, lethal: false, uncertain: false));
    expect(hits[4], (loss: 2, lethal: true, uncertain: false));
    final result = act(state, play, game: g);
    expect(result.state.piece(4), isNull);
    expect(result.state.piece(2)!.health, 9 - hits[2]!.loss!);
    expect(result.state.piece(5)!.health, 4);
    final random = spellCard.copyWith(
      script: 'on deploy { damage(pick(enemies), 2); if turn > 2 { damage(enemyHQ, 3); } }',
    );
    final different = engine([random]);
    expect(random.program.problem, isNull);
    final board = arena(
      hand: ['script'],
      pieces: [unit(3, Side.b, 'foot', 0), unit(4, Side.b, 'tank', 1)],
    );
    final maybe = previewHits(
      different.rules,
      different.view(board, Side.a),
      const Play(0),
    );
    expect(maybe.keys, unorderedEquals([2, 3, 4]));
    expect(maybe.values.every((h) => h.loss == null && h.uncertain), isTrue);
  });

  test('自制指令复用前一组目标、公开数值、重复和分摊的结算顺序', () {
    final g = engine([
      spell('chain', const [
        Effect(EffectType.select, selector: Selector(Target.allEnemies)),
        Effect(
          EffectType.split,
          selector: Selector(Target.previous),
          amountFrom: Formula(Metric.previousCount, offset: 1),
        ),
        Effect(
          EffectType.damage,
          selector: Selector(Target.enemyHq),
          repeat: Formula(Metric.units, side: Allegiance.enemy),
          amount: 2,
        ),
      ]),
    ]);
    final state = arena(
      hand: ['chain'],
      pieces: [unit(3, Side.b, 'foot', 0), unit(4, Side.b, 'tank', 1)],
    );
    final hits = previewHits(g.rules, g.view(state, Side.a), const Play(0));
    expect(
      {for (final e in hits.entries) e.key: e.value.loss},
      {3: 2, 4: 1, 2: 4},
    );
    final result = act(state, const Play(0), game: g);
    for (final id in hits.keys) {
      expect(
        hits[id]!.loss,
        state.piece(id)!.health - result.state.piece(id)!.health,
      );
    }
  });

  test('逐点随机伤害只余一个目标时逐次应用单次承伤上限', () {
    final g = engine([
      card(
        'cap',
        CardKind.tank,
        abilities: [
          Ability(Trigger.passive, const [
            Effect(
              EffectType.passive,
              passive: Passive.incomingLimit,
              amount: 1,
            ),
          ]),
        ],
      ),
      spell('salvo', const [
        Effect(
          EffectType.distribute,
          selector: Selector(Target.allEnemies),
          amount: 3,
        ),
      ]),
    ]);
    final s = arena(
      hand: ['salvo'],
      pieces: [unit(3, Side.b, 'cap', 0, game: g)],
    );
    const play = Play(0);
    final hits = previewHits(g.rules, g.view(s, Side.a), play);
    expect(hits[3], (loss: 3, lethal: false, uncertain: false));
    expect(act(s, play, game: g).state.piece(3)!.health, 1);
  });

  test('范围指令以瞄准目标为中心，只标记同排相邻单位', () {
    final g = engine([
      spell('radius', const [
        Effect(
          EffectType.volley,
          selector: Selector(Target.manual, side: Allegiance.enemy, radius: 1),
          amount: 2,
        ),
      ]),
    ]);
    final s = arena(
      hand: ['radius'],
      hqSlot: 4,
      pieces: [
        for (int n = 0; n < 4; n++) unit(3 + n, Side.b, 'foot', n),
        unit(7, Side.b, 'foot', 0, front: true),
      ],
    );
    const play = Play(0, target: 4);
    final hits = previewHits(g.rules, g.view(s, Side.a), play);
    expect(hits.keys, unorderedEquals([3, 4, 5]));
    final result = act(s, play, game: g).state;
    for (final p in s.pieces) {
      expect(hits[p.uid]?.loss ?? 0, p.health - result.piece(p.uid)!.health);
    }
  });

  group('范围指令与亡计的总部防御', () {
    // The first wave removes the defenders. Resolve public death effects
    // for their owner before projecting the follow-up shot at the HQ.
    final g = engine([
      for (final id in ['coast', 'conditional', 'opposite'])
        card(
          id,
          CardKind.infantry,
          hp: 3,
          abilities: [
            Ability(
              Trigger.death,
              [
                Effect(
                  EffectType.heal,
                  selector: id == 'opposite' ? enemy : own,
                  amount: 2,
                ),
              ],
              condition: id == 'conditional'
                  ? const Check(Predicate.frontline, side: Allegiance.any)
                  : null,
            ),
          ],
        ),
      for (final n in [1, 2, 3, 5])
        spell('salvo$n', [
          const Effect(
            EffectType.barrage,
            selector: Selector(Target.allEnemies),
            amount: 4,
          ),
          Effect(EffectType.damage, selector: enemy, amount: n),
        ]),
      spell('scatter', const [
        Effect(
          EffectType.damage,
          selector: Selector(Target.randomEnemy),
          amount: 4,
        ),
        Effect(EffectType.damage, selector: enemy, amount: 2),
      ]),
    ]);
    const play = Play(0);
    MatchState battle(
      String order,
      List<String> defenders, {
      bool suppressed = false,
    }) {
      final s = arena(
        hand: [order],
        pieces: [
          for (final (slot, id) in defenders.indexed)
            unit(
              slot + 3,
              Side.b,
              id,
              slot,
              game: g,
            ).copyWith(suppressed: suppressed),
        ],
      );
      return s.copyWith(
        pieces: [
          for (final p in s.pieces)
            p.uid == 2 ? p.copyWith(health: 2, maxHealth: 2) : p,
        ],
      );
    }

    test('满防时亡计仍能抵消后续伤害，不能误报致命或抵挡', () {
      for (final damage in [1, 2]) {
        final s = battle('salvo$damage', ['coast']);
        final before = s.hash;
        final hits = previewHits(g.rules, g.view(s, Side.a), play);
        expect(hits[3]?.lethal, isTrue);
        expect(hits.containsKey(2), isFalse);
        expect(s.hash, before);
        expect(act(s, play, game: g).state.piece(2)!.health, 4 - damage);
      }
    });

    test('多张亡计都计入净损失，抑制、归属和实际致命各自结算', () {
      for (final (s, loss) in [
        (battle('salvo3', ['coast']), 1),
        (battle('salvo5', ['coast', 'coast']), 1),
        (battle('salvo5', ['coast']), 2),
        (battle('salvo2', ['coast'], suppressed: true), 2),
        (battle('salvo2', ['opposite']), 2),
      ]) {
        final hits = previewHits(g.rules, g.view(s, Side.a), play);
        final result = act(s, play, game: g).state;
        expect(hits[2], (loss: loss, lethal: loss == 2, uncertain: false));
        expect(result.piece(2)!.health, 2 - loss);
        expect(hits.containsKey(1), isFalse);
      }
    });

    test('条件亡计的加防不能当成确定伤害', () {
      final s = battle('salvo2', ['conditional']);
      final result = previewAction(g.rules, g.view(s, Side.a), play);
      final hits = result.hits;
      expect(hits[2], (loss: null, lethal: false, uncertain: true));
      expect(result.stats[2], (attack: 0, defense: 0, uncertain: true));
      expect(hits[3]?.lethal, isTrue);
    });

    test('随机击杀可能触发亡计，不能预报确定斩杀', () {
      final s = battle('scatter', ['coast', 'foot']);
      final hits = previewHits(g.rules, g.view(s, Side.a), play);
      expect(hits[2], (loss: null, lethal: false, uncertain: true));
      expect(hits[3]?.uncertain, isTrue);
      expect(hits[4]?.uncertain, isTrue);
    });
  });

  group('基础包与中日合包', () {
    final rules = expandedCatalog().rules;
    final g = GameEngine(rules);
    MatchState table(
      String id, {
      String enemy = 'japan',
      List<String> deck = const ['tide.sailor'],
    }) {
      Piece deploy(int uid, Side owner, String name, int slot) =>
          Piece.deploy(uid, owner, rules[name], slot, fresh: false);
      return MatchState(
        phase: Phase.battle,
        turn: 8,
        rng: 37,
        nextUid: 20,
        a: Commander(
          faction: 'china',
          credits: 24,
          capacity: 10,
          hand: [id],
          campaign: const {'casualties': 2, 'lost': 1},
          deck: const ['tide.sailor'],
        ),
        b: Commander(faction: enemy, credits: 5, capacity: 5, deck: deck),
        pieces: [
          deploy(1, Side.a, 'china.hq', 0),
          deploy(2, Side.b, '$enemy.hq', 0),
          deploy(3, Side.b, 'tide.sailor', 1).copyWith(health: 6, maxHealth: 6),
          deploy(4, Side.b, 'tide.eel', 2),
          deploy(5, Side.a, 'tide.sailor', 1).copyWith(attack: 4),
          deploy(
            6,
            Side.a,
            'tide.eel',
            2,
          ).copyWith(attack: 5, lane: Lane.front),
          deploy(7, Side.b, 'tide.sailor', 3).copyWith(traits: [Trait.covert]),
        ],
      );
    }

    for (final (id, target) in <(String, int?)>[
      ('tide.barrage', null),
      ('ember.depot', 3),
      ('frost.rockets', null),
      ('japan.dawn', null),
      ('japan.naval', 3),
      ('china.siege', 3),
      ('china.solidarity', null),
      ('china.sacrifice', 5),
      ('china.feint', null),
      ('china.wuhan', null),
      ('china.bayonet', null),
      ('china.august', null),
      ('china.loyalty', 2),
      ('china.rail', null),
      ('china.archive', 2),
      ('china.flood', null),
      ('china.war', null),
      ('china.yangtze', null),
      ('china.rise', null),
      ('china.sunset', 2),
      ('china.untilEnd', null),
    ]) {
      test('$id 与实战损失逐张一致且略过隐蔽单位', () {
        final s = table(id);
        final view = g.view(s, Side.a);
        final action = Play(0, target: target);
        final hits = previewHits(rules, view, action);
        expect(hits, isNotEmpty);
        expect(hits.containsKey(7), isFalse);
        final result = act(s, action, game: g);
        for (final p in s.pieces) {
          final loss = p.health - (result.state.piece(p.uid)?.health ?? 0);
          expect(hits[p.uid]?.loss ?? 0, loss, reason: 'uid=${p.uid}');
          expect(
            hits[p.uid]?.lethal ?? false,
            loss == p.health,
            reason: 'uid=${p.uid}',
          );
        }
      });
    }

    test('友军加防再自伤后仍有净增益，不会显示负数或盾牌', () {
      final s = table('china.light');
      const play = Play(0, target: 5);
      expect(previewHits(rules, g.view(s, Side.a), play), isEmpty);
      final result = act(s, play, game: g);
      expect(result.state.piece(5)!.health, s.piece(5)!.health + 2);
    });

    test('指令击毁远海巡航机后预览其亡计对出牌方总部的伤害', () {
      final s = table('ember.depot');
      final board = s.copyWith(
        pieces: [
          for (final p in s.pieces)
            if (p.uid == 3)
              Piece.deploy(
                3,
                Side.b,
                rules['tide.watch'],
                1,
                fresh: false,
              ).copyWith(health: 1)
            else
              p,
        ],
      );
      const play = Play(0, target: 3);
      final hits = previewHits(rules, g.view(board, Side.a), play);
      expect(hits[1]!.loss, 5);
      expect(hits[2]!.loss, 3);
      final result = act(board, play, game: g);
      expect(result.state.piece(1)!.health, 15);
    });

    for (final id in ['china.wave', 'china.yangtze', 'china.yellowRiver']) {
      test('$id 逐个召唤抵抗单位时累加 PK36 的分摊伤害', () {
        final s = table(id);
        final board = s.copyWith(
          pieces: [
            for (final p in s.pieces)
              if (p.uid == 5)
                Piece.deploy(5, Side.a, rules['china.pk36'], 1, fresh: false)
              else if (p.uid != 7)
                p,
          ],
        );
        const play = Play(0);
        final hits = previewHits(rules, g.view(board, Side.a), play);
        final result = act(board, play, game: g).state;
        expect(hits[2]!.loss, greaterThan(0));
        for (final p in board.pieces) {
          final lost = p.health - (result.piece(p.uid)?.health ?? 0);
          expect(
            hits[p.uid]?.loss ?? 0,
            lost < 0 ? 0 : lost,
            reason: 'uid=${p.uid}',
          );
        }
      });
    }

    test('人民万岁触发抵抗时，仅独自抵抗才预览固定自伤', () {
      for (final count in [1, 2]) {
        final s = table('china.cheer');
        final board = s.copyWith(
          pieces: [
            for (final p in s.pieces)
              if (p.uid != 5 && p.uid != 6) p,
            for (int i = 1; i <= count; i++)
              Piece.deploy(
                4 + i,
                Side.a,
                rules['china.northeast'],
                i,
                fresh: false,
              ),
          ],
        );
        const play = Play(0);
        final hits = previewHits(rules, g.view(board, Side.a), play);
        final result = act(board, play, game: g).state;
        if (count == 1) {
          expect(
            hits[5]!.loss,
            board.piece(5)!.health - result.piece(5)!.health,
          );
        } else {
          expect(hits, isEmpty);
          expect(result.piece(5)!.health, greaterThan(board.piece(5)!.health));
        }
      }
    });
    test('针对日本的追加伤害按目标总部所属阵营计算', () {
      for (final country in ['japan', 'tide']) {
        final view = g.view(table('china.sunset', enemy: country), Side.a);
        final hits = previewHits(rules, view, const Play(0, target: 2));
        expect(hits[2]!.loss, country == 'japan' ? 17 : 12);
      }
    });
    test('不通过反击指令的伤害泄露敌方牌库', () {
      Map<int, ProjectedHit> forecast(String hidden) => previewHits(
        rules,
        g.view(table('china.retaliate', deck: [hidden]), Side.a),
        const Play(0),
      );
      final hidden = forecast('china.puppet');
      expect(hidden, forecast('tide.sailor'));
      expect(hidden.keys, unorderedEquals([2, 3, 4]));
      expect(hidden.values.every((h) => h.loss == null && h.uncertain), isTrue);
    });
  });
}
