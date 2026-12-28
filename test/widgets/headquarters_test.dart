import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/replay.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:material_ui/material_ui.dart';

import '../../tool/simulate.dart' show duel;
import 'harness.dart';

MatchState lastHit(String id, {String? counter, int slot = 1}) {
  const a = Side.a, b = Side.b;
  final rules = base.rules;
  final ground = rules[id].kind.isGround;
  Piece unit(int uid, Side owner, String card, int index) =>
      Piece.deploy(uid, owner, rules[card], index, fresh: false);
  final guards = [
    'ridge.engineer',
    'ridge.basalt',
    'ridge.reserve',
    'ridge.howitzer',
  ];
  return MatchState(
    phase: Phase.battle,
    turn: 16,
    nextUid: 12,
    rng: 62,
    a: Commander(
      faction: 'china',
      capacity: 12,
      credits: 11,
      hand: ['china.sunset', 'tide.salvo', 'china.sabre'],
      deck: ['china.partisan'],
    ),
    b: Commander(
      faction: 'ridge',
      capacity: 9,
      credits: 9,
      secrets: [?counter],
      hand: ['ridge.puma'],
      deck: ['ridge.reserve'],
    ),
    pieces: [
      unit(1, a, 'china.hq', 0).copyWith(health: counter == null ? 14 : 1),
      unit(2, b, 'ridge.hq', slot).copyWith(health: 1),
      unit(
        3,
        a,
        id,
        ground ? 0 : 1,
      ).copyWith(lane: ground ? Lane.front : Lane.support),
      for (final (i, other) in guards.indexed)
        unit(4 + i, b, other, i >= slot ? i + 1 : i),
      unit(8, a, 'china.katyusha', ground ? 1 : 2),
      unit(9, a, 'china.northeast', ground ? 1 : 0).copyWith(lane: Lane.front),
    ],
  );
}

Future<GameResources> settings([Motion speed = Motion.standard]) async {
  final store = MemoryStore();
  await store.put('sound', 'off');
  await store.put('animation', speed.name);
  return GameResources.load(base, store);
}

