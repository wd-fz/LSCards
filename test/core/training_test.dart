import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

import '../training_solutions.dart';

void main() {
  late KPack base;
  late List<TrainingLesson> lessons;
  late MemoryStore store;
  setUpAll(
    () => base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync()),
  );
  setUp(() async {
    store = MemoryStore();
    lessons = await TrainingLesson.load(base, store);
  });

  for (final id in solutions.keys) {
    test(
      '$id can be solved in one turn through the normal action pipeline',
      () async {
        final lesson = lessons.singleWhere((e) => e.id == id);
        final game = lesson.start();
        addTearDown(game.close);
        expect(lesson.best, isNull);
        expect(lesson.credits, game.view!.me.credits);
        final turn = game.view!.turn;
        for (final action in solutions[id]!) {
          expect(game.canInput, isTrue);
          expect(
            game.view!.legal.map((a) => a.toJson()),
            contains(equals(action.toJson())),
          );
          final result = await game.submit(action);
          expect(
            result.accepted,
            isTrue,
            reason: '$id ${action.toJson()}: ${result.error}',
          );
          expect(game.view!.turn, turn);
          expect(game.botTurn, isFalse);
        }
        expect(game.finished, isTrue);
        expect(game.solved, isTrue);
        expect(game.view!.piece(2)!.health, 0);
        expect(lesson.best, solutions[id]!.length);
        final reopened = await TrainingLesson.load(base, store);
        expect(reopened.singleWhere((e) => e.id == id).best, lesson.best);
        final vault = BattleVault(store, base);
        expect(await vault.pending(), isNull);
        expect((await vault.stats()).recent, isEmpty);
      },
    );
  }

  test('every level has examples, text and cover art', () {
    expect(lessons.map((e) => e.id), solutions.keys);
    for (final lesson in lessons) {
      expect(base.artwork(lesson.cover), isNotEmpty);
      expect(lesson.hasNext, lesson != lessons.last);
      for (final label in ['title', 'topic', 'hint']) {
        expect(base.lookup('training.${lesson.id}.$label'), isNotEmpty);
      }
    }
  });
  test('ending the turn cannot give the task to AI or earn a record', () async {
    for (final lesson in lessons) {
      final game = lesson.start();
      final result = await game.submit(const EndTurn());
      expect(result.accepted, isTrue);
      expect(game.finished, isTrue);
      expect(game.solved, isFalse);
      expect(game.botTurn, isFalse);
      expect(game.canInput, isFalse);
      expect(lesson.best, isNull);
      await game.close();
    }
  });
  test(
    'a wrong move consumes the counter and retry restores its private state',
    () async {
      final lesson = lessons.singleWhere((e) => e.id == 'radar');
      final game = lesson.start();
      addTearDown(game.close);
      expect(game.view!.opponent.secretCount, 0);
      expect(game.view!.secrets, isEmpty);
      final before = game.view!.opponent.handCount;
      final fired = await game.submit(const Attack(4, 2));
      expect(
        fired.events.where((e) => e.type == EventType.reveal),
        hasLength(1),
      );
      // Radar replaces itself with a draw once it is revealed.
      expect(fired.events.map((e) => e.type), contains(EventType.draw));
      expect(game.view!.opponent.handCount, before);
      expect(game.view!.opponent.secretCount, 0);
      expect(game.view!.piece(2)!.health, 5);
      await game.submit(const Attack(3, 2));
      expect(game.solved, isFalse);
      expect(lesson.best, isNull);
      final reset = lesson.start();
      addTearDown(reset.close);
      expect(reset.view!.opponent.secretCount, 0);
      expect(reset.view!.revision, 0);
      expect(reset.view!.me.credits, 3);
    },
  );

  KPack course(void Function(Json) edit) {
    const key = 'assets/training.json';
    final levels = readJson(base.files[key]!) as List;
    edit(asJson(levels.first));
    return base.change({key: jsonBytes(levels)});
  }

  test(
    'best move count never regresses and is tied to the opening state',
    () async {
      final changed = course((level) {
        level['credits'] = 6;
        (level['hand'] as List).add('tide.smoke');
      });
      expect(changed.rulesHash, base.rulesHash);
      final lesson = (await TrainingLesson.load(changed, store)).first;
      for (final count in [4, 3, 4]) {
        final game = lesson.start();
        await game.submit(const Play(0, slot: 1));
        if (count == 4) await game.submit(const Play(1, target: 4));
        await game.submit(const Advance(4, 0));
        await game.submit(const Attack(4, 2));
        expect(game.solved, isTrue);
        expect(game.view!.revision, count);
        await game.close();
      }
      expect((await TrainingLesson.load(changed, store)).first.best, 3);
      expect((await TrainingLesson.load(base, store)).first.best, isNull);
    },
  );

  test(
    'invalid starting positions cannot bypass support or front occupancy',
    () async {
      for (final pieces in [
        [
          {'card': 'tide.eel', 'slot': 2},
        ],
        [
          {'card': 'tide.radio', 'front': true, 'slot': 1},
        ],
        [
          {'card': 'tide.scout', 'slot': 0, 'front': true},
          {'card': 'ridge.puma', 'slot': 1, 'front': true},
        ],
        [
          {'card': 'tide.eel', 'slot': 3},
          {'card': 'tide.tern', 'slot': 3},
        ],
      ]) {
        final invalid = course((level) => level['pieces'] = pieces);
        await expectLater(
          TrainingLesson.load(invalid, store),
          throwsFormatException,
        );
      }
    },
  );

  test('a storage failure leaves a completed lesson playable', () async {
    final lesson = (await TrainingLesson.load(base, _UnavailableStore())).first;
    final game = lesson.start();
    addTearDown(game.close);
    for (final action in solutions[lesson.id]!) {
      expect((await game.submit(action)).accepted, isTrue);
    }
    expect(game.solved, isTrue);
    expect(game.saveFailed, isTrue);
    expect(lesson.best, isNull);
  });
}

final class _UnavailableStore implements LocalStore {
  @override
  Future<String?> get(String key) async => throw StateError('read unavailable');
  @override
  Future<void> put(String key, String value) async =>
      throw StateError('write unavailable');
  @override
  Future<void> remove(String key) async => throw StateError('no removal');
}
