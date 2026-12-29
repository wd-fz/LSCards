import 'dart:convert';
import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/recipes.dart';
import 'package:lscards/pack/rule_source.dart';
import 'package:test/test.dart';

import '../../tool/test_archives.dart' show testArchive;

void main() {
  final stock = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final mod = KPack.decode(
    testArchive('docs/examples/buoy.kpack').readAsBytesSync(),
  );
  final book = mod.rules;
  final game = GameEngine(book);
  const a = Side.a, b = Side.b;
  String id(int n) => 'buoy.unit-$n';
  Piece u(int uid, Side side, int number, int slot) =>
      Piece.deploy(uid, side, book[id(number)], slot, fresh: false);
  MatchState board(
    List<int> cards, {
    List<Piece> pieces = const [],
    List<int> enemy = const [],
    int hp = 20,
    int n = 0,
  }) {
    Commander player(List<int> hand, int counters) => Commander(
      faction: 'buoy',
      credits: 24,
      capacity: 8,
      campaign: {if (counters > 0) 'mod:航标': counters},
      deck: List.filled(39, id(2)),
      hand: hand.map(id),
    );
    return MatchState(
      a: player(cards, n),
      b: player(enemy, 0),
      active: a,
      turn: 3,
      phase: Phase.battle,
      rng: 934923,
      nextUid: 20,
      pieces: [
        Piece.deploy(1, a, book['buoy.hq'], 2).copyWith(health: hp),
        Piece.deploy(2, b, book['buoy.hq'], 2),
        ...pieces,
      ],
    );
  }

  MatchState run(MatchState s, GameAction action, {GameEngine? engine}) {
    final e = engine ?? game;
    final t = e.apply(s, s.active, action);
    expect(t.accepted, isTrue, reason: action.toJson().toString());
    final copy = e.apply(
      MatchState.fromJson(asJson(jsonDecode(jsonEncode(s.toJson())))),
      s.active,
      GameAction.fromJson(action.toJson()),
    );
    expect(copy.state.hash, t.state.hash);
    expect(copy.events.map((e) => e.toJson()), t.events.map((e) => e.toJson()));
    return t.state;
  }

  RuleBook replace(Map<int, List<Ability>> edits) {
    final edited = {
      for (final e in edits.entries)
        id(e.key): book[id(e.key)].copyWith(abilities: e.value),
    };
    final next = RuleBook(
      factions: book.factions.values,
      cards: book.cards.values.map((c) => edited[c.id] ?? c),
    );
    expect(const CardLinter().check(next).where((e) => e.isError), isEmpty);
    return next;
  }

  test('内置、中日模组与三代示例都能打开规则文本再应用，字段不丢失', () {
    for (final pack in [
      stock,
      mod,
      for (final path in [
        'mods/deepshawn.kpack',
        'docs/examples/watch.kpack',
        'docs/examples/cape-defense.kpack',
      ])
        KPack.decode(testArchive(path).readAsBytesSync()),
    ]) {
      for (final card in pack.rules.cards.values) {
        final text = RuleSource.encode(card.abilities);
        final abilities = RuleSource.parse(text);
        expect(
          abilities.map((a) => a.toJson()),
          card.abilities.map((a) => a.toJson()),
          reason: card.id,
        );
        expect(RuleSource.encode(abilities), text, reason: card.id);
      }
    }
  });

  test('夜航信标独立预组、单卡与文本相同，复制牌不会修改原包，AI 两边可复盘', () {
    final pack = stock.withMod(mod);
    final demo = presets(mod, strict: true).single;
    expect(
      Deck.fromCode(
        File('docs/examples/buoy.txt').readAsStringSync().trim(),
        pack.rules,
      ).cards,
      demo.cards,
    );
    expect(mod.rules.cards.values.every((c) => c.maneuver == null), isTrue);
    expect(demo.inspect(pack.rules), isEmpty);
    final ruleText = File('docs/examples/buoy.json').readAsStringSync();
    final target = stock.newMod(
      const ModProfile(id: 'canal', title: '运河区'),
      const FactionProfile(
        id: 'cove',
        title: '湾地',
        color: 0x348994,
        headquarters: '水闸',
      ),
      template: 'tide',
    );
    final incoming = CardDraft.fromCode(
      File('docs/examples/buoy.lscard').readAsStringSync(),
      pack: target,
      base: stock,
    ).forFaction(target, 'cove');
    final imported = incoming.apply(target, incoming.text);
    expect(incoming.card.faction, 'cove');
    expect(target.rules.cards, hasLength(1));
    expect(
      RuleSource.encode(imported.rules[incoming.card.id].abilities),
      ruleText.trim(),
    );
    expect(
      incoming.card.abilities.map((e) => e.toJson()),
      book[id(3)].abilities.map((e) => e.toJson()),
    );
    expect(stock.rules.cards.containsKey(id(3)), isFalse);
    final other = GameEngine(KPack.decode(mod.encode()).rules);
    final ai = Opponent(book);
    for (final seed in [1, 90, 211]) {
      var s = game.start(demo.loadout, demo.loadout, seed: seed);
      var replay = s;
      var actions = 0;
      while (s.phase != Phase.finished && actions++ < 640) {
        final choice = ai.choose(game.view(s, s.active));
        final t = game.apply(s, s.active, choice);
        expect(t.accepted, isTrue, reason: '$seed $actions ${choice.toJson()}');
        replay = other
            .apply(replay, replay.active, GameAction.fromJson(choice.toJson()))
            .state;
        s = t.state;
        expect(s.hash, replay.hash, reason: '$seed $actions');
      }
      expect(s.phase, Phase.finished);
    }
  });

  test('有条件的动态伤害在消耗计数前取值，条件不成立时只走否则', () {
    for (final n in [0, 1, 2, 3, 7]) {
      final after = run(board([3], n: n), const Play(0, slot: 0));
      expect(after.piece(2)!.health, 20 - (n < 2 ? 0 : n.clamp(0, 4)));
      expect(after.a.marks('航标'), n < 2 ? n + 1 : n - 2);
    }
  });
  test('不同卡共享同名限次，己方与敌方独立，每回合恢复', () {
    var s = board(
      [1, 1],
      enemy: [1],
      pieces: [u(3, a, 2, 0), u(4, a, 6, 1), u(5, b, 2, 0)],
    );
    s = run(s, const Play(0, slot: 3));
    expect(s.a.marks('航标'), 2);
    s = run(s, const Advance(3, 0));
    expect(s.a.marks('航标'), 2);
    expect(s.a.hand, hasLength(1));
    s = run(s, const EndTurn());
    s = run(s, const Play(0, slot: 2));
    expect(s.b.marks('航标'), 2);
    s = run(s, const EndTurn());
    s = run(s, const Play(0, slot: 3));
    expect(s.a.marks('航标'), 4);
  });

  test('待触发指令在总部公开并遵守叠加上限，暗置反制始终保密，进入前线才揭示', () {
    var s = board([7, 7, 10], pieces: [u(3, b, 2, 0)], hp: 10);
    s = run(s, const Play(0));
    s = run(s, const Play(0));
    s = run(s, const Play(0));
    final v = game.view(s, b);
    expect(v.opponent.pending, {'rule:${id(7)}:0': 1});
    expect(v.opponent.secretCount, 0);
    expect(v.opponent.discard, [id(7), id(7)]);
    expect(s.a.secrets, [id(10)]);
    s = run(s, const EndTurn());
    final t = game.apply(s, b, const Advance(3, 0));
    expect(t.accepted, isTrue);
    expect(
      t.events.where((e) => e.type == EventType.reveal).single.cardId,
      id(10),
    );
    expect(t.state.piece(3)!.health, 1);
    s = run(t.state, const EndTurn());
    expect(s.piece(1)!.health, 13);
    expect(game.view(s, a).me.pending, isEmpty);
    expect(s.a.hand, hasLength(2));
    s = run(run(s, const EndTurn()), const EndTurn());
    expect(s.piece(1)!.health, 13);
  });

  test('附加亡计只跟随打出时匹配的单位，读档后仍能联动', () {
    final engine = GameEngine(
      replace({
        7: [
          Ability(Trigger.deploy, const [
            Effect(EffectType.destroy, selector: Selector(Target.allAllies)),
          ]),
        ],
      }),
    );
    final s = run(
      board([8, 1, 7], pieces: [u(3, a, 4, 0), u(4, b, 1, 1)]),
      const Play(0),
      engine: engine,
    );
    expect(s.piece(3)!.marks, {'rule:${id(8)}:0': 1});
    expect(s.piece(4)!.marks, isEmpty);
    final extended = run(s, const Play(0, slot: 1), engine: engine);
    expect(extended.piece(20)!.marks, isEmpty);
    final dead = run(extended, const Play(0), engine: engine);
    expect(dead.a.hand, hasLength(1));
    expect(dead.piece(3), isNull);
    expect(dead.piece(4), isNotNull);
  });

  test('手动组合筛选、相邻范围、前一步的目标与计数，遮蔽单位不能泄露或被选中', () {
    const rule = CardFilter(
      kind: CardKind.infantry,
      minCost: 1,
      maxCost: 2,
      maxOperation: 1,
      minHealth: 1,
      maxHealth: 4,
      without: Trait.armor,
    );
    final engine = GameEngine(
      replace({
        7: [
          Ability(Trigger.deploy, const [
            Effect(
              EffectType.select,
              selector: Selector(
                Target.manual,
                side: Allegiance.enemy,
                radius: 1,
                where: rule,
              ),
            ),
            Effect(EffectType.damage, selector: Selector(Target.previous)),
            Effect(
              EffectType.mark,
              key: '命中',
              amountFrom: Formula(Metric.previousCount),
            ),
          ]),
        ],
      }),
    );
    final hidden = u(
      6,
      b,
      1,
      4,
    ).copyWith(traits: [Trait.covert], marks: {'mod:隐私': 2});
    final s = board(
      [7],
      pieces: [u(3, b, 2, 0), u(4, b, 1, 1), u(5, b, 4, 3), hidden],
    );
    final v = engine.view(s, a);
    expect(v.piece(6)!.masked, isTrue);
    expect(v.piece(6)!.marks, isEmpty);
    expect(v.legal.whereType<Play>().map((p) => p.target), [3, 4]);
    for (final uid in [null, 1, 2, 5, 6, 99]) {
      final denied = engine.apply(s, a, Play(0, target: uid));
      expect(denied.accepted, isFalse);
      expect(denied.state.hash, s.hash);
    }
    final next = run(s, const Play(0, target: 3), engine: engine);
    expect(next.a.marks('命中'), 2);
    expect(next.piece(3)!.health, 3);
    expect(next.piece(4)!.health, 1);
    expect(next.piece(5)!.health, 3);
    expect(next.piece(6)!.health, 2);
  });

  test('生成的副本独立拥有重甲和抵抗，改回零时同步移除抵抗词条，编码可在另一规则本恢复', () {
    final rules = replace({
      7: [
        Ability(Trigger.deploy, [
          Effect(
            EffectType.create,
            token: id(1),
            adjust: const Adjustment(
              cost: -1,
              health: 4,
              resistance: 2,
              grant: Trait.armor,
            ),
          ),
        ]),
      ],
      8: [
        Ability(Trigger.deploy, const [
          Effect(
            EffectType.modifyCards,
            match: CardFilter(trait: Trait.resistance),
            adjust: Adjustment(absolute: true, resistance: 0),
          ),
        ]),
      ],
    });
    final engine = GameEngine(rules);
    var s = run(board([7, 8]), const Play(0), engine: engine);
    final created = rules[s.a.hand.last];
    expect(created.resistance, 2);
    expect(created.armor, 1);
    expect(created.health, 6);
    expect(created.cost, 0);
    s = run(s, const Play(0), engine: engine);
    final other = GameEngine(
      RuleBook(factions: rules.factions.values, cards: rules.cards.values),
    );
    final stored = other.rules[s.a.hand.single];
    expect(stored.traits, contains(Trait.armor));
    expect(stored.traits, isNot(contains(Trait.resistance)));
    expect(stored.resistance, 0);
    expect(other.rules[id(1)].traits, isEmpty);
    expect(other.rules[id(1)].health, 2);
    expect(run(s, const Play(0, slot: 0), engine: other).piece(20)!.armor, 1);
  });

  test('各类模板可完整往返且不为普通模板写入程序标记', () {
    final seen = <String>{};
    for (final c in [book[id(1)], book[id(7)], book[id(10)], book['buoy.hq']]) {
      final card = c.copyWith(abilities: []);
      for (final item in recipes(mod, card, (key) => stock.lookup(key)!)) {
        seen.add(item.id);
        final encoded = RuleSource.encode(item.rules);
        final decoded = RuleSource.parse(encoded);
        expect(
          decoded.map((a) => a.toJson()),
          item.rules.map((a) => a.toJson()),
          reason: item.id,
        );
        final issues = RuleSource.check(
          book,
          card,
          decoded,
        ).where((d) => d.isError);
        expect(issues, isEmpty, reason: '${c.kind} · ${item.id}');
        for (final a in decoded) {
          expect(a.toJson().containsKey('program'), a.extended);
        }
      }
    }
    expect(seen.length, greaterThanOrEqualTo(25));
  });

  test('规则文本拦截类型、结构和错放的参数，不接收卡牌身份、脚本或超限数据', () {
    final raw = book[id(3)].abilities;
    final valid = RuleSource.encode(raw);
    for (final s in [
      '{}',
      '[] trailing',
      '[{}]',
      '[true]',
      '[{"trigger":1,"effects":[{}]}]',
      valid.replaceFirst('deploy', 'nonsense'),
      valid.replaceFirst('"metric"', '"code"'),
      valid.replaceFirst('"effects"', '"faction":"test","effects"'),
      valid.replaceFirst('"type"', '"divisor":1,"type"'),
      valid.replaceFirst(
        '"trigger"',
        '"lifetime":"instant","script":"run","trigger"',
      ),
      ' ' * (RuleSource.maxBytes + 1),
      jsonEncode(List.filled(17, {'effects': [], 'trigger': 'deploy'})),
      '[' * 60 + ']' * 60,
    ]) {
      expect(
        () => RuleSource.parse(s),
        throwsFormatException,
        reason: s.length > 100 ? null : s,
      );
    }
    final supplied = valid.replaceFirst('"metric"', '"factor":1,"metric"');
    expect(RuleSource.encode(RuleSource.parse(supplied)), valid);
    final a = book[id(3)].abilities.first;
    expect(
      () => Ability.fromJson({...a.toJson()}..remove('program')),
      throwsFormatException,
    );
    expect(
      () => Ability.fromJson({...a.toJson(), 'trigger': 'deploy'}),
      throwsFormatException,
    );
  });

  test('规则文本按 UTF-16 定位多条能力、嵌套效果、未知字段和转义后的同名键', () {
    const text = r'''
      [
        {"trigger":"deploy","skill":"测试\\\"{},🪶","effects":[{"type":"draw"}]},
        {"trigger":"death","effects":[{"type":"draw"}, {"type":"damage",
          "selector":{"target":"enemyHq"},"amount":3}]}
      ]
    ''';
    final index = RuleLocations();
    expect(RuleSource.parse(text, locations: index), hasLength(2));
    expect(index.locate('1'), text.indexOf('{"trigger"'));
    expect(index.locate('2'), text.lastIndexOf('{"trigger"'));
    expect(index.locate('2.2'), text.indexOf('{"type":"damage"'));
    expect(index.locate('2.9'), isNull);
    expect(index.locate(''), isNull);
    for (final (inserted, field, expected) in const [
      ('"amount":2,"amount":3', '"amount"', 'source.duplicate'),
      (r'"amount":2,"\u0061mount":3', r'"\u0061mount"', 'source.duplicate'),
      ('"amount":2,"script":1', '"script"', 'source.key'),
    ]) {
      final input = text.replaceFirst('"amount":3', inserted);
      expect(
        () => RuleSource.parse(input),
        throwsA(
          isA<FormatException>()
              .having((e) => e.message, 'message', expected)
              .having((e) => e.offset, 'offset', input.lastIndexOf(field)),
        ),
      );
    }
    final long = text.replaceFirst('测试', 'x' * 109000);
    expect(RuleSource.parse(long), hasLength(2));
    expect(
      () => RuleSource.parse('{', locations: index),
      throwsFormatException,
    );
    expect(index.locate('1'), isNull);
  });

  test('失效目标、重复参数和动态规则的错误都定位到对应能力', () {
    List<String> errors(int n, Ability a) => RuleSource.check(
      book,
      book[id(n)],
      [a],
    ).where((d) => d.isError).map((d) => d.code).toList();
    const draw = Effect(EffectType.draw);
    expect(
      errors(7, Ability(Trigger.death, [draw], lifetime: Lifetime.granted)),
      contains('program.lifetime'),
    );
    expect(
      errors(
        7,
        Ability(
          Trigger.turnStart,
          [draw],
          lifetime: Lifetime.ongoing,
          stackLimit: 25,
        ),
      ),
      contains('program.lifetime'),
    );
    expect(
      errors(1, Ability(Trigger.deploy, [draw], limit: RepeatLimit.shared)),
      contains('advanced.name'),
    );
    for (final timing in [Trigger.turnStart, Trigger.refill]) {
      expect(
        errors(7, Ability(timing, [draw], lifetime: Lifetime.turn)),
        contains('trigger.invalid'),
      );
      for (final duration in [Lifetime.next, Lifetime.ongoing]) {
        expect(errors(7, Ability(timing, [draw], lifetime: duration)), isEmpty);
      }
    }
    expect(
      errors(7, Ability(Trigger.turnEnd, [draw], lifetime: Lifetime.turn)),
      isEmpty,
    );
    for (final recipient in const [
      Selector(Target.allAllies, takeFrom: Formula(Metric.units, divisor: 0)),
      Selector(Target.all, skip: -1),
      Selector(Target.manual, union: true),
      Selector(Target.all, maxAttack: -3),
      Selector(Target.all, kind: CardKind.counter),
    ]) {
      expect(
        errors(
          7,
          Ability(
            Trigger.death,
            [draw],
            lifetime: Lifetime.granted,
            bearer: recipient,
          ),
        ),
        contains('program.lifetime'),
      );
    }
    expect(
      errors(
        7,
        Ability(
          Trigger.death,
          [draw],
          lifetime: Lifetime.granted,
          bearer: const Selector(Target.previous),
        ),
      ),
      contains('program.context'),
    );
    for (final target in [Target.randomEnemy, Target.randomAlly, Target.self]) {
      expect(
        errors(
          1,
          Ability(Trigger.deploy, [
            Effect(EffectType.damage, selector: Selector(target, skip: 1)),
          ]),
        ),
        contains('program.context'),
      );
    }
    for (final formula in [
      const Formula(Metric.units, divisor: 0),
      const Formula(Metric.units, factor: 0),
      const Formula(Metric.attackSum, cap: -2),
      const Formula(Metric.turn, side: Allegiance.enemy),
      const Formula(Metric.marks, key: ''),
    ]) {
      expect(
        errors(
          1,
          Ability(Trigger.deploy, [
            Effect(EffectType.draw, amountFrom: formula),
          ]),
        ),
        contains('program.formula'),
      );
    }
    expect(
      errors(
        7,
        Ability(Trigger.deploy, const [
          Effect(EffectType.select, selector: Selector(Target.previous)),
        ]),
      ),
      contains('program.context'),
    );
    expect(
      errors(
        7,
        Ability(Trigger.deploy, const [
          Effect(
            EffectType.select,
            selector: Selector(
              Target.allEnemies,
              where: CardFilter(maxHealth: 2, minHealth: 3),
            ),
          ),
        ]),
      ),
      contains('program.filter'),
    );
  });
}
