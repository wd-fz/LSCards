import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final game = GameEngine(pack.rules);

  Piece troop(
    int uid,
    String id,
    int slot, {
    Side side = Side.a,
    bool front = false,
  }) => unit(uid, side, id, slot, front: front, game: game);
  MatchState battle(
    List<String> hand,
    List<Piece> pieces, {
    int cp = 12,
    List<String> enemyHand = const [],
    List<String> secrets = const [],
  }) => MatchState(
    turn: 9,
    phase: Phase.battle,
    rng: 25,
    nextUid: 20,
    a: Commander(
      faction: 'ridge',
      credits: cp,
      capacity: cp,
      hand: hand,
      deck: List.filled(9, 'ridge.guard'),
    ),
    b: Commander(
      faction: 'tide',
      credits: 0,
      capacity: 4,
      hand: enemyHand,
      secrets: secrets,
      deck: List.filled(9, 'tide.scout'),
    ),
    pieces: [
      troop(1, 'ridge.hq', 0),
      troop(2, 'tide.hq', 0, side: Side.b),
      ...pieces,
    ],
  );
  Transition go(MatchState s, GameAction a) => act(s, a, game: game);
  (int, int) stats(MatchState s, int uid) =>
      (s.piece(uid)!.attack, s.piece(uid)!.health);

  test('山地预备兵依次入场，两条战线均计数，敌军不计数', () {
    final s = battle(
      ['ridge.drop', 'ridge.howitzer'],
      [
        troop(3, 'ridge.captain', 1),
        troop(4, 'ridge.relay', 0, front: true),
        troop(5, 'pine.guide', 1, side: Side.b),
      ],
    );
    final first = go(s, const Play(0));
    expect(stats(first.state, 20), (4, 3));
    expect(stats(first.state, 21), (5, 4));
    final deltas = first.events.where((e) => e.code == 'mountain');
    expect(deltas.map((e) => (e.target, e.value, e.defense)), [
      (20, 2, 2),
      (21, 3, 3),
    ]);
    for (final event in deltas) {
      expect(GameEvent.fromJson(event.toJson()).toJson(), event.toJson());
    }
    final before = game.view(first.state, Side.a);
    expect(
      mountainBonus(
        game.rules,
        before.pieces,
        before.side,
        game.rules[before.hand.first],
      ),
      4,
    );
    final second = go(first.state, const Play(0, slot: 1));
    expect(stats(second.state, 22), (7, 8));
    expect(second.state.piece(22)!.maxHealth, 8);
    expect(second.events.singleWhere((e) => e.code == 'mountain').value, 4);
    for (final id in [3, 4, 5]) {
      expect(stats(second.state, id), stats(s, id));
    }
  });

  test('新增山地只支援后续来军，重复授予与已有山地离场均不重算', () {
    var s = battle(
      ['pine.pass', 'pine.pass', 'pine.ranger', 'tide.return'],
      [troop(3, 'ridge.puma', 1), troop(4, 'ridge.relay', 0, front: true)],
    );
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (3, 3));
    expect(s.piece(3)!.has(Trait.mountain), isTrue);
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (4, 4));
    s = go(s, const Play(0, slot: 0)).state;
    expect(stats(s, 20), (3, 4));
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 20), (3, 4));
    expect(
      mountainBonus(game.rules, s.pieces, Side.a, game.rules['pine.ranger']),
      2,
    );
  });

  test('没有同伴的首个山地保持原值，满支援线只加入一个增援', () {
    final first = go(
      battle(
        ['ridge.relay', 'ridge.drop'],
        [troop(3, 'ridge.guard', 1), troop(4, 'ridge.puma', 2)],
      ),
      const Play(0, slot: 1),
    );
    expect(stats(first.state, 20), (1, 2));
    expect(first.events.where((e) => e.code == 'mountain'), isEmpty);
    final reinforcements = go(first.state, const Play(0));
    expect(stats(reinforcements.state, 21), (3, 2));
    expect(reinforcements.state.piece(22), isNull);
    expect(
      reinforcements.events.where((e) => e.type == EventType.deploy),
      hasLength(1),
    );
  });

  test('满防单位叠加部署、亡计与指令的防御，伤害后继续突破旧值', () {
    var s = battle(
      [
        'tide.medic',
        'ember.medic',
        'pine.fire',
        'dune.well',
        'dune.well',
        'dune.well',
      ],
      [troop(3, 'ridge.guard', 1)],
      enemyHand: ['tide.salvo', 'river.splash', 'tide.salvo'],
    );
    final medic = go(s, const Play(0, slot: 2));
    expect(stats(medic.state, 3), (2, 4));
    expect(stats(medic.state, 20), (2, 3));
    expect(medic.state.piece(1)!.health, 22);
    s = go(medic.state, const Play(0, slot: 1)).state;
    s = go(s, const Play(0)).state;
    expect(stats(s, 3), (2, 7));
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (2, 10));
    expect(s.piece(3)!.maxHealth, 10);
    expect(s.piece(1)!.health, 22);
    // 敌方共 5 点，先用两张指令击毁已经有 6 防御的红土医疗站。
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0, target: 21)).state;
    expect(stats(s, 21), (2, 2));
    final death = go(s, const Play(0, target: 21));
    expect(death.state.piece(21), isNull);
    expect(stats(death.state, 3), (2, 12));
    expect(
      death.events
          .where((e) => e.type == EventType.heal && e.target == 3)
          .single
          .value,
      2,
    );
    s = go(death.state, const EndTurn()).state;
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (2, 8));
    expect(s.piece(3)!.maxHealth, 12);
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (2, 11));
    expect(s.piece(3)!.maxHealth, 12);
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (2, 14));
    expect(s.piece(3)!.maxHealth, 14);
  });

  test('抑制保留已有伤势，连续断桥不能反复补回防御', () {
    final start = battle(
      ['ridge.bridge', 'ridge.bridge'],
      [troop(3, 'tide.guard', 1, side: Side.b)],
    );
    final first = go(start, const Play(0, target: 3));
    expect(first.state.piece(3)!.health, 1);
    final second = go(first.state, const Play(0, target: 3));
    expect(second.events.where((e) => e.type == EventType.heal), isEmpty);
    expect(
      second.events.firstWhere((e) => e.type == EventType.damage).value,
      1,
    );
    expect(second.state.piece(3), isNull);
    final wounded = battle(
      ['frost.break'],
      [troop(3, 'tide.guard', 1, side: Side.b).copyWith(health: 1)],
    );
    final survivor = go(wounded, const Play(0, target: 3)).state.piece(3)!;
    expect(
      (survivor.health, survivor.maxHealth, survivor.suppressed),
      (1, 4, true),
    );
    expect(survivor.has(Trait.guard), isFalse);
  });

  test('全部内置单位逐点受伤，首次和重复抑制都不能提高当前防御', () {
    for (final card in pack.rules.cards.values.where((c) => c.kind.isUnit)) {
      final unit = Piece.deploy(3, Side.b, card, 1).gainDefense(3);
      for (var remaining = unit.health; remaining > 0; remaining--) {
        final before = unit.copyWith(health: remaining);
        final after = before.suppress(card);
        final step = '${card.id} 基础 ${card.health} 防，受击后剩 $remaining 防';
        expect(after.health, lessThanOrEqualTo(remaining), reason: step);
        if (remaining < card.health) {
          expect(after.health, remaining, reason: step);
        } else {
          expect(after.health, card.health, reason: step);
        }
        expect(after.maxHealth, card.health, reason: step);
        expect(after.suppress(card).toJson(), after.toJson(), reason: step);
      }
    }
  });

  test('抑制移除加成和亡计，不阻止移动，也不阻止后续增防', () {
    final unit = troop(3, 'pine.guide', 1).boost(4, 4);
    var s = battle(
      ['pine.fire'],
      [unit],
      enemyHand: ['frost.break', 'tide.salvo', 'tide.salvo'],
    );
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0, target: 3)).state;
    expect(stats(s, 3), (2, 2));
    expect(s.piece(3)!.suppressed, isTrue);
    expect(s.piece(3)!.has(Trait.mountain), isFalse);
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0)).state;
    expect(stats(s, 3), (2, 5));
    s = go(s, const Advance(3, 0)).state;
    expect(s.front, Side.a);
    s = go(s, const EndTurn()).state;
    s = go(s, const Play(0, target: 3)).state;
    expect(s.piece(3)!.health, 1);
    final result = go(s, const Play(0, target: 3));
    expect(result.state.piece(3), isNull);
    expect(result.events.where((e) => e.type == EventType.draw), isEmpty);
  });

  test('压制阻止主动行动，保留守护、还击和攻防，到拥有者回合末解除', () {
    final start = battle(
      ['tide.light'],
      [troop(3, 'ridge.kite', 1), troop(4, 'tide.tow', 1, side: Side.b)],
    );
    var s = go(start, const Play(0, slot: 1, target: 4)).state;
    final u = s.piece(4)!;
    expect(u.pinned, isTrue);
    expect(u.has(Trait.guard), isTrue);
    expect(u.suppressed, isFalse);
    expect(Piece.fromJson(u.toJson()).pinnedUntil, 10);
    expect(game.apply(s, Side.a, const Attack(3, 2)).accepted, isFalse);
    s = go(s, const Attack(3, 4)).state;
    expect(s.piece(3), isNull);
    expect(s.piece(4)!.health, 2);
    s = go(s, const EndTurn()).state;
    expect(s.piece(4)!.pinned, isTrue);
    expect(game.apply(s, Side.b, const Advance(4, 0)).accepted, isFalse);
    final resume = go(s, const EndTurn());
    expect(
      resume.events.any((e) => e.type == EventType.pin && e.value == 0),
      isTrue,
    );
    s = go(resume.state, const EndTurn()).state;
    expect(s.piece(4)!.pinned, isFalse);
    expect(go(s, const Advance(4, 0)).state.front, Side.b);
  });

  test('反制压制奋战单位，会阻断它本回合的第二次开火和下回合行动', () {
    final s = battle(
      [],
      [troop(3, 'ridge.kite', 1)],
      secrets: ['dusk.silence'],
    );
    final stop = go(s, const Attack(3, 2));
    expect(stop.events.any((e) => e.type == EventType.cancel), isTrue);
    expect(stop.state.piece(2)!.health, 20);
    expect(stop.state.piece(3)!.attacks, 1);
    expect(stop.state.piece(3)!.pinnedUntil, s.turn + 2);
    expect(stop.state.a.credits, s.a.credits - 1);
    expect(
      game.apply(stop.state, Side.a, const Attack(3, 2)).accepted,
      isFalse,
    );
    var next = go(go(stop.state, const EndTurn()).state, const EndTurn()).state;
    expect(next.piece(3)!.attacks, 0);
    expect(game.apply(next, Side.a, const Attack(3, 2)).accepted, isFalse);
    next = go(next, const EndTurn()).state;
    expect(next.piece(3)!.pinned, isFalse);
    expect(next.piece(3)!.has(Trait.doubleStrike), isTrue);
  });

  test('撤退保留场上单位身份和增益，退回手牌不触发亡计', () {
    final s = battle(
      ['tide.buoy', 'tide.buoy'],
      [
        troop(3, 'pine.guide', 0, front: true, side: Side.b).boost(4, 4),
        troop(4, 'pine.ranger', 1, side: Side.b),
      ],
    );
    final back = go(s, const Play(0, target: 3));
    expect(back.state.front, isNull);
    expect(back.state.piece(3)!.slot, 2);
    expect(back.state.piece(3)!.lane, Lane.support);
    expect(stats(back.state, 3), (6, 6));
    expect(back.events.any((e) => e.type == EventType.retreat), isTrue);
    expect(
      back.events.any(
        (e) => e.code == 'mountain' || e.type == EventType.deploy,
      ),
      isFalse,
    );
    final recall = go(back.state, const Play(0, target: 3));
    expect(recall.state.piece(3), isNull);
    expect(recall.state.b.hand, ['pine.guide']);
    expect(
      recall.events.any(
        (e) => e.type == EventType.death || e.type == EventType.draw,
      ),
      isFalse,
    );
    expect(recall.state.b.discard, isEmpty);
  });

  test('支援线满时直接回手，手牌已满则弃置，空出的前线位置自动补齐', () {
    for (final full in [true, false]) {
      final s = battle(
        ['tide.buoy'],
        [
          troop(3, 'pine.guide', 0, side: Side.b, front: true),
          troop(4, 'ridge.guard', 1, side: Side.b, front: true),
          for (var i = 1; i < 5; i++)
            troop(i + 4, 'tide.scout', i, side: Side.b),
        ],
        enemyHand: full ? List.filled(handLimit, 'tide.tern') : [],
      );
      final result = go(s, const Play(0, target: 3));
      expect(result.state.front, Side.b);
      expect(result.state.piece(4)!.slot, 0);
      expect(result.state.piece(3), isNull);
      expect(result.state.b.handSize, full ? handLimit : 1);
      expect(result.state.b.discard, full ? ['pine.guide'] : isEmpty);
      expect(result.events.any((e) => e.type == EventType.overdraw), full);
    }
  });

  test('前线、战斗机和守护无法获得烟幕，同一张牌的防御仍正确生效', () {
    final before = battle(
      ['tide.smoke', 'tide.smoke', 'tide.smoke', 'tide.smoke', 'pine.fence'],
      [
        troop(3, 'ridge.kite', 1),
        troop(4, 'ridge.guard', 2),
        troop(5, 'ridge.puma', 0, front: true),
        troop(6, 'pine.guide', 3),
      ],
    );
    var s = before;
    for (final uid in [3, 4, 5, 6]) {
      final t = go(s, Play(0, target: uid));
      s = t.state;
      expect(s.piece(uid)!.has(Trait.smoke), uid == 6);
      expect(s.piece(uid)!.health, before.piece(uid)!.health + 1);
      expect(t.events.any((e) => e.code == 'smoke'), uid == 6);
    }
    final guard = go(s, const Play(0, target: 6));
    expect(guard.state.piece(6)!.has(Trait.guard), isTrue);
    expect(guard.state.piece(6)!.has(Trait.smoke), isFalse);
    expect(
      guard.events.where((e) => e.type == EventType.trait).map((e) => e.code),
      ['smoke', 'guard'],
    );
  });
}
