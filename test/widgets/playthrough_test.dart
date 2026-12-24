import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/audio.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:material_ui/material_ui.dart';

import 'battle_test.dart' show newGame, table;
import 'harness.dart';

/// The acting seat uses precisely the same visible controls as a player.
/// An opponent here only decides *which* control to use.
Future<void> issue(WidgetTester t, GameAction move) async {
  switch (move) {
    case Mulligan(:final indices):
      for (final i in indices) {
        await click(t, 'mulligan-toggle-$i');
      }
      await click(t, 'mulligan-go');
    case Play(:final index, :final slot, :final target):
      await dragTo(
        t,
        'hand-$index',
        slot != null
            ? 'cell-2-$slot'
            : target != null
            ? 'unit-$target'
            : 'play-field',
      );
      if (slot != null && target != null) await click(t, 'unit-$target');
      if (target == null && by('confirm-solo').evaluate().isNotEmpty) {
        await click(t, 'confirm-solo');
      }
    case Advance(:final unit, :final slot):
      await dragTo(t, 'unit-$unit', 'cell-1-$slot');
    case Attack(:final unit, :final target):
      await dragTo(t, 'unit-$unit', 'unit-$target');
    case Disarm(:final index):
      await click(t, 'my-counters');
      await click(t, 'disarm-$index');
    case CallReserve():
      await click(t, 'reserve');
    case EndTurn():
      await click(t, 'end-turn');
    case Resign():
      fail('unexpected surrender');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  for (final together in [false, true]) {
    testWidgets(
      'complete ${together ? "hotseat" : "practice"} game with visible controls',
      (t) async {
        final game = newGame(two: together, seed: 311);
        final ai = Opponent(base.rules);
        await mount(
          t,
          BattleScreen(session: game, pack: base),
          viewport: const Size(1400, 840),
        );
        while (!game.finished) {
          if (game.covered) {
            expect(by('hand-0'), findsNothing);
            await click(t, 'accept-seat');
          }
          final before = game.view!;
          expect(before.revision, lessThan(512));
          final action = ai.choose(before);
          await issue(t, action);
          if (!game.covered) {
            expect(
              game.view!.revision,
              greaterThan(before.revision),
              reason: 'failed ${action.toJson()} at ${before.revision}',
            );
          }
          expect(t.takeException(), isNull);
        }
        expect(by('final-result'), findsOneWidget);
        expect(game.view!.winner, isNotNull);
        expect(game.view!.turn, greaterThan(2));
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }
  testWidgets('skip during deployment ignores repeated input and syncs once', (
    t,
  ) async {
    final game = table();
    final store = MemoryStore();
    await store.put('sound', 'off');
    final data = await GameResources.load(base, store);
    await mount(
      t,
      BattleScreen(session: game, pack: base),
      data: data,
    );
    await dragTo(t, 'hand-0', 'cell-2-1', settle: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 32));
    expect(by('skip'), findsOneWidget);
    await t.tapAt(t.getCenter(by('hand-0')));
    await t.pump();
    await click(t, 'skip');
    expect(by('unit-8'), findsOneWidget);
    expect(by('end-turn'), findsOneWidget);
    expect(game.view!.revision, 1);
    expect(game.view!.hand.length, 4);
    expect(t.takeException(), isNull);
  });

  test('a pack without sounds never needs a native audio device', () async {
    final silent = base.change({
      for (final name in base.files.keys)
        if (name.startsWith('assets/sfx/')) name: null,
    });
    final audio = TableAudio(silent)..enable(true);
    for (final type in EventType.values) {
      audio.cue(GameEvent(type));
    }
    await audio.close();
  });
}
