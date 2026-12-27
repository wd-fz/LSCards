import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:material_ui/material_ui.dart';

import 'battle_test.dart' show table;
import 'harness.dart';

PlaySession _scenario(String hand, int credits) => PlaySession.sandbox(
  base,
  MatchState(
    rng: 43,
    phase: Phase.battle,
    turn: 11,
    nextUid: 4,
    a: Commander(
      faction: 'tide',
      hand: [hand],
      credits: credits,
      capacity: credits,
    ),
    b: Commander(faction: 'ridge'),
    pieces: [
      Piece.deploy(1, Side.a, base.rules['tide.hq'], 0, fresh: false),
      Piece.deploy(2, Side.b, base.rules['ridge.hq'], 0, fresh: false),
      Piece.deploy(
        3,
        Side.a,
        base.rules['tide.guard'],
        1,
        fresh: false,
      ).copyWith(health: 1),
    ],
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    testWidgets(
      '$kind taps, small movements, cancellation and illegal drops cannot submit a card',
      (t) async {
        final game = table();
        await mount(t, BattleScreen(session: game, pack: base));
        final before = game.view!;
        void unchanged() {
          expect(game.view!.revision, before.revision);
          expect(game.view!.me.credits, before.me.credits);
          expect(game.view!.hand, before.hand);
          expect(game.view!.pieces.length, before.pieces.length);
          expect(by('cell-2-0'), findsNothing);
          expect(by('confirm-solo'), findsNothing);
        }

        final press = await t.startGesture(
          t.getCenter(by('hand-0')),
          kind: kind,
        );
        await press.moveBy(const Offset(.5, 0));
        await press.up();
        await t.pumpAndSettle();
        expect(by('inspect-dialog-tide.eel'), findsOneWidget);
        unchanged();
        await back(t);
        await click(t, 'unit-1');
        expect(by('inspect-dialog-tide.hq'), findsOneWidget);
        await back(t);
        await dragTo(t, 'hand-0', 'unit-3', kind: kind);
        unchanged();
        await dragTo(t, 'hand-1', 'unit-5', kind: kind);
        unchanged();
        final cancel = await beginDrag(t, 'hand-0', kind: kind);
        await cancel.moveTo(t.getCenter(by('cell-2-0')));
        await t.pump();
        await cancel.cancel();
        await t.pumpAndSettle();
        unchanged();
        final outside = await beginDrag(t, 'hand-0', kind: kind);
        await outside.moveTo(const Offset(1, 1));
        await outside.up();
        await t.pumpAndSettle();
        unchanged();
        await click(t, 'unit-3');
        expect(by('inspect-dialog-ridge.guard'), findsOneWidget);
        await back(t);
        unchanged();
        // A single fast pointer move, without a frame to rebuild target zones.
        final fast = await t.startGesture(
          t.getCenter(by('hand-0')),
          kind: kind,
        );
        await fast.moveTo(t.getCenter(by('unit-1')) - const Offset(4, 0));
        await fast.up();
        await t.pumpAndSettle();
        expect(game.view!.revision, 1);
        expect(game.view!.piece(8)?.cardId, 'tide.eel');
        expect(
          game.view!.me.credits,
          before.me.credits - base.rules['tide.eel'].cost,
        );
        expect(t.takeException(), isNull);
      },
    );

    testWidgets('$kind deployment resolves only after a legal second target', (
      t,
    ) async {
      final game = _scenario('tide.tow', 5);
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: const Size(390, 844),
      );
      await dragTo(t, 'hand-0', 'cell-2-0', kind: kind);
      expect(game.view!.revision, 0);
      expect(game.view!.me.credits, 5);
      await click(t, 'unit-2');
      expect(by('inspect-dialog-ridge.hq'), findsOneWidget);
      expect(t.widget<BattleCardWidget>(by('unit-2')).selected, isTrue);
      await back(t);
      expect(game.view!.revision, 0);
      await t.tap(find.byTooltip('取消选择'));
      await t.pumpAndSettle();
      await click(t, 'unit-3');
      expect(by('inspect-dialog-tide.guard'), findsOneWidget);
      expect(t.widget<BattleCardWidget>(by('unit-3')).selected, isTrue);
      await back(t);
      expect(game.view!.revision, 0);
      await dragTo(t, 'hand-0', 'cell-2-2', kind: kind);
      await click(t, 'unit-3');
      expect(game.view!.revision, 1);
      expect(game.view!.piece(4)?.slot, 2);
      expect(game.view!.piece(3)!.health, greaterThan(1));
      expect(game.view!.me.credits, 1);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'insufficient credit allows details and prevents drag, even to a legal lane',
    (t) async {
      final game = _scenario('tide.tow', 1);
      await mount(t, BattleScreen(session: game, pack: base));
      await click(t, 'hand-0');
      expect(by('inspect-dialog-tide.tow'), findsOneWidget);
      await back(t);
      await dragTo(t, 'hand-0', 'unit-1');
      expect(by('cell-2-1'), findsNothing);
      expect(game.view!.revision, 0);
      expect(game.view!.me.credits, 1);
      expect(game.view!.hand, ['tide.tow']);
    },
  );

  testWidgets('drag into an occupied frontline attacks only a matching enemy', (
    t,
  ) async {
    final game = table();
    await mount(t, BattleScreen(session: game, pack: base));
    await dragTo(t, 'unit-6', 'unit-2');
    expect(game.view!.revision, 0, reason: 'guard blocks the headquarters');
    await dragTo(t, 'unit-6', 'unit-3');
    expect(game.view!.revision, 1);
    expect(t.takeException(), isNull);
  });
}
