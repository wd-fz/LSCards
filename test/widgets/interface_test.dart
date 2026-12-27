import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/drafts.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/battle/selection.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'battle_test.dart' show table, newGame;
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  test('version and pack shipped in step with the interface', () {
    expect(
      File('pubspec.yaml')
          .readAsLinesSync()
          .singleWhere((s) => s.startsWith('version:'))
          .split(' ')
          .last
          .split('+')
          .first,
      appVersion,
    );
    expect(base.lookup('ui.steps.breakout'), contains('轻型坦克'));
  });

  testWidgets(
    'keyboard deploy follows the legal list, pointer taps only inspect',
    (t) async {
      final game = table();
      await mount(t, BattleScreen(pack: base, session: game));
      final before = game.view!;
      final moves = before.legal
          .whereType<Play>()
          .where((p) => p.index == 0)
          .toList();
      await click(t, 'hand-0');
      expect(game.view!.revision, before.revision);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.digit1);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(game.view!.revision, before.revision);
      expect(by('cell-2-1'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(game.view!.revision, 1);
      expect(game.view!.piece(8)!.slot, moves[1].slot);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'keyboard mulligan and E finish in a single press even with legal actions',
    (t) async {
      final game = newGame(two: true);
      await mount(t, BattleScreen(pack: base, session: game));
      Future<void> key(LogicalKeyboardKey k) async {
        await t.sendKeyEvent(k);
        await t.pumpAndSettle();
      }

      await key(LogicalKeyboardKey.digit1);
      await key(LogicalKeyboardKey.enter);
      expect(game.covered, isTrue);
      await click(t, 'accept-seat');
      await key(LogicalKeyboardKey.enter);
      if (game.covered) await click(t, 'accept-seat');
      final previous = game.view!.revision;
      await key(LogicalKeyboardKey.keyE);
      expect(game.covered, isTrue);
      await click(t, 'accept-seat');
      expect(game.view!.revision, previous + 1);
    },
  );

  testWidgets('play an entire practice match using keys only', (t) async {
    final game = newGame(seed: 311);
    final ai = Opponent(base.rules);
    await mount(t, BattleScreen(pack: base, session: game));
    Future<void> key(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await t.pump();
    }

    const right = LogicalKeyboardKey.arrowRight;
    const enter = LogicalKeyboardKey.enter;
    const numbers = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    final seen = <Type>{};
    while (!game.finished) {
      final view = game.view!;
      expect(view.revision, lessThan(512));
      final action = ai.choose(view);
      seen.add(action.runtimeType);
      if (action is Mulligan) {
        for (final index in action.indices) {
          await key(numbers[index]);
        }
        await key(enter);
      } else if (action is EndTurn) {
        await key(LogicalKeyboardKey.keyE);
      } else {
        final source = switch (action) {
          Play play => Selection.hand(play.index),
          Attack attack => Selection.unit(attack.unit),
          Advance move => Selection.unit(move.unit),
          _ => throw StateError('Unexpected action $action'),
        };
        final hand = source.hand == null
            ? null
            : view.handOrder.indexOf(source.hand!);
        if (hand != null && hand < numbers.length) {
          await key(numbers[hand]);
        } else {
          final index =
              hand ??
              view.handOrder.length +
                  view.pieces.indexWhere((p) => p.uid == source.unit);
          for (var i = 0; i <= index; i++) {
            await key(right);
          }
          await key(enter);
        }
        final offset = source
            .options(view)
            .toList()
            .indexWhere((a) => mapEquals(a.toJson(), action.toJson()));
        expect(offset, greaterThanOrEqualTo(0));
        for (var i = 0; i < offset; i++) {
          await key(right);
        }
        await key(enter);
      }
      await t.pumpAndSettle();
      expect(
        game.view!.revision,
        greaterThan(view.revision),
        reason: '${action.toJson()} at ${view.revision}',
      );
      expect(t.takeException(), isNull);
    }
    expect(seen, containsAll([Mulligan, Play, EndTurn, Attack]));
    expect(by('final-result'), findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('skip at 100 ms intervals cannot end the returning turn', (
    t,
  ) async {
    final game = newGame();
    final store = MemoryStore();
    await store.put('sound', 'off');
    final data = await GameResources.load(base, store);
    await game.submit(Mulligan());
    while (game.botTurn) {
      await game.stepBot();
    }
    await mount(
      t,
      BattleScreen(pack: base, session: game),
      data: data,
      viewport: const Size(390, 844),
    );
    final initial = game.view!.turn;
    final end = t.getRect(by('end-turn'));
    await t.tap(by('end-turn'));
    await t.pump();
    final skip = t.getCenter(by('skip'));
    expect(end.contains(skip), isFalse);
    const tick = Duration(milliseconds: 100);
    for (var i = 0; i < 40 && by('end-turn').evaluate().isEmpty; i++) {
      await t.tapAt(skip);
      await t.pump(tick);
    }
    expect(by('end-turn'), findsOneWidget);
    final start = game.view!;
    expect(start.active, start.side);
    expect(start.turn, initial + 2);
    expect(t.widget<ButtonStyleButton>(by('end-turn')).onPressed, isNotNull);
    await t.tapAt(skip);
    await t.pump();
    expect(game.view!.revision, start.revision);
    await t.sendKeyEvent(LogicalKeyboardKey.keyE);
    await t.pump();
    expect(game.view!.revision, start.revision + 1);
    expect(game.botTurn, isTrue);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(milliseconds: 300));
  });

  testWidgets('disconnected table can inspect and read log but cannot submit', (
    t,
  ) async {
    final game = table();
    await mount(t, BattleScreen(pack: base, session: game, connected: false));
    await click(t, 'hand-0');
    expect(by('dock-reason'), findsOneWidget);
    await click(t, 'battle-log');
    expect(find.byType(AlertDialog), findsOneWidget);
    await back(t);
    await t.sendKeyEvent(LogicalKeyboardKey.keyE);
    await t.pumpAndSettle();
    expect(game.view!.revision, 0);
  });

  testWidgets(
    'masked descriptions and keyboard projection do not expose identities',
    (t) async {
      final lessons = await TrainingLesson.load(base, MemoryStore());
      final game = lessons.singleWhere((l) => l.id == 'unveil').start();
      await mount(t, BattleScreen(pack: base, session: game));
      final v = game.view!;
      final u = v.pieces.firstWhere((p) => p.masked);
      final description = describeSource(
        t.element(by('unit-${u.uid}')),
        base,
        v,
        Selection.unit(u.uid),
      );
      expect(description, startsWith('敌方隐蔽单位，'));
      expect(description, endsWith('位'));
      expect(description, isNot(contains('攻')));
      expect(description, isNot(contains('防')));
      expect(description, isNot(contains('/')));
    },
  );

  testWidgets(
    'at 200% type, a 24-card draft survives a visit, clear and undo',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final data = await boot(t, viewport: const Size(360, 640));
      final drafts = DraftLibrary(data.store, base.id);
      final preset = Deck.starter(base.rules, 'tide', '联队');
      final cards = preset.cards.take(24).toList();
      await drafts.put((
        id: 'partial',
        original: null,
        deck: preset.copyWith(cards: cards),
      ));
      Future<void> press(String key) async {
        await t.ensureVisible(by(key));
        await t.pumpAndSettle();
        await click(t, key);
      }

      await press('home-settings');
      await back(t);
      await press('home-start');
      await back(t);
      await press('home-decks');
      await press('edit-partial');
      await press('choice-true');
      expect(find.text('24 / 39'), findsOneWidget);
      await press('clear-list');
      expect((await drafts.load()).single.deck.cards, isEmpty);
      await click(t, 'deck-undo');
      expect((await drafts.load()).single.deck.cards, cards);
      await click(t, 'deck-redo');
      expect((await drafts.load()).single.deck.cards, isEmpty);
      await click(t, 'deck-undo');
      await back(t);
      await back(t);
      await press('edit-partial');
      await press('choice-true');
      expect(find.text('24 / 39'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final viewport in [
    const Size(360, 640),
    const Size(390, 844),
    const Size(844, 390),
    const Size(1024, 768),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'read, collapse, undo and continue at $viewport text $scale',
        (t) async {
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          final game = (await TrainingLesson.load(
            base,
            MemoryStore(),
          )).first.start();
          await mount(
            t,
            BattleScreen(session: game, pack: base),
            viewport: viewport,
          );
          final rect = t.getRect(by('play-field'));
          await click(t, 'hand-0');
          expect(t.getRect(by('play-field')), rect);
          expect(game.view!.revision, 0);
          if (viewport.height >= viewport.width) {
            expect(by('dock-close'), findsNothing);
            await click(t, 'hand-0');
          } else {
            await click(t, 'dock-close');
          }
          await dragTo(t, 'hand-0', 'cell-2-0');
          expect(game.view!.revision, 1);
          await click(t, 'training-undo');
          expect(game.view!.revision, 0);
          await click(t, 'battle-menu');
          expect(
            t.getBottomRight(by('battle-continue')).dy,
            lessThanOrEqualTo(viewport.height),
          );
          await click(t, 'battle-continue');
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
