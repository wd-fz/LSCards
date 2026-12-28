import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

import '../../tool/bundled_pack.dart';

void main() {
  final pack = expandedCatalog();
  test('1.13.0 的 PK36 回放保留旧手牌，续局后不再产生 0/1 复制', () async {
    final old = MatchLog.decode(
      File('docs/replays/v1.13.0.txt').readAsStringSync(),
    );
    final replay = ReplayTimeline.verify(pack, old);
    expect(replay.winner, Side.b);
    // Resume immediately before resignation using the original state hash.
    final pending = MatchLog.fromJson({
      ...(old.toJson()..remove('pk36Through')),
      'actions': old.actions
          .take(old.actions.length - 1)
          .map((a) => a.toJson())
          .toList(),
      'finalHash': old.actions.last.beforeHash,
    });
    final game = MatchController.resume(pack, pending);
    addTearDown(game.close);
    final hand = game.view(Side.a).hand;
    final slot = hand.indexWhere((id) => RuleBook.printId(id) == 'china.pk36');
    final copy = pack.rules[hand[slot]];
    expect([copy.attack, copy.health], [0, 1]);
    // The same moves in a new match must stop after the 0/2 copy dies.
    final fresh = MatchController.start(pack, old.setup);
    addTearDown(fresh.close);
    for (final step in pending.actions) {
      final applied = await fresh.dispatch(step.playerId, step.action);
      expect(applied.accepted, isTrue);
    }
    expect(fresh.view(Side.a).hand, hand.toList()..removeAt(slot));
    final current = MatchLog.decode(fresh.log.code);
    expect(current.pk36Through, 0);
    expect(ReplayTimeline.verify(pack, current).winner, isNull);

    final next = await game.dispatch(Side.a, Play(slot, slot: 1));
    expect(next.accepted, isTrue);
    expect(game.view(Side.a).hand, hand.toList()..removeAt(slot));
    final saved = MatchLog.decode(game.log.code);
    expect(saved.pk36Through, pending.actions.length);
    final again = MatchController.resume(pack, saved);
    addTearDown(again.close);
    expect(again.stateHash, game.stateHash);
    expect(
      () => MatchLog.fromJson({
        ...saved.toJson(),
        'pk36Through': saved.actions.length + 1,
      }),
      throwsFormatException,
    );
  });

  test('1.4 回放可从受伤、隐蔽、易主等节点接手，不改变状态与视野', () async {
    final saved = MatchLog.decode(
      File('docs/replays/v1.4.0.txt').readAsStringSync(),
    );
    final replay = ReplayTimeline.verify(pack, saved);
    expect(replay.length, 105);
    expect(replay.winner, Side.b);
    expect(replay.view(3, Side.a).opponent.revealed, hasLength(2));
    expect(replay.view(8, Side.b).me.morale, 1);
    expect(replay.view(6, Side.a).piece(3)!.health, 4);
    for (final side in Side.values) {
      for (var step = 12; step <= 15; step++) {
        final guard = replay.view(step, side).piece(3)!;
        expect((guard.health, guard.maxHealth, guard.suppressed), (1, 4, true));
      }
      expect(replay.view(16, side).piece(3), isNull);
    }
    expect(replay.view(14, Side.b).piece(5)!.masked, isTrue);
    expect(replay.view(14, Side.a).piece(5)!.cardId, 'tide.wade');
    expect(replay.view(18, Side.b).piece(5)!.cardId, 'tide.wade');
    expect(replay.view(21, Side.b).front, Side.a);
    final capture = replay.view(22, Side.b);
    expect(capture.front, Side.b);
    expect(capture.piece(5)!.origin, Side.a);
    expect(capture.piece(5)!.owner, Side.b);
    for (final frame in [3, 8, 12, 14, 15, 16, 18, 21, 22]) {
      final fork = replay.rehearse(pack, frame);
      addTearDown(fork.close);
      final next = saved.actions[frame];
      expect(fork.stateHash, next.beforeHash, reason: '第 $frame 步接手');
      expect(
        (await fork.dispatch(next.playerId, next.action)).accepted,
        isTrue,
      );
      expect(fork.stateHash, saved.actions[frame + 1].beforeHash);
    }
  });
  test('1.3.1 受伤存档跨版本续局、卡组导入和逐帧复核', () async {
    final saved = MatchLog.decode(
      File('docs/replays/v1.3.1.txt').readAsStringSync(),
    );
    final prior = pack.beforeSignals!;
    expect(saved.rulesHash, prior.rulesHash);
    expect(saved.rulesRevision, 4);
    expect(
      Deck.fromCode(saved.setup.a.code, pack.rules).cards,
      saved.setup.a.cards,
    );
    final replay = ReplayTimeline.verify(pack, saved);
    expect(replay.view(5, Side.b).piece(3)!.health, 4);
    for (final step in [9, 10, 11]) {
      for (final side in Side.values) {
        final u = replay.view(step, side).piece(3)!;
        expect((u.health, u.maxHealth, u.suppressed), (1, 4, true));
      }
    }
    expect(replay.view(12, Side.a).piece(3), isNull);
    final checkpoint = MatchLog(
      setup: saved.setup,
      rulesHash: prior.rulesHash,
      actions: saved.actions.take(9),
      finalHash: saved.actions[9].beforeHash,
    );
    final store = MemoryStore();
    final key = 'matches.v2.${prior.rulesHash}.active';
    await store.put(key, checkpoint.code);
    final vault = BattleVault(store, pack);
    final game = MatchController.resume(pack, (await vault.pending())!);
    addTearDown(game.close);
    expect(game.view(Side.a).piece(3)!.health, 1);
    expect(game.log.rulesHash, pack.rulesHash);
    await vault.save(game);
    expect((await vault.pending())!.rulesHash, pack.rulesHash);
    for (final step in saved.actions.skip(9)) {
      expect(game.stateHash, step.beforeHash);
      expect(
        (await game.dispatch(step.playerId, step.action)).accepted,
        isTrue,
      );
    }
    expect(game.stateHash, saved.finalHash);
    await vault.save(game);
    expect(await vault.hasPending(), isFalse);
    expect(await store.get(key), checkpoint.code);
    final finished = (await vault.stats()).recent.single.replay(pack);
    expect(finished.view(12, Side.a).piece(3), isNull);
    expect(finished.winner, replay.winner);
  });
  test('1.3 的训练成绩记录仍可读取，新内容不能借用旧存档', () async {
    final store = MemoryStore();
    final earlier = await TrainingLesson.load(pack.beforeSignals!, store);
    expect(earlier, hasLength(20));
    final old = earlier.first;
    final drill = old.start();
    addTearDown(drill.close);
    for (final move in [
      const Play(0, slot: 0),
      const Advance(4, 0),
      const Attack(4, 2),
    ]) {
      expect((await drill.submit(move)).accepted, isTrue);
    }
    final lessons = await TrainingLesson.load(pack, store);
    expect(
      await TrainingLesson.load(pack.beforeConvert!, store),
      hasLength(25),
    );
    expect(lessons, hasLength(31));
    expect(lessons.first.best, 3);
    expect(lessons.skip(20).every((l) => l.best == null), isTrue);
    final changed = pack.change({
      'rules/cards.json': jsonBytes([
        for (final c in pack.rules.cards.values)
          (c.id == 'tide.listener' ? c.copyWith(cost: 3) : c).toJson(),
      ]),
    });
    expect(changed.beforeSignals, isNull);
    expect(changed.historicPacks, isEmpty);
    final damaged = pack.change({
      'assets/signals.json': jsonBytes({
        'added': ['invalid'],
      }),
    });
    expect(damaged.beforeSignals, isNull);
    expect(damaged.rulesHash, pack.rulesHash);
  });
  // 1.1.1 固定种子 12345。第六步为乙方调用预备补给，余额恰为 2/1。
  final raw = File('test/support/reserve_v2.json').readAsStringSync();
  final old = MatchLog.decode(raw);
  final key = 'matches.v2.${old.rulesHash}';
  test(
    'old frames remain verifiable, continuation uses the current cap',
    () async {
      expect(pack.previousEdition!.rulesHash, old.rulesHash);
      expect(old.rulesRevision, 2);
      final replay = ReplayTimeline.verify(pack, old);
      expect(replay.view(6, Side.b).me.credits, 2);
      expect(replay.view(6, Side.b).me.capacity, 1);
      expect(replay.historical(6), isTrue);
      expect(
        replay.view(6, Side.b).legal.whereType<Play>().any((a) => a.index == 1),
        isTrue,
      );
      final store = MemoryStore();
      await store.put('$key.active', raw);
      await store.put(
        key,
        canonicalJson({'wins': 3, 'losses': 5, 'hotseat': 2, 'recent': []}),
      );
      final vault = BattleVault(store, pack);
      expect(await vault.hasPending(), isTrue);
      final game = MatchController.resume(pack, (await vault.pending())!);
      addTearDown(game.close);
      expect(game.view(Side.b).me.credits, 1);
      expect(game.view(Side.a).opponent.credits, 1);
      expect(
        (await game.dispatch(Side.b, const Play(1, slot: 0))).error,
        'illegal',
      );
      expect(game.revision, 6);
      await vault.save(game);
      final saved = (await vault.pending())!;
      expect(saved.rulesRevision, battleRulesRevision);
      expect(saved.legacy, (count: 6, hash: old.rulesHash));
      final again = MatchController.resume(pack, MatchLog.decode(saved.code));
      addTearDown(again.close);
      expect(again.stateHash, game.stateHash);
      expect((await again.dispatch(Side.b, const EndTurn())).accepted, isTrue);
      expect((await again.dispatch(Side.a, const Resign())).accepted, isTrue);
      await vault.save(again);
      expect(await vault.hasPending(), isFalse);
      expect(await vault.pending(), isNull);
      expect(await store.get('$key.active'), raw);
      final history = await vault.stats();
      expect((history.wins, history.losses, history.hotseat), (3, 6, 2));
      final finished = history.recent.single.replay(pack);
      expect(finished.view(6, Side.b).me.credits, 1);
      expect(finished.historical(5), isTrue);
      expect(finished.historical(6), isFalse);
      final practice = finished.rehearse(pack, 5);
      addTearDown(practice.close);
      expect(
        (await practice.dispatch(Side.b, const CallReserve())).accepted,
        isTrue,
      );
      expect(ReplayTimeline.verify(pack, old).view(6, Side.b).me.credits, 2);
    },
  );

  test(
    'old content, checkpoints and transition boundary are checked',
    () async {
      final changed = pack.change({
        'rules/cards.json': jsonBytes([
          for (final c in pack.rules.cards.values)
            (c.id == 'pine.airlift' ? c.copyWith(cost: 4) : c).toJson(),
        ]),
      });
      expect(changed.previousEdition, isNull);
      expect(() => ReplayTimeline.verify(changed, old), throwsFormatException);
      expect(
        () => MatchLog.fromJson({...old.toJson(), 'rulesRevision': 404}),
        throwsFormatException,
      );
      final restored = MatchController.resume(pack, old);
      addTearDown(restored.close);
      for (final count in [-1, 5, 7]) {
        final forged = MatchLog.fromJson({
          ...restored.log.toJson(),
          'legacy': {'count': count, 'hash': old.rulesHash},
        });
        expect(
          () => ReplayTimeline.verify(pack, forged),
          throwsFormatException,
        );
      }
      final store = MemoryStore();
      await store.put('$key.active', raw);
      await BattleVault(store, pack).discardPending();
      expect(await BattleVault(store, pack).hasPending(), isFalse);
      expect(
        await BattleVault(store, pack.previousEdition!).hasPending(),
        isTrue,
      );
      expect(await BattleVault(store, changed).hasPending(), isFalse);
    },
  );

  test(
    'unchanged training positions keep their best scores across updates',
    () async {
      final store = MemoryStore();
      final first = (await TrainingLesson.load(
        pack.previousEdition!,
        store,
      )).first;
      final game = first.start();
      addTearDown(game.close);
      for (final action in [
        const Play(0, slot: 0),
        const Advance(4, 0),
        const Attack(4, 2),
      ]) {
        expect((await game.submit(action)).accepted, isTrue);
      }
      expect(first.best, 3);
      final current = await TrainingLesson.load(pack, store);
      expect(current.first.best, 3);
    },
  );
}