Future<BattleBoard> advanceToFall(WidgetTester t) async {
  await t.pump();
  final board = t.widget<BattleBoard>(find.byType(BattleBoard));
  for (var i = 0; i < 140 && board.director.cue?.finale != true; i++) {
    expect(by('final-result'), findsNothing);
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pump();
  expect(by('hq-fall'), findsOneWidget);
  return board;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ReplayTimeline replay;
  setUpAll(() async {
    await prepareUi(expanded: true);
    replay = ReplayTimeline.verify(base, await duel(base, 0));
  });
  for (final (id, screen, slot) in const [
    ('china.sabre', Size(390, 844), 2),
    ('china.katyusha', Size(844, 390), 0),
    ('tide.eel', Size(1280, 800), 4),
    ('tide.tern', Size(320, 568), 0),
    ('tide.night', Size(844, 390), 2),
    ('china.sunset', Size(390, 844), 1),
  ]) {
    testWidgets('击毁总部后才展示结算页 $id · $screen', (t) async {
      final order = base.rules[id].kind == CardKind.order;
      final session = PlaySession.sandbox(
        base,
        lastHit(order ? 'tide.marines' : id, slot: slot),
      );
      await mount(
        t,
        BattleScreen(session: session, pack: base),
        viewport: screen,
        data: await settings(),
      );
      await dragTo(t, order ? 'hand-0' : 'unit-3', 'unit-2', settle: false);
      final board = await advanceToFall(t);
      expect(session.finished, isTrue);
      expect(board.director.cue!.card?.id, id);
      expect(board.director.cue!.event.target, 2);
      expect(
        t.widget<BattleBoard>(find.byType(BattleBoard)).interactive,
        isFalse,
      );
      final revision = session.view!.revision;
      await t.pump(const Duration(milliseconds: 465));
      final center = t.getCenter(find.byType(BattleBoard));
      expect((center - t.getCenter(by('unit-2'))).distance, lessThan(15));
      expect(by('action-guide'), findsNothing);
      expect(by('battle-menu'), findsNothing);
      await capture(t, 'hq-$id-strike');
      await t.pump(const Duration(milliseconds: 340));
      await capture(t, 'hq-$id-blast');
      await t.pump(const Duration(milliseconds: 480));
      expect(t.widget<BattleCardWidget>(by('unit-2')).burn, 1);
      expect(t.widget<BattleCardWidget>(by('unit-1')).burn, 0);
      expect(by('final-result'), findsNothing);
      await capture(t, 'hq-$id-smoke');
      await t.pumpAndSettle();
      expect(by('hq-fall'), findsNothing);
      expect(find.text('胜利'), findsOneWidget);
      expect(session.view!.revision, revision);
      expect(t.takeException(), isNull);
    });
  }
  for (final skip in [true, false]) {
    testWidgets('远端攻击被反制弹回，快速动画后回到联机结算 · 跳过 $skip', (t) async {
      final controller = MatchController.sandbox(
        base,
        lastHit('tide.eel', counter: 'china.tooth'),
      );
      addTearDown(controller.close);
      final session = PlaySession.online(base, controller, Side.b);
      await mount(
        t,
        BattleScreen(
          session: session,
          pack: base,
          roomResult: () => const Text('房间结算'),
        ),
        data: await settings(Motion.quick),
      );
      await controller.dispatch(Side.a, const Attack(3, 2));
      final board = await advanceToFall(t);
      expect(board.director.cue!.event.target, 1);
      expect(board.director.cue!.kind, CardKind.counter);
      await t.pump(const Duration(milliseconds: 295));
      await capture(t, 'hq-counter');
      expect(find.text('房间结算'), findsNothing);
      if (skip) {
        await t.tap(by('skip-finale'));
      } else {
        await t.pump(const Duration(milliseconds: 650));
      }
      await t.pump();
      await t.pump();
      expect(find.text('房间结算'), findsOneWidget);
      expect(controller.revision, 1);
      expect(controller.winner, Side.b);
      expect(t.takeException(), isNull);
    });
  }
  for (final instant in [true, false]) {
    testWidgets('瞬时和减少动态不等待终局镜头 · 瞬时 $instant', (t) async {
      if (!instant) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      final session = PlaySession.sandbox(
        base,
        lastHit('tide.eel', counter: 'china.tooth'),
      );
      await mount(
        t,
        BattleScreen(pack: base, session: session),
        data: await settings(instant ? Motion.instant : Motion.standard),
      );
      await dragTo(t, 'unit-3', 'unit-2', settle: false);
      await t.pump();
      await t.pump();
      expect(by('hq-fall'), findsNothing);
      expect(find.text('战败'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('总部碎裂和胜负音效依次触发一次，跳过和瞬时模式不补播碎裂', (t) async {
    final d = AnimationDirector(t);
    addTearDown(d.dispose);
    final s = lastHit('tide.eel');
    final result = GameEngine(base.rules).apply(s, Side.a, const Attack(3, 2));
    final view = PlayerView.project(
      result.state,
      Side.b,
      const [],
      rules: base.rules,
    );
    final sounds = <BattleSound?>[];
    Future<void> play({bool instant = false}) => d.play(
      [result.events.last],
      view,
      from: view,
      rules: base.rules,
      instant: instant,
      onCollapse: (_) => sounds.add(BattleSound.wreck),
      onEffect: (cue) => sounds.add(cue.sound),
    );
    final done = play();
    await t.pump();
    await t.pump(const Duration(milliseconds: 640));
    expect(sounds, isEmpty);
    await t.pump(const Duration(milliseconds: 20));
    expect(sounds, [BattleSound.wreck]);
    await t.pumpAndSettle();
    await done;
    expect(sounds, [BattleSound.wreck, BattleSound.defeat]);
    sounds.clear();
    final skipped = play();
    await t.pump();
    d.skip();
    await skipped;
    await play(instant: true);
    expect(sounds, [BattleSound.defeat]);
  });
  testWidgets('回放自动播放最后一击，可中途跳帧且不再显示残影', (t) async {
    await mount(
      t,
      ReplayScreen(pack: base, timeline: replay, startAt: replay.length - 2),
      data: await settings(),
    );
    await t.tap(by('replay-play'));
    await t.pump();
    final board = await advanceToFall(t);
    expect(board.director.cue!.event.side, replay.winner);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(board.director.locked, isFalse);
    expect(by('hq-fall'), findsNothing);
    final uid = replay
        .events(replay.length - 1)
        .singleWhere((e) => e.type == EventType.victory)
        .target!;
    await click(t, 'replay-next');
    await click(t, 'replay-next');
    expect(t.widget<BattleCardWidget>(by('unit-$uid')).burn, 1);
    await click(t, 'replay-prev');
    expect(t.widget<BattleCardWidget>(by('unit-$uid')).burn, 0);
    expect(t.takeException(), isNull);
  });
}
