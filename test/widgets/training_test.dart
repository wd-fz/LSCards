import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/vault.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/training.dart';
import 'package:material_ui/material_ui.dart';

import '../training_solutions.dart';
import 'harness.dart';
import 'playthrough_test.dart' show issue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => prepareUi(expanded: true));

  testWidgets('竖屏训练列表可以直接进入刀锋开路和空中补给', (t) async {
    await mount(t, const TrainingScreen(), viewport: const Size(390, 844));
    for (final id in ['sabre', 'liaison']) {
      final key = 'training-$id';
      await t.dragUntilVisible(
        by(key),
        find.byType(ListView),
        const Offset(0, -500),
      );
      await t.pumpAndSettle();
      await click(t, key);
      final battle = t.widget<BattleScreen>(find.byType(BattleScreen));
      expect(battle.session.lesson!.id, id);
      await click(t, 'battle-menu');
      await tapText(t, '返回训练');
    }
  });

  for (final viewport in [
    const Size(1280, 800),
    const Size(320, 568),
    const Size(844, 390),
    const Size(390, 844),
  ]) {
    testWidgets(
      'start training, read hint, retry, complete and return at $viewport',
      (t) async {
        final data = await boot(t, viewport: viewport);
        final w = viewport.width.toInt();
        await click(t, 'home-start');
        await click(t, 'open-training');
        await capture(t, 'training-$w');
        expect(find.text('已完成 0 / ${solutions.length}'), findsOneWidget);
        PlaySession session() =>
            t.widget<BattleScreen>(find.byType(BattleScreen)).session;
        await click(t, 'training-breakout');
        await capture(t, 'breakout-$w');
        expect(by('end-turn'), findsNothing);
        await click(t, 'training-hint');
        await tapText(t, '思路');
        expect(find.textContaining('预留两次行动费'), findsOneWidget);
        await capture(t, 'hint-$w');
        await tapText(t, '回到战场');
        await issue(t, const Play(1, slot: 0));
        expect(session().view!.revision, 1);
        expect(find.textContaining('没有可用的行动'), findsOneWidget);
        await click(t, 'training-reset');
        expect(session().view!.revision, 0);
        for (final entry in solutions.entries) {
          expect(session().lesson!.id, entry.key);
          for (final move in entry.value) {
            await issue(t, move);
            expect(t.takeException(), isNull);
          }
          expect(find.text('训练完成'), findsOneWidget);
          if ((w == 320 && entry.key == 'breakout') ||
              (w < 1000 && entry.key == 'radar') ||
              entry.key == solutions.keys.last) {
            break;
          }
          if (entry.key == 'resistance') {
            await click(t, 'return-home');
            await click(t, 'training-continue');
          } else {
            await tapText(t, '下一关');
          }
          if (entry.key == 'breakout') await capture(t, 'training-reach');
          if (entry.key == 'wings') await capture(t, 'training-iron');
        }
        await click(t, 'return-home');
        final count = w == 320
            ? 1
            : w < 1000
            ? 4
            : solutions.length;
        expect(find.text('已完成 $count / ${solutions.length}'), findsOneWidget);
        await capture(t, 'completed-$w');
        await back(t);
        await back(t);
        await click(t, 'home-manual');
        await click(t, 'open-training');
        expect(find.text('已完成 $count / ${solutions.length}'), findsOneWidget);
        expect(find.text('最佳 3 步'), findsWidgets);
        await click(t, 'training-breakout');
        await click(t, 'battle-menu');
        expect(find.text('保存并离开'), findsNothing);
        await tapText(t, '返回训练');
        expect(find.byType(BattleScreen), findsNothing);
        final vault = BattleVault(data.store, base);
        expect(await vault.pending(), isNull);
        expect((await vault.stats()).recent, isEmpty);
        expect(t.takeException(), isNull);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
