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
    case Play(:final index, :final slot, :final target, :final handTarget):
      await dragTo(
        t,
        'hand-${t.widget<BattleScreen>(find.byType(BattleScreen)).session.view!.handOrder.indexOf(index)}',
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
      if (handTarget != null) await click(t, 'convert-choice-$handTarget');
      if (move.option case final option?) {
        await click(
          t,
          by('sabre-choice').evaluate().isNotEmpty
              ? 'sabre-$option'
              : 'convert-choice-$option',
        );
      }
    case Advance(:final unit, :final slot):
      await dragTo(t, 'unit-$unit', 'cell-1-$slot');
    case Attack(:final unit, :final target):
      await dragTo(t, 'unit-$unit', 'unit-$target');
    case Disarm(:final index):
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
  testWidgets('连续拖动部署、推进和攻击无需等待特效或再次按下', (t) async {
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
    await dragTo(t, 'unit-8', 'cell-1-0', settle: false);
    await t.pump();
    expect(game.view!.piece(8)?.lane, Lane.front);
    await dragTo(t, 'unit-8', 'unit-3');
    expect(game.view!.piece(3), isNull);
    expect(by('end-turn'), findsOneWidget);
    expect(game.view!.revision, 3);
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
