import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show MemoryImage, precacheImage;
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/damage_stamp.dart';
import 'package:lscards/ui/battle/screen.dart';

import 'combat_fx_test.dart' show position;
import 'harness.dart';

void main() {
  setUpAll(prepareUi);
  PlaySession orders({int credits = 10}) {
    final s = position();
    return PlaySession.sandbox(
      base,
      s.copyWith(
        a: s.a.copyWith(
          credits: credits,
          hand: ['tide.barrage', 'ember.depot', 'ridge.gorge', 'tide.guard'],
        ),
        pieces: [
          for (final p in s.pieces) p.uid == 5 ? p.copyWith(immune: true) : p,
        ],
      ),
    );
  }

  for (final viewport in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(1280, 800),
  ]) {
    testWidgets('指令点选、范围伤害、瞄准和取消 $viewport', (t) async {
      final game = orders();
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: viewport,
      );
      final before = game.view!;
      final w = viewport.width.toInt();
      ProjectedHit hit(int uid) =>
          t.widget<DamageStamp>(by('projected-hit-$uid')).hit;
      await click(t, 'hand-0');
      if (w == 390) {
        expect(find.text('把高亮手牌拖到战场上'), findsOneWidget);
      }
      expect(hit(2).loss, 2);
      expect(hit(3).lethal, isTrue);
      expect(hit(4).loss, 3);
      expect(hit(5).loss, 0);
      expect(by('projected-hit-1'), findsNothing);
      await capture(t, 'orders-area-$w');
      await click(t, 'dock-close');
      expect(find.byType(DamageStamp), findsNothing);
      await click(t, 'hand-1');
      if (const bool.fromEnvironment('CAPTURE')) {
        // The first dock replaces the entire hand in portrait, releasing
        // the other illustration atlases from the test image cache.
        final context = t.element(by('inspect-dialog-ember.depot'));
        await t.runAsync(
          () => precacheImage(
            MemoryImage(base.files['assets/art/ember2.webp']!),
            context,
          ),
        );
        await t.pump();
      }
      if (w == 390) {
        expect(find.text('拖动高亮手牌，选择目标'), findsOneWidget);
      }
      expect(hit(1).loss, 3);
      expect(hit(2).loss, 3);
      expect(hit(3).lethal, isTrue);
      expect(hit(5).loss, 0);
      if (w != 390) {
        await click(t, 'dock-close');
      }
      final aim = await beginDrag(t, w == 390 ? 'dock-order' : 'hand-1');
      await aim.moveTo(t.getCenter(by('unit-4')));
      await t.pumpAndSettle();
      expect(hit(1).loss, 3);
      expect(hit(2).loss, 3);
      expect(hit(4).lethal, isTrue);
      // Destroying the howitzer can randomly hit any of our five units.
      for (final uid in [6, 7, 8, 9, 10]) {
        expect(hit(uid), (loss: null, lethal: false, uncertain: true));
      }
      expect(find.textContaining('确定 3 · 待定 5'), findsWidgets);
      expect(by('projected-hit-3'), findsNothing);
      expect(by('projected-hit-5'), findsNothing);
      await capture(t, 'orders-aim-$w');
      await aim.cancel();
      await t.pumpAndSettle();
      expect(find.byType(DamageStamp), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.digit3);
      await t.pumpAndSettle();
      expect(find.text('已取消，未消耗指挥点'), findsNothing);
      expect(hit(3).lethal, isTrue);
      expect(hit(4).loss, 2);
      expect(hit(4).uncertain, isTrue);
      expect(hit(5), (loss: 0, lethal: false, uncertain: false));
      expect(hit(6), (loss: null, lethal: false, uncertain: true));
      await capture(t, 'orders-random-$w');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(DamageStamp), findsNothing);
      expect(game.view!.revision, before.revision);
      expect(game.view!.me.credits, before.me.credits);
      expect(game.view!.hand, before.hand);
    });
  }

  testWidgets('竖屏可从预览中的指令拖到战场，松开后只结算一次', (t) async {
    final game = orders();
    await mount(
      t,
      BattleScreen(session: game, pack: base),
      viewport: const Size(390, 844),
    );
    await click(t, 'hand-0');
    final drag = await beginDrag(t, 'dock-order');
    await drag.moveTo(t.getCenter(by('unit-4')));
    await t.pump();
    expect(by('projected-hit-4'), findsOneWidget);
    expect(game.view!.me.credits, 10);
    await drag.up();
    await t.pumpAndSettle();
    expect(game.view!.me.credits, 4);
    expect(game.view!.piece(4)!.health, 1);
    expect(game.view!.piece(2)!.health, 18);
    expect(by('projected-hit-4'), findsNothing);
  });

  testWidgets('费用不足时点选指令不产生战场预览', (t) async {
    final game = orders(credits: 0);
    await mount(t, BattleScreen(session: game, pack: base));
    await click(t, 'hand-0');
    expect(find.byType(DamageStamp), findsNothing);
  });
}
