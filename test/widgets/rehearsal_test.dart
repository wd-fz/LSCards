import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/ui/battle/replay.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../tool/simulate.dart' show duel;
import 'harness.dart';
import 'playthrough_test.dart' show issue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ReplayTimeline timeline;
  late MatchLog finish;
  setUpAll(() async {
    await prepareUi();
    timeline = ReplayTimeline.verify(base, await duel(base, 0));
    // Find a second-seat win even if the bundled deck balance changes.
    for (var i = 0; i < 30; i++) {
      final log = await duel(base, i);
      if (log.actions.last.playerId == Side.b &&
          ReplayTimeline.verify(base, log).winner == Side.b) {
        finish = log;
        return;
      }
    }
    fail('No completed win for seat B');
  });
  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1280, 800),
  ]) {
    testWidgets(
      'take seat B from a paused replay, retry, return to the original frame at $size',
      (t) async {
        await mount(
          t,
          ReplayScreen(pack: base, timeline: timeline),
          viewport: size,
        );
        await click(t, 'replay-next');
        await click(t, 'replay-branch');
        expect(find.text('接手乙方'), findsOneWidget);
        await tapText(t, '取消');
        expect(find.byType(BattleScreen), findsNothing);
        await click(t, 'replay-switch');
        await click(t, 'replay-branch');
        await tapText(t, '接手乙方');
        PlayerView view() =>
            t.widget<BattleScreen>(find.byType(BattleScreen)).session.view!;
        final hand = view().hand;
        expect(view().side, Side.b);
        expect(view().revision, 1);
        await click(t, 'mulligan-go');
        expect(view().side, Side.b);
        expect(view().active, Side.b);
        expect(view().turn, 2);
        await capture(t, 'branch-${size.width.toInt()}');
        await click(t, 'battle-menu');
        expect(find.text('保存并离开'), findsNothing);
        await click(t, 'rehearsal-retry');
        expect(view().hand, hand);
        expect(view().revision, 1);
        await click(t, 'battle-menu');
        await tapText(t, '返回回放');
        expect(find.text('1 / ${timeline.length - 1}'), findsOneWidget);
        expect(by('replay-branch'), findsOneWidget);
        final slider = t.widget<Slider>(by('replay-slider'));
        slider.onChanged!(slider.max);
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(by('replay-branch')).onPressed, isNull);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('回放中单击手牌打开详情并暂停，收起后仍停在原步骤', (t) async {
    const step = 2;
    final view = timeline.view(step, Side.a);
    final id = view.handCard(view.handOrder.first);
    await mount(
      t,
      ReplayScreen(pack: base, timeline: timeline, startAt: step),
      viewport: const Size(390, 844),
    );
    await t.tap(by('replay-play'));
    await t.pump();
    await click(t, 'hand-0');
    expect(by('inspect-dialog-$id'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await back(t);
    await t.pump(const Duration(seconds: 3));
    expect(t.widget<Slider>(by('replay-slider')).value, step);
    await click(t, 'replay-next');
    expect(t.widget<Slider>(by('replay-slider')).value, step + 1);
  });

  testWidgets('switching to rehearsal while playing freezes the source frame', (
    t,
  ) async {
    await mount(t, ReplayScreen(pack: base, timeline: timeline));
    await click(t, 'replay-play');
    await t.pump(const Duration(milliseconds: 1250));
    await t.tap(by('replay-branch'));
    await t.pumpAndSettle();
    final paused = t.widget<Slider>(by('replay-slider')).value;
    await t.pump(const Duration(seconds: 5));
    await tapText(t, '取消');
    expect(t.widget<Slider>(by('replay-slider')).value, paused);
    await t.pump(const Duration(seconds: 5));
    expect(t.widget<Slider>(by('replay-slider')).value, paused);
  });

  testWidgets('seat B can finish, see a victory and repeat the last move', (
    t,
  ) async {
    final last = ReplayTimeline.verify(base, finish);
    final frame = last.length - 2;
    expect(last.winner, Side.b);
    await mount(t, ReplayScreen(pack: base, timeline: last));
    t.widget<Slider>(by('replay-slider')).onChanged!(frame.toDouble());
    await t.pumpAndSettle();
    await capture(t, 'rehearsal');
    await click(t, 'replay-branch');
    await tapText(t, '接手乙方');
    for (var i = 0; i < 2; i++) {
      final session = t.widget<BattleScreen>(find.byType(BattleScreen)).session;
      expect(session.view!.side, Side.b);
      expect(session.view!.revision, frame);
      await issue(t, finish.actions.last.action);
      expect(session.finished, isTrue);
      expect(find.text('胜利'), findsOneWidget);
      expect(find.textContaining('从接手后共行动 1 步'), findsOneWidget);
      if (i == 0) await tapText(t, '从接手处重试');
    }
    await click(t, 'return-home');
    expect(t.widget<Slider>(by('replay-slider')).value, frame);
    expect(t.takeException(), isNull);
  });
}
