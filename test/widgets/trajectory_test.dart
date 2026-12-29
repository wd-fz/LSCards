import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/ui/battle/damage_stamp.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/battle/status.dart';
import 'package:material_ui/material_ui.dart';

import 'combat_fx_test.dart' show formation, position;
import 'harness.dart';

void main() {
  setUpAll(prepareUi);
  for (final viewport in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(1280, 800),
    const Size(320, 568),
  ]) {
    testWidgets('瞄准、取消、结算和战斗历史 $viewport', (t) async {
      final game = formation();
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: viewport,
      );
      final revision = game.view!.revision;
      final width = viewport.width.round();
      final drag = await beginDrag(t, 'unit-7');
      Future<void> aim(TestGesture gesture, int uid) async {
        await gesture.moveTo(t.getCenter(by('unit-$uid')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 120));
      }

      DamageStamp stamp(int uid) =>
          t.widget<DamageStamp>(by('projected-hit-$uid'));
      await aim(drag, 3);
      await capture(t, 'aim-$width');
      expect(by('aim-summary'), findsOneWidget);
      expect(t.getRect(by('aim-summary')).left, greaterThanOrEqualTo(0));
      expect(stamp(3).hit.lethal, isTrue);
      expect(stamp(3).hit.loss, 2);
      expect(stamp(7).hit.loss, 2);
      await aim(drag, 2);
      expect(stamp(2).hit.loss, 3);
      expect(by('projected-hit-7'), findsNothing);
      await drag.cancel();
      await t.pumpAndSettle();
      expect(find.byType(DamageStamp), findsNothing);
      expect(by('aim-summary'), findsNothing);
      expect(game.view!.revision, revision);
      await dragTo(t, 'unit-7', 'unit-3');
      final order = await beginDrag(t, 'hand-0');
      await aim(order, 4);
      await capture(t, 'order-$width');
      expect(stamp(4).hit.loss, 4);
      expect(stamp(2).hit.loss, 1);
      await order.up();
      await t.pumpAndSettle();
      await click(t, 'battle-history');
      await t.scrollUntilVisible(
        by('history-entry-0'),
        100,
        scrollable: find.descendant(
          of: by('history-strip'),
          matching: find.byType(Scrollable),
        ),
      );
      await click(t, 'history-entry-0');
      expect(by('history-details'), findsOneWidget);
      final results = t.widgetList<DamageStamp>(find.byType(DamageStamp));
      expect(results.map((s) => s.hit.loss), [2, 2]);
      expect(results.last.hit.lethal, isTrue);
      expect(results.every((s) => s.resolved), isTrue);
      await capture(t, 'trace-$width');
      if (width == 390) {
        await t.tap(find.text('履带工兵').last);
        await t.pumpAndSettle();
        expect(by('inspect-dialog-ridge.engineer'), findsOneWidget);
        await back(t);
        expect(by('history-details'), findsOneWidget);
      }
      await click(t, 'history-close');
      expect(by('history-panel'), findsNothing);
      expect(game.view!.revision, revision + 2);
    });
  }

  testWidgets('指令、公开反制和亡计分别追溯，历史不揭示隐蔽部署及挂起标志', (t) async {
    final game = formation();
    await mount(t, BattleScreen(session: game, pack: base));
    final journal = BattleJournal();
    addTearDown(journal.dispose);
    final context = t.element(find.byType(BattleScreen));
    void record(List<GameEvent> events) => journal.append(
      context,
      base,
      game.view!,
      game.view!,
      events,
      (s) => s.name,
    );
    record(const [
      GameEvent(EventType.secretSet, side: Side.b, cardId: 'ridge.jam'),
      GameEvent(EventType.credits, side: Side.b, code: 'disarm', value: 2),
    ]);
    expect(journal.history, isEmpty);
    record(const [
      GameEvent(EventType.deploy, side: Side.b, source: 22),
      GameEvent(
        EventType.unmask,
        source: 22,
        side: Side.b,
        cardId: 'ridge.puma',
      ),
    ]);
    expect(journal.history.first.portrait, isNull);
    expect(journal.history.first.start.hidden, isTrue);
    expect(journal.history.last.portrait, 'ridge.puma');
    record(const [
      GameEvent(
        EventType.order,
        cardId: 'tide.salvo',
        side: Side.a,
        target: 4,
        responseEvents: 2,
      ),
      GameEvent(EventType.reveal, side: Side.b, source: 7, cardId: 'ridge.jam'),
      GameEvent(EventType.damage, side: Side.a, target: 7, value: 1),
      GameEvent(EventType.damage, side: Side.b, target: 4, value: 4),
      GameEvent(
        EventType.death,
        side: Side.b,
        cardId: 'ridge.howitzer',
        source: 4,
      ),
      GameEvent(EventType.damage, side: Side.a, source: 4, target: 9, value: 2),
      GameEvent(EventType.damage, side: Side.b, target: 2, value: 1),
    ]);
    final [order, counter, death] = journal.history.skip(2).toList();
    expect(order.targets, {4: 'ridge.howitzer', 2: 'ridge.hq'});
    expect(order.loss(7), isNull);
    expect(order.killed(4), isTrue);
    expect(counter.portrait, 'ridge.jam');
    expect(counter.targets, {7: 'tide.eel'});
    expect(counter.loss(7), 1);
    expect(death.targets, {9: 'tide.tern'});
    expect(death.loss(9), 2);
    final state = position();
    final end = state.copyWith(
      phase: Phase.finished,
      winner: Side.a,
      pieces: [
        for (final p in state.pieces) p.uid == 2 ? p.copyWith(health: 0) : p,
      ],
    );
    journal.append(
      context,
      base,
      game.view!,
      PlayerView.project(end, Side.a, const [], rules: base.rules),
      const [
        GameEvent(EventType.attack, source: 7, target: 2),
        GameEvent(
          EventType.damage,
          side: Side.b,
          source: 7,
          target: 2,
          value: 3,
        ),
        GameEvent(EventType.victory, side: Side.a),
      ],
      (side) => side.name,
    );
    expect(journal.history.last.killed(2), isTrue);
    expect(order.killed(2), isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.keyH);
    await t.pumpAndSettle();
    expect(by('history-panel'), findsOneWidget);
    await click(t, 'history-close');
  });
}
