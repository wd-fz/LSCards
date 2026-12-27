import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/friends/hub.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  for (final viewport in const [
    Size(360, 640),
    Size(740, 360),
    Size(1280, 800),
  ]) {
    testWidgets('friend hub and offline history at $viewport', (t) async {
      await boot(t, viewport: viewport);
      await t.ensureVisible(by('home-room.title'));
      await click(t, 'home-room.title');
      expect(find.byType(FriendHub), findsOneWidget);
      expect(find.text('局域网'), findsOneWidget);
      await capture(t, 'friends-${viewport.width.toInt()}');
      await t.enterText(by('friend-code'), 'bad');
      await t.ensureVisible(by('friend-join'));
      await click(t, 'friend-join');
      expect(find.text('请填写 10 位邀请码。'), findsOneWidget);
      await click(t, 'friend-history');
      expect(find.text('还没有已结束的好友对局。'), findsOneWidget);
      await back(t);
      await back(t);
      expect(by('home-start'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('好友先确认时，后手已经勾选的牌和正在看的大图保持不变', (t) async {
    final controller = MatchController.start(
      base,
      Lineup(
        a: Deck.starter(base.rules, 'tide', '甲'),
        b: Deck.starter(base.rules, 'ridge', '乙'),
        seed: 107,
        mode: MatchMode.online,
      ),
    );
    addTearDown(controller.close);
    final guest = PlaySession.online(base, controller, controller.active.other);
    await mount(
      t,
      BattleScreen(session: guest, pack: base),
      viewport: const Size(844, 390),
    );
    expect(by('mulligan-4'), findsOneWidget);
    expect(find.text('等待好友换牌'), findsNothing);
    await click(t, 'mulligan-1');
    await click(t, 'mulligan-4');
    await capture(t, 'simultaneous');
    await t.longPress(by('mulligan-2'));
    await t.pumpAndSettle();
    expect(by('enlarged-card'), findsOneWidget);
    await controller.dispatch(controller.active, Mulligan([2]));
    await t.pumpAndSettle();
    expect(by('enlarged-card'), findsOneWidget);
    await click(t, 'enlarged-card');
    expect(find.byIcon(Icons.sync), findsNWidgets(3));
    await click(t, 'mulligan-go');
    expect(controller.revision, 2);
    expect((controller.log.actions.last.action as Mulligan).indices, [1, 4]);
    expect(guest.view!.phase, Phase.battle);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'guest confirms first and enters battle when both seats confirm',
    (t) async {
      Deck deck(String nation) =>
          Deck.starter(base.rules, nation, base.name(nation));
      final controller = MatchController.start(
        base,
        Lineup(
          a: deck('tide'),
          b: deck('ridge'),
          seed: 107,
          mode: MatchMode.online,
        ),
      );
      addTearDown(controller.close);
      final guest = PlaySession.online(base, controller, Side.b);
      final store = MemoryStore();
      await store.put('sound', 'off');
      await mount(
        t,
        BattleScreen(session: guest, pack: base, rematch: const Text('下一场邀请')),
        data: await GameResources.load(base, store),
      );
      expect(guest.view!.side, Side.b);
      expect(controller.revision, 0);
      expect(guest.botTurn, isFalse);
      expect(t.widget<FilledButton>(by('mulligan-go')).onPressed, isNotNull);
      await click(t, 'mulligan-toggle-0');
      await click(t, 'mulligan-go');
      expect(by('opening-confirmed'), findsOneWidget);
      expect(by('mulligan-go'), findsNothing);
      expect(controller.revision, 0);
      expect(
        (await controller.dispatch(Side.a, Mulligan([0]))).accepted,
        isTrue,
      );
      await t.pumpAndSettle();
      expect(by('opening-confirmed'), findsNothing);
      expect(controller.revision, 2);
      expect(by('friend-wait'), findsOneWidget);
      await controller.dispatch(Side.a, const EndTurn());
      await t.pump();
      expect(by('end-turn'), findsOneWidget);
      expect(by('skip'), findsOneWidget);
      await t.tap(by('end-turn'));
      await t.pump();
      expect(controller.revision, 4);
      expect(guest.active, Side.a);
      await controller.dispatch(Side.a, const Resign());
      await t.pumpAndSettle();
      expect(find.text('胜利'), findsOneWidget);
      expect(find.text('下一场邀请'), findsOneWidget);
      expect(guest.review().winner, Side.b);
      expect(t.takeException(), isNull);
    },
  );
}
