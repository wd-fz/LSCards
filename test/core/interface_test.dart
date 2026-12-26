import 'dart:io';
import 'dart:math';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/drafts.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

import '../training_solutions.dart';

void main() {
  late KPack pack;
  setUpAll(
    () => pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync()),
  );
  Lineup lineup(int seed) => Lineup(
    a: Deck.starter(pack.rules, 'tide', 'A'),
    b: Deck.starter(pack.rules, 'ridge', 'B'),
    seed: seed,
  );

  test(
    'random positions agree with legal for each seat, source and action count',
    () async {
      for (var seed = 1; seed <= 5; seed++) {
        final game = MatchController.start(pack, lineup(seed));
        addTearDown(game.close);
        final random = Random(seed);
        for (var i = 0; i < 100 && game.winner == null; i++) {
          for (final side in Side.values) {
            final v = game.view(side);
            final plays = v.legal.whereType<Play>().map((p) => p.index).toSet();
            final units = {
              ...v.legal.whereType<Attack>().map((a) => a.unit),
              ...v.legal.whereType<Advance>().map((a) => a.unit),
            };
            expect(actionCount(v), plays.length + units.length);
            for (var k = 0; k < v.hand.length; k++) {
              expect(explainCard(v, pack.rules, k) == null, plays.contains(k));
            }
            for (final u in v.pieces) {
              expect(
                explainUnit(v, pack.rules, u.uid) == null,
                units.contains(u.uid),
              );
            }
          }
          final v = game.view(game.active);
          final actions = v.legal.where((a) => a is! Resign).toList();
          final next = actions[random.nextInt(actions.length)];
          expect((await game.dispatch(v.side, next)).accepted, isTrue);
        }
      }
    },
  );

  test('masked targets never give type, stats or trait reasons', () async {
    final lessons = await TrainingLesson.load(pack, MemoryStore());
    final game = lessons.singleWhere((l) => l.id == 'unveil').start();
    addTearDown(game.close);
    final v = game.view!;
    final hidden = v.pieces.firstWhere((u) => u.masked);
    expect(explainUnit(v, pack.rules, hidden.uid)?.code, 'masked');
    expect(explainCard(v, pack.rules, 0, target: hidden.uid), (
      code: 'masked',
      amount: null,
    ));
  });

  test('undo restores the original deterministic lesson without persisting partial progress', () async {
    final lessons = await TrainingLesson.load(pack, MemoryStore());
    final game = lessons.first.start();
    addTearDown(game.close);
    final moves = solutions[lessons.first.id]!;
    for (final move in moves.take(2)) {
      await game.submit(move);
    }
    await game.undoLesson();
    expect(game.view!.revision, 1);
    await game.undoLesson();
    expect(game.view!.revision, 0);
    expect(game.canUndoLesson, isFalse);
    expect(lessons.first.best, isNull);
    for (final move in moves) {
      expect((await game.submit(move)).accepted, isTrue);
    }
    expect(game.solved, isTrue);
  });

  test(
    '24-card drafts survive reopen, queued edits and are isolated by slot',
    () async {
      final store = MemoryStore();
      final main = DeckLibrary(store, pack.id, pack.rules);
      final a = lineup(1).a;
      await main.save(a);
      final partial = a.copyWith(cards: a.cards.take(24));
      final drafts = DraftLibrary(store, pack.id);
      await Future.wait([
        for (var i = 1; i <= 24; i++)
          drafts.put((
            id: 'd',
            deck: a.copyWith(cards: a.cards.take(i)),
            original: a.name,
          )),
      ]);
      final reopened = DraftLibrary(store, pack.id);
      expect((await reopened.load()).single.deck.toJson(), partial.toJson());
      expect((await main.load()).single.cards, hasLength(39));
      expect(
        await DraftLibrary(ModStore(store, 'other'), pack.id).load(),
        isEmpty,
      );
      await reopened.remove('d');
      expect(await drafts.load(), isEmpty);
    },
  );

  test('turn summary follows checkpoint and clears after discard', () async {
    final v = BattleVault(MemoryStore(), pack);
    final game = MatchController.start(pack, lineup(31));
    addTearDown(game.close);
    await v.save(game);
    expect((await v.summary())!.faction, 'tide');
    for (var i = 0; i < 2; i++) {
      await game.dispatch(game.active, Mulligan());
    }
    await game.dispatch(game.active, const EndTurn());
    await v.save(game);
    expect((await v.summary())!.turn, game.view(Side.a).turn);
    await v.discardPending();
    expect(await v.summary(), isNull);
  });
}
