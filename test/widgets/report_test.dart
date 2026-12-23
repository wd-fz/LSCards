import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/ui/battle/replay.dart';
import 'package:material_ui/material_ui.dart';

import '../../tool/simulate.dart' show duel;
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ReplayTimeline replay;
  setUpAll(() async {
    await prepareUi();
    replay = ReplayTimeline.verify(base, await duel(base, 1));
  });
  for (final viewport in [
    const Size(1280, 800),
    const Size(390, 844),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    testWidgets(
      'seek chart, change and turn markers, then branch at $viewport',
      (t) async {
        final last = replay.length - 1;
        await mount(
          t,
          ReplayScreen(pack: base, timeline: replay, startAt: last),
          viewport: viewport,
        );
        final w = viewport.width.toInt();
        await capture(t, 'replay-final-$w');
        await click(t, 'replay-report');
        expect(t.widget<TextButton>(by('report-next')).onPressed, isNull);
        await capture(t, 'report-$w');
        await click(t, 'report-prev');
        final ch = replay.report.changeFrom(last, forward: false)!;
        expect(t.widget<Text>(by('report-index')).data, '$ch / $last');
        await click(t, 'report-next');
        expect(t.widget<Text>(by('report-index')).data, '$last / $last');
        final graph = by('report-plot');
        final plot = t.getRect(graph);
        await t.tapAt(plot.center);
        await t.pumpAndSettle();
        expect(
          t.widget<Text>(by('report-index')).data,
          '${(last * .5).round()} / $last',
        );
        await t.dragFrom(plot.center, Offset(-plot.width * .28, 0));
        await t.pumpAndSettle();
        final step = int.parse(
          t.widget<Text>(by('report-index')).data!.split(' ').first,
        );
        expect(step, lessThan(last ~/ 2));
        await click(t, 'report-start');
        final start = replay.report.turnStart(step);
        expect(t.widget<Text>(by('report-index')).data, '$start / $last');
        await t.ensureVisible(by('report-go'));
        await t.pumpAndSettle();
        await click(t, 'report-go');
        expect(t.widget<Slider>(by('replay-slider')).value, start);
        await click(t, 'replay-branch');
        expect(find.text('从第 $start 步推演'), findsOneWidget);
        await tapText(t, '取消');
        await click(t, 'replay-report');
        await back(t);
        expect(t.widget<Slider>(by('replay-slider')).value, start);
        expect(t.takeException(), isNull);
      },
    );
  }
}
