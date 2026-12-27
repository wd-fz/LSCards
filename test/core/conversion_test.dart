import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final g = engine([
    ...pack.rules.cards.values,
    card('hidden', CardKind.tank, traits: [Trait.covert]),
    card(
      'new',
      CardKind.tank,
      power: 4,
      hp: 6,
      traits: [Trait.mountain],
      abilities: [
        Ability(Trigger.deploy, [ping]),
      ],
    ),
    spell('replace', [
      const Effect(EffectType.convert, selector: manual, token: 'new'),
    ]),
    spell('hide', [
      const Effect(EffectType.convert, selector: manual, token: 'hidden'),
    ]),
    for (final scope in ConvertScope.values.where((m) => !m.board))
      spell(scope.name, [
        Effect(
          EffectType.convert,
          scope: scope,
          token: 'trap',
          amount: scope.counted ? 2 : 1,
        ),
      ]),
    card(
      'dual',
      CardKind.infantry,
      abilities: [
        Ability(Trigger.deploy, [
          const Effect(
            EffectType.convert,
            scope: ConvertScope.chosenHand,
            token: 'tank',
          ),
          const Effect(EffectType.convert, selector: manual, token: 'foot'),
        ]),
      ],
    ),
    card(
      'veto',
      CardKind.counter,
      abilities: [
        Ability(Trigger.enemyPlay, [cancel]),
      ],
    ),
  ]);
  Transition go(MatchState s, GameAction a) => act(s, a, game: g);
  void reject(MatchState s, Play p) {
    final result = g.apply(s, s.active, p);
    expect(result.state, same(s));
    expect(result.events.single.code, 'illegal');
  }

  test('战场转换在原位重建卡面，保留行动、控制与来源，不触发部署和亡计', () {
    final original =
        Piece.deploy(
          3,
          Side.b,
          g.rules['dead'],
          0,
          origin: Side.a,
          fresh: false,
        ).copyWith(
          lane: Lane.front,
          attacks: 1,
          moved: true,
          immune: true,
          pinnedUntil: 11,
          suppressed: true,
          health: 12,
          attack: 9,
          links: {4: 2},
        );
    final s = arena(
      hand: ['replace'],
      pieces: [
        original,
        unit(4, Side.b, 'foot', 1, front: true).withLink(3, 2),
      ],
    );
    final t = go(s, const Play(0, target: 3));
    final p = t.state.piece(3)!;
    expect(
      (p.cardId, p.slot, p.lane, p.origin, p.owner),
      ('new', 0, Lane.front, Side.a, Side.b),
    );
    expect(
      (p.attack, p.health, p.maxHealth, p.attacks, p.moved, p.fresh),
      (4, 6, 6, 1, true, false),
    );
    expect(p.traits, {Trait.mountain});
    expect(p.suppressed || p.immune || p.pinned, false);
    expect(p.links, isEmpty);
    expect(t.state.piece(4)!.links, isEmpty);
    expect(t.state.nextUid, s.nextUid);
    expect(t.state.b.discard, isEmpty);
    expect(
      t.events.where(
        (e) => [
          EventType.damage,
          EventType.death,
          EventType.deploy,
        ].contains(e.type),
      ),
      isEmpty,
    );
    final event = t.events.singleWhere((e) => e.type == EventType.convert);
    expect(GameEvent.fromJson(event.toJson()).exposed!.toJson(), p.toJson());
  });

  test('封锁山口只覆盖中心和直接邻居，不能指定总部、己军或隐蔽单位', () {
    final s = arena(
      hqSlot: 4,
      hand: ['ridge.collapse'],
      pieces: [
        unit(3, Side.b, 'armor', 0),
        unit(4, Side.b, 'shield', 1),
        unit(5, Side.b, 'tank', 2),
        unit(6, Side.b, 'hidden', 3, game: g),
        unit(7, Side.a, 'foot', 0),
      ],
    );
    for (final id in [1, 2, 6, 7]) {
      reject(s, Play(0, target: id));
    }
    final t = go(s, const Play(0, target: 4));
    expect(
      t.events.where((e) => e.type == EventType.convert).map((e) => e.source),
      [4, 3, 5],
    );
    for (final id in [3, 4, 5]) {
      final p = t.state.piece(id)!;
      expect(
        (p.cardId, p.attack, p.health, p.armor),
        ('neutral.straggler', 1, 1, 0),
      );
    }
    final edge = go(s, const Play(0, target: 5));
    expect(edge.state.piece(3)!.cardId, 'armor');
    expect(edge.state.piece(6)!.cardId, 'hidden');
    expect(go(s, const Play(0, target: 3)).state.piece(5)!.cardId, 'tank');
    expect(t.state.a.credits, 1);
    expect(t.state.b.discard, isEmpty);
  });

  test('隐蔽转换结果只向持有方展示，公共事件没有卡面', () {
    final t = go(
      arena(hand: ['hide'], pieces: [unit(3, Side.b, 'foot', 0)]),
      const Play(0, target: 3),
    );
    expect(g.view(t.state, Side.a).piece(3)!.masked, true);
    expect(g.view(t.state, Side.b).piece(3)!.cardId, 'hidden');
    final event = t.events.singleWhere((e) => e.type == EventType.convert);
    expect(event.cardId, isNull);
    expect(event.exposed, isNull);
  });

  test('海隼在自己的回合结束和开始时转换，反复转换不新增实体', () {
    var s = go(arena(hand: ['tide.petrel']), const Play(0, slot: 1)).state;
    for (final id in [
      'tide.petrel_f',
      'tide.petrel',
      'tide.petrel_f',
      'tide.petrel',
    ]) {
      final t = go(s, const EndTurn());
      expect(t.events.where((e) => e.type == EventType.convert), hasLength(1));
      s = t.state;
      expect(s.piece(20)!.cardId, id);
      expect(s.pieces, hasLength(3));
      expect(MatchState.fromJson(s.toJson()).hash, s.hash);
    }
  });

  test('手选使用出牌前位置，同名牌、反制和明牌顺序稳定', () {
    final initial = arena(
      hand: ['foot', 'river.barter', 'foot'],
      deck: ['gun'],
    );
    final s = initial.copyWith(a: initial.a.copyWith(revealed: [0, 2]));
    final choices = g
        .view(s, Side.a)
        .legal
        .whereType<Play>()
        .where((p) => p.index == 1);
    expect(choices.map((p) => p.handTarget), [0, 2]);
    for (final i in [null, -1, 1, 3, 9]) {
      reject(s, Play(1, handTarget: i));
    }
    reject(s, const Play(0, slot: 0, handTarget: 1));
    for (final p in choices) {
      final t = go(s, GameAction.fromJson(p.toJson()));
      final hand = ['foot', 'foot', 'gun']
        ..[p.handTarget == 0 ? 0 : 1] = 'neutral.stock';
      expect(t.state.a.hand, hand);
      expect(t.state.a.credits, 7);
      expect(t.state.a.discard, ['river.barter']);
      expect(
        g.view(t.state, Side.b).opponent.revealed,
        hand.take(2).toList().asMap(),
      );
      final event = t.events.singleWhere((e) => e.type == EventType.convert);
      expect(event.toJson(), {
        'type': 'convert',
        'code': 'hand',
        'side': 'a',
        'value': 1,
      });
      final use = go(t.state, Play(hand.indexOf('neutral.stock')));
      expect(use.state.a.credits, 8);
    }
    final empty = arena(hand: ['river.barter']);
    expect(
      explainCard(g.view(empty, Side.a), g.rules, 0)!.code,
      'convertMissing',
    );
    final veto = go(
      arena(hand: ['river.barter', 'tank'], secrets: ['veto']),
      const Play(0, handTarget: 1),
    );
    expect(veto.state.a.hand, ['tank']);
    expect(veto.events.where((e) => e.type == EventType.convert), isEmpty);
  });

  test('部署可同时选择手牌、战场目标和插入位置', () {
    final s = arena(
      hand: ['foot', 'dual'],
      pieces: [unit(3, Side.b, 'shield', 1)],
    );
    reject(s, const Play(1, slot: 0, handTarget: 0));
    reject(s, const Play(1, slot: 0, target: 3));
    final t = go(s, const Play(1, slot: 0, target: 3, handTarget: 0));
    expect(t.state.a.hand, ['tank']);
    expect(t.state.piece(3)!.cardId, 'foot');
    expect(t.state.piece(20)!.slot, 0);
  });

  test('敌方随机转换不触碰已激活反制，空手不消耗随机数', () {
    for (final hand in [
      <String>[],
      ['foot', 'plane', 'tank'],
    ]) {
      final s = arena(
        hand: ['ember.splicer'],
        enemyHand: hand,
        secrets: ['counter'],
      );
      final t = go(s, const Play(0, slot: 1));
      expect(t.state.hash, go(s, const Play(0, slot: 1)).state.hash);
      expect(t.state.b.secrets, ['counter']);
      expect(
        t.state.b.hand.where((id) => id == 'neutral.plan'),
        hasLength(hand.isEmpty ? 0 : 1),
      );
      expect(g.view(t.state, Side.a).opponent.revealed, isEmpty);
      if (hand.isEmpty) expect(t.state.rng, s.rng);
    }
  });

  test('转换牌库顶后立刻按原顺序抽牌，隐藏事件不暴露牌名和位置', () {
    final t = go(arena(hand: ['pine.pathfinder']), const Play(0, slot: 0));
    expect(t.state.a.hand, ['pine.rush']);
    expect(t.state.a.deck, ['gun']);
    expect(t.state.a.discard, isEmpty);
    expect(t.events.singleWhere((e) => e.type == EventType.convert).toJson(), {
      'type': 'convert',
      'side': 'a',
      'code': 'deck',
      'value': 1,
    });
  });

  test('随机、全部、牌库顶限制数量，随机无放回且保持可重演', () {
    for (final m in ConvertScope.values.where(
      (m) => !m.board && m != ConvertScope.chosenHand,
    )) {
      const ids = ['foot', 'gun', 'tank', 'plane'];
      final s = arena(hand: [m.name, ...ids], deck: ids);
      final t = go(s, const Play(0));
      final pile = m.hand ? t.state.a.hand : t.state.a.deck;
      expect(pile.where((id) => id == 'trap'), hasLength(m.counted ? 2 : 4));
      expect(m.hand ? t.state.a.deck : t.state.a.hand, ids);
      if (m == ConvertScope.topDeck) {
        expect(pile, ['trap', 'trap', 'tank', 'plane']);
      }
      expect(
        t.state.hash,
        go(MatchState.fromJson(s.toJson()), const Play(0)).state.hash,
      );
      expect(t.state.rng == s.rng, !m.random);
    }
  });

  test('AI 优先转换相邻高价值目标，避免误用唯一一张手牌', () {
    final s = arena(
      hand: ['ridge.collapse', 'river.barter'],
      hqSlot: 4,
      pieces: [
        unit(3, Side.b, 'armor', 0),
        unit(4, Side.b, 'shield', 1),
        unit(5, Side.b, 'tank', 2),
      ],
    );
    final move = Opponent(g.rules).choose(g.view(s, Side.a)) as Play;
    expect((move.index, move.target), (0, 4));
    expect(
      Opponent(g.rules).choose(g.view(arena(hand: ['river.barter']), Side.a)),
      isA<EndTurn>(),
    );
  });

  test('模组体检拒绝无效引用、总部、错误区域、手选敌方、错误触发与数量', () {
    const lint = CardLinter();
    for (final effect in [
      const Effect(EffectType.convert, token: 'missing'),
      const Effect(
        EffectType.convert,
        token: 'tide.hq',
        scope: ConvertScope.allHand,
      ),
      const Effect(
        EffectType.convert,
        token: 'neutral.stock',
        selector: manual,
      ),
      const Effect(EffectType.convert, token: 'tide.scout', selector: enemy),
      const Effect(
        EffectType.convert,
        token: 'tide.scout',
        selector: Selector(Target.self, side: Allegiance.enemy),
        scope: ConvertScope.chosenHand,
      ),
      const Effect(
        EffectType.convert,
        token: 'tide.scout',
        scope: ConvertScope.randomHand,
        amount: 10,
      ),
      const Effect(
        EffectType.convert,
        token: 'tide.scout',
        scope: ConvertScope.topDeck,
        amount: 0,
      ),
      const Effect(EffectType.draw, scope: ConvertScope.topDeck),
    ]) {
      final c = pack.rules['river.barter'].copyWith(
        abilities: [
          Ability(Trigger.deploy, [effect]),
        ],
      );
      expect(
        lint.inspect(c, pack.rules).where((e) => e.isError),
        isNotEmpty,
        reason: effect.toJson().toString(),
      );
      expect(Effect.fromJson(effect.toJson()).toJson(), effect.toJson());
    }
    final bad = pack.rules['tide.petrel'].copyWith(
      abilities: [
        Ability(Trigger.turnEnd, [
          const Effect(
            EffectType.convert,
            token: 'neutral.stock',
            scope: ConvertScope.chosenHand,
          ),
        ]),
      ],
    );
    expect(
      lint.inspect(bad, pack.rules).any((e) => e.code == 'convert.target'),
      true,
    );
  });

  test('五个预组各有四张转换牌，五张转换衍生牌不能组入，沙盒保留循环引用', () async {
    for (final d in presets(pack.beforeManuscript!, strict: true)) {
      expect(
        d.cards.where(
          (id) => pack.rules[id].abilities
              .expand((a) => a.effects)
              .any((e) => e.type == EffectType.convert),
        ),
        hasLength(4),
      );
    }
    for (final id in [
      'neutral.launch',
      'neutral.stock',
      'neutral.plan',
      'neutral.straggler',
      'tide.petrel_f',
    ]) {
      expect(pack.rules[id].collectible, false);
      expect(
        Deck('x', 'tide', [id]).inspect(pack.rules).length,
        greaterThan(1),
      );
    }
    final trial = sandbox(pack, 'tide.petrel', pack);
    expect(trial.pack.rules.cards.keys, contains('tide.petrel_f'));
    await trial.session.close();
  });

  test('1.7.1 随附实战回放按原版规则完整核验', () {
    final log = MatchLog.decode(
      File('docs/replays/v1.7.1.txt').readAsStringSync(),
    );
    final replay = ReplayTimeline.verify(pack, log);
    expect(replay.turns, 27);
    expect(replay.length, log.actions.length + 1);
    expect(replay.historicalPack(0), same(pack.beforeSupport));
    expect(replay.winner, isNotNull);
  });

  for (final (version, old, hash, size) in [
    (
      '1.6.x',
      pack.beforeConvert!,
      '1a95acca6068b8f4ea31d0e0c3e0ed86d8f73e0ac54aa5114bd1d3b33a75f4b8',
      312,
    ),
    (
      '1.7.0',
      pack.beforeReinforcements!,
      '8cb5d702a60ba318f2d05150f4df6f3a409c9a0f62d2653189b361ecec25c95f',
      321,
    ),
    (
      '1.7.1',
      pack.beforeSupport!,
      'ed2c3cb9303ad3c5d698bdc9a08aabe57acf16a56018672c33d132f0b69d24d0',
      337,
    ),
    (
      '1.10.0',
      pack.beforeManuscript!,
      '9f27a0344e91026957e9c212710e6b6d698f4220c718e7584a94289dd9d776d3',
      407,
    ),
    (
      '1.9.0',
      pack.beforeInterdiction!,
      '42798884271a5100185075e8d5b3fa685d044dccb0354d9d4bdbef53295f4946',
      387,
    ),
    (
      '1.8.x',
      pack.beforeSupply!,
      '595d1d2da93f9682787e14af3d561546543144f0d5622872bf6711e039128684',
      377,
    ),
    (
      '1.7.2',
      pack.beforeRally!,
      'c10c88b6abc22982b9812d2a82da08f146e8365db52c7c03d11aa17b6f34d06a',
      357,
    ),
  ]) {
    test('$version 规则摘要和已下过的操作按旧版核验，存档可续局', () async {
      expect(old.rulesHash, hash);
      expect(old.rules.cards, hasLength(size));
      expect(pack.rulesForLog(hash), same(old));
      final game = MatchController.start(
        old,
        Lineup(
          a: Deck.starter(old.rules, 'tide', '东'),
          b: Deck.starter(old.rules, 'ridge', '西'),
          seed: 42,
        ),
      );
      addTearDown(game.close);
      for (final move in [
        Mulligan(),
        Mulligan([1]),
        const EndTurn(),
      ]) {
        expect((await game.dispatch(game.active, move)).accepted, true);
      }
      final resumed = MatchController.resume(
        pack,
        MatchLog.decode(game.log.code),
      );
      addTearDown(resumed.close);
      expect(resumed.stateHash, game.stateHash);
      expect(resumed.log.rulesHash, old.rulesHash);
      expect(
        (await resumed.dispatch(resumed.active, const EndTurn())).accepted,
        true,
      );
    });
  }
}
