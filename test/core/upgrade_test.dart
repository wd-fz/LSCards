import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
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
        (await practice.dispatch(Side.b, const CallReserve())).error,
        'illegal',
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
