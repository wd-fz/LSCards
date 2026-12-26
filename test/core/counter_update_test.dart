import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/friend_vault.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());

  test('23 张旧反制保持费用、稀有度和时机，旧战报仍能复现', () {
    final old = pack.beforeCounters!;
    expect(
      old.rulesHash,
      '78dbcf182f990ad7f2e49247b704690613b5d08df7d012c6af77550b602a6a60',
    );
    final counters = old.rules.cards.values.where(
      (c) => c.kind == CardKind.counter,
    );
    expect(counters, hasLength(23));
    for (final previous in counters) {
      final now = pack.rules[previous.id];
      expect(
        (now.cost, now.rarity, now.faction),
        (previous.cost, previous.rarity, previous.faction),
      );
      expect(
        now.abilities.map((a) => a.trigger),
        previous.abilities.map((a) => a.trigger),
      );
      expect(
        now.toJson(),
        isNot(equals(previous.toJson())),
        reason: previous.id,
      );
      expect(
        pack.description(previous.id),
        isNot(old.description(previous.id)),
        reason: previous.id,
      );
    }
  });

  test('恢复旧对局时保留历史规则与最近公开的牌，完局记录与联机分开', () async {
    final log = MatchLog.decode(
      File('docs/replays/v1.4.0.txt').readAsStringSync(),
    );
    final game = MatchController.resume(pack, log);
    addTearDown(game.close);
    expect(game.pack.rulesHash, pack.beforeCounters!.rulesHash);
    expect(game.recentCards, hasLength(5));
    final store = MemoryStore();
    final vault = BattleVault(store, pack);
    await vault.save(game);
    final saved = (await vault.stats()).recent.single;
    expect(saved.cards, game.recentCards);
    expect(
      saved.replay(pack).historicalPack(log.actions.length)!.rulesHash,
      log.rulesHash,
    );
    final friends = FriendVault(store, pack);
    expect((await friends.stats()).recent, isEmpty);
    await store.put(
      'friends.v1.${log.rulesHash}.results',
      jsonEncode({
        'wins': 1,
        'losses': 0,
        'recent': [
          {
            'seat': 'b',
            'winner': 'b',
            'local': false,
            'turns': 26,
            'code': log.code,
          },
        ],
      }),
    );
    expect((await friends.stats()).recent.single.cards, isEmpty);
    expect((await friends.stats()).wins, 1);
    expect((await vault.stats()).recent.single.cards, game.recentCards);
  });

  Transition intercept(KPack edition, {int health = 20}) {
    final game = GameEngine(edition.rules);
    final battle = MatchState(
      phase: Phase.battle,
      turn: 5,
      nextUid: 4,
      rng: 8,
      a: Commander(
        faction: 'tide',
        credits: 5,
        capacity: 5,
        hand: ['tide.salvo'],
      ),
      b: Commander(
        faction: 'ridge',
        credits: 3,
        capacity: 5,
        secrets: ['ridge.jam'],
      ),
      pieces: [
        unit(1, Side.a, 'tide.hq', 0, game: game).copyWith(health: health),
        unit(2, Side.b, 'ridge.hq', 0, game: game),
        unit(3, Side.b, 'ridge.guard', 1, game: game),
      ],
    );
    return act(battle, const Play(0, target: 3), game: game);
  }

  test('被反制的指令先亮牌一次，拦截伤害生效且指令未执行', () {
    final result = intercept(pack);
    final shown = result.events.where(
      (e) => [EventType.order, EventType.reveal].contains(e.type),
    );
    expect(shown.map((e) => e.cardId), ['tide.salvo', 'ridge.jam']);
    expect(
      result.events.map((e) => e.type),
      containsAllInOrder([
        EventType.order,
        EventType.reveal,
        EventType.damage,
        EventType.cancel,
      ]),
    );
    expect(result.state.piece(1)!.health, 18);
    expect(result.state.piece(2)!.health, 20);
    expect(result.state.a.credits, 3);
    expect(result.state.b.secrets, isEmpty);
    expect(
      intercept(pack.beforeCounters!).state.piece(1)!.health,
      greaterThan(18),
    );
    final lethal = intercept(pack, health: 2);
    expect(lethal.events.last.type, EventType.victory);
    expect(lethal.state.winner, Side.b);
  });

  test('拒绝不存在的阵营图标和非 PNG 数据', () {
    expect(
      () => pack.withFactionIcon('missing', null),
      throwsA(ModIssue.missing),
    );
    expect(
      () => pack.withFactionIcon('tide', Uint8List(70)),
      throwsFormatException,
    );
    expect(
      () => pack.change({'assets/insignia/other.png': Uint8List(70)}),
      throwsFormatException,
    );
  });
}
