import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';
import 'package:lscards/state/sandbox.dart';

import '../../tool/bundled_pack.dart';
import '../../tool/test_archives.dart' show testArchive;

void main() {
  final pack = expandedCatalog();
  final rules = pack.rules;
  final game = GameEngine(rules);
  const a = Side.a, b = Side.b;
  const end = EndTurn();
  Piece unit(
    String name, {
    int uid = 3,
    Side side = a,
    int slot = 1,
    bool front = false,
  }) => Piece.deploy(
    uid,
    side,
    rules['china.$name'],
    slot,
    fresh: false,
  ).copyWith(lane: front ? Lane.front : Lane.support);
  MatchState battle(
    List<String> hand, {
    List<Piece> pieces = const [],
    List<String> secrets = const [],
    List<String> enemy = const [],
    List<String> deck = const ['northeast', 'militia', 'tai', 'tigers'],
    int turn = 5,
  }) {
    List<String> ids(List<String> c) => [for (final id in c) 'china.$id'];
    return MatchState(
      a: Commander(
        faction: 'china',
        capacity: 10,
        credits: 24,
        formation: ['china'],
        hand: ids(hand),
        deck: ids(deck),
      ),
      b: Commander(
        faction: 'china',
        capacity: 6,
        credits: 6,
        hand: ids(enemy),
        deck: ids(['tai', 'kid', 'militia']),
        secrets: ids(secrets),
      ),
      phase: Phase.battle,
      turn: turn,
      rng: 1337,
      nextUid: 10,
      pieces: [
        unit('hq', uid: 1, slot: 0),
        unit('hq', uid: 2, slot: 0, side: b),
        ...pieces,
      ],
    );
  }

  MatchState move(MatchState s, GameAction action) {
    final result = game.apply(s, s.active, action);
    expect(
      result.accepted,
      isTrue,
      reason: '${action.toJson()} ${result.events.lastOrNull?.code}',
    );
    final restored = MatchState.fromJson(
      asJson(readJson(jsonBytes(result.state.toJson()))),
    );
    expect(restored.hash, result.state.hash);
    final replay = game.apply(
      s,
      s.active,
      GameAction.fromJson(action.toJson()),
    );
    expect(replay.state.hash, restored.hash);
    return result.state;
  }

  test('143 个位置逐项核对原稿，只有卡秋莎补了攻击力', () {
    final source = asJson(
      readJson(
        testArchive('mods/deepshawn/manuscript-review.json').readAsBytesSync(),
      ),
    );
    final mapping = asJson(
      asJson(readJson(pack.files['assets/manuscript.json']!))['positions'],
    );
    final names = <String>{};
    final counts = <CardKind, int>{};
    for (final item in source['cards'] as List) {
      final row = asJson(item);
      final id = mapping[row['position']] as String;
      final c = rules[id];
      expect(c.faction, 'china');
      expect(
        pack.name(id),
        c.kind == CardKind.headquarters ? '南京' : row['name'],
      );
      expect(pack.description(id), isNot(contains('〔?〕')));
      expect(c.cost, row['cost'] ?? 0);
      expect(c.health, row['health'] ?? 0);
      expect(c.operation, row['operation'] ?? 0);
      expect(c.attack, row['attack'] ?? (id == 'china.katyusha' ? 2 : 0));
      expect(c.kind.isUnit ? 'unit' : c.kind.name, row['kind']);
      if (names.add(id)) counts[c.kind] = (counts[c.kind] ?? 0) + 1;
    }
    expect(source['cards'], hasLength(143));
    expect(names, hasLength(139));
    expect(counts[CardKind.order], 83);
    expect(counts[CardKind.counter], 6);
    expect(names.where((id) => rules[id].kind.isUnit), hasLength(49));
    expect(names.where((id) => rules[id].collectible), hasLength(130));
    expect(
      presets(pack, strict: true).where((d) => d.faction == 'china'),
      hasLength(3),
    );
    expect(
      rules.cards.values.map((c) => c.maneuver).whereType<Maneuver>().toSet(),
      Maneuver.values.toSet()..remove(Maneuver.sabre),
    );
  });

  test('长江防线按顺序把五名民兵送上前线。先自伤，后四名加防', () {
    final s = move(battle(['yangtze']), const Play(0));
    expect(s.piece(1)!.health, 15);
    final line = s.pieces.where((p) => p.lane == Lane.front);
    expect(line.map((p) => p.health), [1, 3, 3, 3, 3]);
    expect(line.map((p) => p.attack), everyElement(2));
    expect(line.map((p) => p.slot), [0, 1, 2, 3, 4]);
  });

  test('重复触发按当前友军重算，苏南游击队每回合只触发一次', () {
    final board = battle(
      ['cheer'],
      pieces: [unit('sunan'), unit('sunan', uid: 4, slot: 2)],
    );
    final s = move(move(board, const Play(0)), end);
    expect(s.piece(3)!.health, 10);
    expect(s.piece(4)!.health, 10);
    final lone = move(
      battle(['cheer'], pieces: [unit('northeast')]),
      const Play(0),
    );
    expect(lone.piece(3)!.health, 1);
  });

  test('三阶段研发只接受本轮的候选项，零费奖励可打出', () {
    var s = battle(['research']);
    expect(
      game.apply(s, a, const Play(0, option: 'china.sunset')).accepted,
      isFalse,
    );
    for (final name in ['expanded', 'advanced', 'sunset']) {
      s = move(s, Play(0, option: 'china.$name'));
      expect(s.a.hand, ['china.$name']);
    }
    expect(s.a.credits, 6);
    s = move(s, const Play(0, target: 2));
    expect(s.piece(2)!.health, 8);
  });

  test('中国速度仅消耗首张指令折扣，研发少付两点', () {
    var s = move(battle(['speed', 'research', 'hanyang']), const Play(0));
    s = move(move(s, end), end);
    int cost(int i) => rules[game.view(s, a).hand[i]].cost;
    expect([cost(0), cost(1)], [1, 1]);
    s = move(s, const Play(0, option: 'china.tunnel'));
    expect(s.a.credits, 10);
    expect(cost(0), 2);
  });

  test('牌库强化、抽取和衍生复制不污染其他同名牌', () {
    final s = move(battle(['nation', 'northeast']), const Play(0));
    final next = rules[s.a.deck.first];
    expect([next.cost, next.attack, next.health], [1, 4, 2]);
    expect(rules[s.a.hand.single].attack, 3);
    expect(pack.name(next.id), '东北抗联');
    expect(pack.description(next.id), isNot(contains('收缴')));
    expect(RuleBook.fromJson(rules.toJson())[next.id].toJson(), next.toJson());
    final ally = move(
      battle(['chennault']),
      const Play(0, option: 'china.b29'),
    );
    expect(rules[ally.a.hand.single].resistance, 1);
    expect(rules['china.b29'].resistance, 0);
  });

  test('六张反制在各自窗口触发，触发前对手看不到挂起信息', () {
    final cases = {
      'alliance': const Play(0, target: 2),
      'tooth': const Play(0, target: 2),
      'blue': const Attack(3, 2),
      'quiet': const Play(0, target: 2),
      'zhou': const Advance(3, 0),
      'parity': const Play(1),
    };
    for (final entry in cases.entries) {
      final s = battle(
        ['steel', 'hanyang'],
        secrets: [entry.key],
        pieces: [unit('howitzer')],
      );
      expect(game.view(s, a).opponent.secretCount, 0);
      final result = game.apply(s, a, entry.value);
      expect(
        result.events.where((e) => e.type == EventType.reveal).single.cardId,
        'china.${entry.key}',
      );
      final next = move(s, entry.value);
      expect(next.b.secrets, isEmpty);
      expect(next.b.discard, contains('china.${entry.key}'));
      switch (entry.key) {
        case 'alliance':
          expect([next.piece(1)!.health, next.piece(2)!.health], [4, 12]);
        case 'tooth':
          expect([next.piece(1)!.health, next.piece(2)!.health], [12, 20]);
        case 'blue':
          expect(next.piece(3), isNull);
          expect(next.piece(1)!.health, 17);
        case 'quiet':
          expect(next.piece(2)!.health, 20);
        case 'zhou':
          expect(next.piece(10)!.cardId, 'china.intelligence');
        case 'parity':
          expect(next.b.capacity, next.a.capacity);
      }
    }
  });

  test('攻防、行动费和标记可跨动作保存，回合结束后恢复临时行动费', () {
    final initial = battle(['hundred'], pieces: [unit('army50')]);
    var s = move(initial, const Play(0));
    expect(rules[s.piece(3)!.cardId].operation, 0);
    expect(s.piece(3)!.has(Trait.blitz), isTrue);
    s = move(s, end);
    expect(rules[s.piece(3)!.cardId].operation, 1);
    expect(s.piece(3)!.has(Trait.blitz), isFalse);
    expect(s.piece(3)!.attack, 7);
  });

  test('PK36 CN 亡计从 2/4 减为 0/2，再次阵亡不再回手', () {
    var s = battle(['pk36', 'fireOnMe', 'fireOnMe']);
    s = move(s, const Play(0, slot: 1));
    expect(s.piece(10)!.health, 3); // 单独部署的抵抗自伤不计入复制。
    s = move(s, const Play(0));
    final copyId = s.a.hand.singleWhere(
      (id) => RuleBook.printId(id) == 'china.pk36',
    );
    final copy = RuleBook.fromJson(rules.toJson())[copyId];
    expect([copy.attack, copy.health, copy.resistance], [0, 2, 1]);
    s = move(s, Play(s.a.hand.indexOf(copyId), slot: 1));
    expect(s.piece(11)!.health, 1);
    s = move(s, const Play(0));
    expect(s.a.hand, ['china.northeast', 'china.militia']);
    expect(s.a.count('casualties'), 2);
  });

  test('PK36 CN 强化过的复制逐次扣 2 攻 2 防，剩 1 防仍然回手', () {
    final buffed = rules.variant(rules['china.pk36'], attack: 5, health: 5);
    var s = battle(
      ['fireOnMe', 'fireOnMe'],
      pieces: [Piece.deploy(3, a, buffed, 1)],
    );
    s = move(s, const Play(0));
    final first = rules[s.a.hand[1]];
    expect([first.attack, first.health], [3, 3]);
    s = move(s, const Play(1, slot: 1));
    s = move(s, const Play(0));
    final second = rules[s.a.hand[1]];
    expect([second.attack, second.health], [1, 1]);
    expect(rules['china.pk36'].health, 4);
  });

  test('PK36 CN 的旧 0/1 复制因抵抗阵亡时不会再获得一张', () {
    final old = rules.variant(rules['china.pk36'], attack: 0, health: 1);
    final s = battle([]);
    final result = game.apply(
      s.copyWith(a: s.a.copyWith(hand: [old.id])),
      a,
      const Play(0, slot: 1),
    );
    expect(result.accepted, isTrue);
    expect(result.state.piece(10), isNull);
    expect(result.state.a.hand, isEmpty);
    expect(result.events.map((e) => e.type), isNot(contains(EventType.draw)));
  });

  test('第511师连续亡计逐级减费减攻防，防御不足时停止', () {
    var s = battle(['fireOnMe', 'fireOnMe'], pieces: [unit('division511')]);
    s = move(s, const Play(0));
    expect(
      [
        s.piece(10)!.attack,
        s.piece(10)!.health,
        rules[s.piece(10)!.cardId].cost,
      ],
      [5, 3, 4],
    );
    s = move(s, const Play(0));
    expect(
      [
        s.piece(11)!.attack,
        s.piece(11)!.health,
        rules[s.piece(11)!.cardId].cost,
      ],
      [3, 1, 2],
    );
    expect(s.a.count('casualties'), 2);
  });

  test('抗战到底跳过两个敌方回合，不重复扣总部伤害', () {
    var s = move(battle(['untilEnd']), const Play(0));
    expect([s.piece(1)!.health, s.piece(2)!.health], [16, 16]);
    s = move(s, end);
    expect(s.active, a);
    s = move(s, end);
    expect(s.active, a);
    s = move(s, end);
    expect(s.active, b);
    expect(s.piece(2)!.health, 16);
  });

  test('反制只在己方手牌亮费，明牌则公开在原位置', () {
    var s = battle(['militia', 'tooth', 'august', 'youth']);
    s = move(s, const Play(1));
    final us = game.view(s, a);
    final them = game.view(s, b);
    expect(us.handOrder.map(us.handCard), [
      'china.militia',
      'china.tooth',
      'china.august',
      'china.youth',
    ]);
    expect(them.opponent.secretCount, 0);
    expect(them.opponent.handCount, 4);
    expect(them.opponent.credits, 24);
    expect(them.opponent.revealed, {2: 'china.august', 3: 'china.youth'});
  });

  test('伪军抽到立刻部署，清空手牌的效果不得弃掉伪军', () {
    final opening = battle(
      ['volunteer', 'martyr', 'puppet'],
      deck: ['puppet', 'northeast', 'hanyang'],
    );
    var s = move(opening, const Play(0));
    expect(s.piece(10)!.cardId, 'china.puppet');
    expect(s.a.hand, [
      'china.martyr',
      'china.puppet',
      'china.northeast',
      'china.hanyang',
    ]);
    s = move(s, const Play(0));
    expect(s.a.hand, ['china.puppet']);
    expect(s.piece(1)!.health, 25);
    expect(s.a.capacity, 4);
  });

  test('抑制解除抵抗，九·一八使友军免受抑制', () {
    var s = move(
      battle(
        ['incident', 'hero'],
        pieces: [unit('northeast'), unit('tai', uid: 4, slot: 2)],
      ),
      const Play(0),
    );
    s = move(s, const Play(0, slot: 3, target: 3));
    expect(s.piece(3)!.resistance, 1);
    expect(s.piece(3)!.has(Trait.mobilize), isTrue);
    expect(s.piece(3)!.suppressed, isFalse);
    final unprotected = move(
      battle(['hero'], pieces: [unit('northeast')]),
      const Play(0, slot: 0, target: 3),
    );
    expect(unprotected.piece(3)!.resistance, 0);
  });

  test('5 回合额外检索，武装教导队四名抵抗友军齐聚后进场', () {
    var s = battle([], turn: 7, deck: ['militia', 'nation', 'tai']);
    s = move(move(s, end), end);
    expect(s.a.hand, ['china.nation', 'china.militia']);
    s = battle(
      ['armed', 'northeast'],
      pieces: [
        unit('militia', front: true, slot: 0),
        unit('tai', uid: 4, slot: 1),
        unit('sunan', uid: 5, slot: 2),
      ],
    );
    s = move(s, const Play(1, slot: 3));
    expect(s.a.hand, isEmpty);
    expect(s.piece(11)!.cardId, 'china.armed');
    expect(s.piece(11)!.lane, Lane.support);
  });

  test('工坊沙盒保留研发、召唤和亡计依赖，控制候选仅取本地规则', () async {
    for (final id in ['research', 'tigers', 'base', 'international', 'wave']) {
      final trial = sandbox(pack, 'china.$id', pack);
      expect(
        trial.pack.rules.cards.keys,
        containsAll(rules['china.$id'].maneuver!.dependencies),
      );
      expect(
        trial.session.view!.legal.whereType<Play>().where((p) => p.index == 0),
        isNotEmpty,
      );
      await trial.session.close();
    }
  });
}
