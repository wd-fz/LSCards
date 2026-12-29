import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/battle_effects.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/stock.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/battle/selection.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/settings.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

PlaySession formation() => PlaySession.sandbox(base, position());

MatchState position() {
  Piece unit(int id, Side owner, String key, int slot) =>
      Piece.deploy(id, owner, base.rules[key], slot, fresh: false);
  return MatchState(
    phase: Phase.battle,
    turn: 10,
    nextUid: 11,
    rng: 11,
    a: Commander(
      faction: 'tide',
      credits: 10,
      capacity: 10,
      hand: ['tide.salvo', 'tide.guard', 'tide.medic', 'tide.otter'],
      deck: ['tide.tern'],
    ),
    b: Commander(
      faction: 'ridge',
      credits: 8,
      capacity: 8,
      hand: ['ridge.puma'],
      deck: ['ridge.sniper'],
    ),
    pieces: [
      unit(1, Side.a, 'tide.hq', 1),
      unit(2, Side.b, 'ridge.hq', 1),
      unit(3, Side.b, 'ridge.engineer', 0),
      unit(4, Side.b, 'ridge.howitzer', 2),
      unit(5, Side.b, 'ridge.basalt', 3),
      unit(6, Side.a, 'tide.marines', 0).copyWith(lane: Lane.front),
      unit(7, Side.a, 'tide.eel', 1).copyWith(lane: Lane.front),
      unit(8, Side.a, 'tide.coast', 0),
      unit(9, Side.a, 'tide.tern', 2),
      unit(10, Side.a, 'tide.night', 3),
    ],
  );
}

BattleEffects currentEffect(WidgetTester t) => t
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(BattleBoard),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((p) => p.painter)
    .whereType<BattleEffects>()
    .single;

// A surface which cannot finish a frame without explicit intervention.
// Player input must still work and presentation can always fall back.
class _HeldFrame implements BattlePlayback {
  Completer<bool>? pending;
  int starts = 0;

  @override
  PlaybackPass? play(BattleCue cue, Duration duration) {
    starts++;
    pending = Completer<bool>();
    return (shown: pending!.future, prepared: false);
  }

  @override
  void stop() {
    if (pending?.isCompleted == false) pending!.complete(true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('表面不可用时同一段动画交还 Flutter，只响一次，快进和退出取消读回', (t) async {
    final surface = _HeldFrame();
    final d = AnimationDirector(const TestVSync())..playback = surface;
    final cues = <BattleCue>[];
    const hit = GameEvent(EventType.damage, target: 2, value: 3);
    final action = d.play(const [hit], null, onEffect: cues.add);
    expect(cues, hasLength(1));
    expect(d.locked, isTrue);
    await t.pump(const Duration(seconds: 1));
    expect(d.progress, 0);
    surface.pending!.complete(false);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(d.progress, inExclusiveRange(0.0, 1.0));
    expect(cues, hasLength(1));
    d.skip();
    await action;
    expect(d.locked, isFalse);
    final chain = d.play(const [hit, hit], null);
    d.next();
    await t.pump();
    expect(surface.starts, 3);
    expect(d.locked, isTrue);
    d.dispose();
    await chain;
    expect(surface.pending!.isCompleted, isTrue);
  });

  testWidgets('动画仍在准备时接收下一次真实拖动，总部被击毁才等到收尾完成', (t) async {
    final initial = position();
    final game = PlaySession.sandbox(
      base,
      initial.copyWith(
        pieces: [
          for (final p in initial.pieces)
            if (p.uid == 2) p.copyWith(health: 1) else p,
        ],
      ),
    );
    final data = MemoryStore();
    await data.put('sound', 'off');
    await mount(
      t,
      BattleScreen(session: game, pack: base),
      data: await GameResources.load(base, data),
      viewport: const Size(1280, 800),
    );
    final surface = _HeldFrame();
    final board = t.widget<BattleBoard>(find.byType(BattleBoard));
    board.director.playback = surface;
    await dragTo(t, 'unit-8', 'unit-3', settle: false);
    await t.pump();
    expect(board.director.locked, isTrue);
    final first = surface.pending!;
    final revision = game.view!.revision;
    await dragTo(t, 'unit-7', 'unit-2', settle: false);
    await t.pump();
    expect(game.view!.revision, revision + 1);
    expect(game.finished, isTrue);
    expect(first.isCompleted, isTrue);
    await t.pump(const Duration(seconds: 4));
    expect(by('final-result'), findsNothing);
    await t.tapAt(const Offset(430, 300));
    await t.pump();
    expect(surface.pending!.isCompleted, isFalse);
    for (var i = 0; i < 12 && board.director.locked; i++) {
      surface.pending!.complete(true);
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(by('final-result'), findsOneWidget);
  });

  testWidgets('对手决策和交还行动权不等待演出，第一下就能操作', (t) async {
    final game = formation();
    final data = MemoryStore();
    await data.put('sound', 'off');
    await mount(
      t,
      BattleScreen(session: game, pack: base),
      data: await GameResources.load(base, data),
      viewport: const Size(1280, 800),
    );
    final surface = _HeldFrame();
    BattleBoard board() => t.widget<BattleBoard>(find.byType(BattleBoard));
    board().director.playback = surface;
    final turn = game.view!.turn;
    await t.tap(by('end-turn'));
    await t.pump();
    expect(game.botTurn, isTrue);
    for (var i = 0; i < 30 && game.botTurn; i++) {
      await t.pump(const Duration(milliseconds: 280));
    }
    await t.pump();
    expect(game.view!.turn, greaterThan(turn));
    expect(game.botTurn, isFalse);
    expect(board().interactive, isTrue);
    expect(board().director.locked, isTrue);
    final held = surface.pending!;
    await t.tap(by('unit-1'));
    await t.pump();
    expect(held.isCompleted, isTrue);
    expect(board().director.locked, isFalse);
    expect(board().input.reading, isNotNull);
    await t.pumpAndSettle();
  });

  for (final mode in ['standard', 'quick', 'instant', 'skip']) {
    testWidgets('总部被击毁先播放最后一击，结算不靠固定延时 · $mode', (t) async {
      final input = position();
      final game = PlaySession.sandbox(
        base,
        input.copyWith(
          pieces: [
            for (final p in input.pieces)
              if (p.uid == 2) p.copyWith(health: 1) else p,
          ],
        ),
      );
      final store = MemoryStore();
      await store.put('sound', 'off');
      await store.put('animation', mode);
      final notices = <bool>[];
      await mount(
        t,
        BattleScreen(session: game, pack: base, onFinalAnimation: notices.add),
        data: await GameResources.load(base, store),
        viewport: const Size(1280, 800),
      );
      await dragTo(t, 'unit-7', 'unit-2', settle: false);
      await t.pump();
      expect(game.finished, isTrue);
      expect(game.view!.winner, Side.a);
      if (mode != 'instant') {
        expect(by('final-result'), findsNothing);
        final board = t.widget<BattleBoard>(find.byType(BattleBoard));
        expect(board.interactive, isFalse);
        expect(notices, [true]);
        expect(find.textContaining('最后一击'), findsWidgets);
        expect(by('action-guide'), findsNothing);
        expect(by('waiting'), findsNothing);
        expect(find.textContaining('获胜'), findsNothing);
        if (mode == 'skip') {
          await t.tap(by('skip'));
        } else {
          for (var i = 0; i < 30 && board.director.cue?.lethal != true; i++) {
            await t.pump(const Duration(milliseconds: 50));
          }
          expect(currentEffect(t).cue.lethal, isTrue);
          expect(currentEffect(t).cue.sound, BattleSound.breach);
          await t.pump(Duration(milliseconds: mode == 'quick' ? 180 : 370));
          expect(by('final-result'), findsNothing);
          expect(by('unit-2'), findsOneWidget);
          if (mode == 'standard') await capture(t, 'fx-final-breach');
        }
      }
      await t.pumpAndSettle();
      expect(notices, [true, false]);
      expect(by('final-result'), findsOneWidget);
      expect(find.byType(BattleBoard), findsNothing);
      if (mode == 'standard') {
        await t.tap(find.text('战报'));
        await t.pumpAndSettle();
        expect(find.textContaining('甲方获胜'), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('手机联机连发两次攻击，第二次击毁总部会取代旧动画，播完才回房', (t) async {
    final s = position();
    final controller = MatchController.sandbox(
      base,
      s.copyWith(
        pieces: [
          for (final u in s.pieces) u.uid == 2 ? u.copyWith(health: 1) : u,
        ],
      ),
    );
    addTearDown(controller.close);
    final guest = PlaySession.online(base, controller, Side.b);
    final room = ValueNotifier(false);
    addTearDown(room.dispose);
    final notices = <bool>[];
    final store = MemoryStore();
    await store.put('sound', 'off');
    await mount(
      t,
      ValueListenableBuilder(
        valueListenable: room,
        builder: (_, back, child) => back ? const Text('联机房间') : child!,
        child: BattleScreen(
          session: guest,
          pack: base,
          onFinalAnimation: (active) {
            notices.add(active);
            room.value = !active;
          },
        ),
      ),
      data: await GameResources.load(base, store),
      viewport: const Size(390, 844),
    );

    final director = t.widget<BattleBoard>(find.byType(BattleBoard)).director;
    expect(
      (await controller.dispatch(Side.a, const Attack(6, 3))).accepted,
      isTrue,
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 32));
    expect(director.locked, isTrue);
    expect(
      (await controller.dispatch(Side.a, const Attack(7, 2))).accepted,
      isTrue,
    );
    await t.pump();
    expect(guest.finished, isTrue);
    expect(guest.view!.winner, Side.a);
    expect(notices, [true]);
    expect(find.text('最后一击'), findsOneWidget);
    expect(find.text('联机房间'), findsNothing);
    for (var i = 0; i < 30 && director.cue?.lethal != true; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(director.cue?.lethal, isTrue);
    expect(director.cue?.event.target, 2);
    await t.pump(const Duration(milliseconds: 370));
    expect(by('unit-2'), findsOneWidget);
    expect(by('action-guide'), findsNothing);
    expect(by('friend-wait'), findsNothing);
    await capture(t, 'fx-final-phone');
    await t.pumpAndSettle();
    expect(notices, [true, false]);
    expect(find.text('联机房间'), findsOneWidget);
    expect(find.byType(BattleBoard), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('直接把总部防御设为零也演出末击，非致命削弱不会标为终局', (t) async {
    final pieces = position().pieces;
    final home = pieces.firstWhere((p) => p.uid == 2);
    BattleCue cue(int delta) => BattleCue.visible(
      GameEvent(EventType.buff, target: home.uid, defense: delta),
      pieces,
      base.rules,
      Side.a,
    );
    expect(cue(1 - home.health).lethal, isFalse);
    final lethal = cue(-home.health);
    expect(lethal.lethal, isTrue);
    expect(lethal.sound, BattleSound.breach);
    expect(cue(-home.health - 1).lethal, isTrue);
  });

  testWidgets('长按兵种图标也会打开完整卡面', (t) async {
    await mount(
      t,
      BattleScreen(session: formation(), pack: base),
      viewport: const Size(390, 844),
    );
    await t.longPress(
      find.descendant(of: by('unit-4'), matching: find.byType(BranchBadge)),
    );
    await t.pumpAndSettle();
    expect(by('inspect-dialog-ridge.howitzer'), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    final zoom = find.descendant(
      of: by('enlarged-card'),
      matching: find.byType(BattleCardWidget),
    );
    expect(t.widget<BattleCardWidget>(zoom).inspected?.uid, 4);
    await capture(t, 'unit-zoom');
    await click(t, 'enlarged-card');
    expect(by('card-zoom'), findsNothing);
  });

  for (final (viewport, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 2.0),
    (Size(390, 844), 1.0),
    (Size(844, 390), 1.0),
    (Size(1280, 800), 1.0),
  ]) {
    testWidgets('战场底部兵种剪影与攻防、行动费互不遮挡 · $viewport × $scale', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final game = formation();
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: viewport,
      );
      await capture(t, 'unit-types-${viewport.width.round()}');
      for (final piece in game.view!.pieces) {
        final tile = by('unit-${piece.uid}');
        expect(tile, findsOneWidget);
        expect(
          find.descendant(
            of: tile,
            matching: find.text(base.name(piece.cardId)),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: tile, matching: find.text('HQ')),
          findsNothing,
        );
      }
      for (final (id, kind) in [
        (4, '火炮'),
        (5, '坦克'),
        (6, '步兵'),
        (7, '坦克'),
        (8, '火炮'),
        (9, '战斗机'),
        (10, '轰炸机'),
      ]) {
        final unit = by('unit-$id');
        final label = find.descendant(
          of: unit,
          matching: find.byType(BranchBadge),
        );
        final branch = t.widget<BranchBadge>(label);
        expect(base.lookup('kind.${branch.kind.name}'), kind);
        expect(
          find.descendant(of: unit, matching: find.text(kind)),
          findsNothing,
        );
        final cost = find.descendant(
          of: unit,
          matching: find.byType(OperationBadge),
        );
        expect(label, findsOneWidget);
        final rect = t.getRect(label);
        expect(rect.height, greaterThanOrEqualTo(12));
        expect(rect.intersect(t.getRect(unit)), rect);
        final stats = find.descendant(
          of: unit,
          matching: find.byType(FieldStat),
        );
        expect(stats, findsNWidgets(2));
        expect(rect.left, greaterThan(t.getRect(stats.first).right));
        expect(rect.right, lessThan(t.getRect(stats.last).left));
        expect(rect.center.dx, closeTo(t.getCenter(unit).dx, .01));
        expect(rect.top, greaterThan(t.getRect(cost).bottom));
        expect(t.getRect(cost).right, lessThan(rect.center.dx));
      }
      final tank = by('unit-5');
      final armor = find.descendant(
        of: tank,
        matching: find.byIcon(Icons.security),
      );
      final attack = find
          .descendant(of: tank, matching: find.byType(FieldStat))
          .first;
      expect(
        t.getBottomLeft(armor).dy,
        lessThanOrEqualTo(t.getTopLeft(attack).dy),
      );
      await click(t, 'unit-9');
      expect(
        find.descendant(
          of: by('inspect-dialog-tide.tern'),
          matching: find.text(base.name('tide.tern')),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: by('unit-9'),
          matching: find.text(base.name('tide.tern')),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: by('unit-9'), matching: find.byType(BranchBadge)),
        findsOneWidget,
      );
      await capture(t, 'unit-focus-${viewport.width.round()}');
      expect(t.takeException(), isNull);
    });
  }

  for (final phone in [false, true]) {
    testWidgets('五种兵种通过实际拖放触发对应弹道和音效 · ${phone ? '手机' : '桌面'}', (t) async {
      final store = MemoryStore();
      await store.put('sound', 'off');
      final game = formation();
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        data: await GameResources.load(base, store),
        viewport: phone ? const Size(390, 844) : const Size(1280, 800),
      );
      for (final (actor, target, sound) in [
        (6, 3, BattleSound.rifle),
        (7, 2, BattleSound.cannon),
        (8, 5, BattleSound.howitzer),
        (9, 4, BattleSound.strafe),
        (10, 5, BattleSound.dive),
      ]) {
        final view = game.view!;
        expect(
          view.legal.whereType<Attack>().any(
            (a) => a.unit == actor && a.target == target,
          ),
          isTrue,
          reason: '$actor → $target',
        );
        await dragTo(t, 'unit-$actor', 'unit-$target', settle: false);
        await t.pump();
        final board = t.widget<BattleBoard>(find.byType(BattleBoard));
        // A bomber may trigger its own ability before the attack event.
        for (
          var i = 0;
          i < 12 && board.director.event?.type != EventType.attack;
          i++
        ) {
          await t.pump(const Duration(milliseconds: 80));
        }
        final fx = currentEffect(t);
        expect(fx.cue.sound, sound);
        expect(fx.target, isNotNull);
        expect(fx.origin, isNotNull);
        await t.pump(Duration(milliseconds: (fx.cue.durationMs * .47).round()));
        await capture(t, 'fx-${phone ? "phone" : "desk"}-${sound.file}');
        await t.pumpAndSettle();
        expect(board.director.cue, isNull);
        expect(game.view!.revision, view.revision + 1);
        expect(t.takeException(), isNull);
      }
    });
  }

  testWidgets('抵挡、修复、状态、推进及离场可在连锁中跳过，关闭动画只播放一次重点提示', (t) async {
    final d = AnimationDirector(t);
    addTearDown(d.dispose);
    final input = BattleInput((_) {});
    final view = PlayerView.project(
      position(),
      Side.a,
      const [],
      rules: base.rules,
    );
    await mount(
      t,
      Scaffold(
        body: BattleBoard(
          pack: base,
          view: view,
          input: input,
          director: d,
          interactive: false,
        ),
      ),
      viewport: const Size(640, 310),
    );
    final effects = <BattleSound?>[];
    const events = [
      GameEvent(EventType.damage, target: 5, value: 0),
      GameEvent(EventType.damage, target: 1, value: 0, code: 'immune'),
      GameEvent(EventType.immunity, target: 8, value: 1),
      GameEvent(EventType.heal, target: 8, value: 2),
      GameEvent(EventType.heal, target: 9, value: 1),
      GameEvent(EventType.buff, target: 7, value: 1, defense: 2),
      GameEvent(EventType.link, source: 8, target: 7, value: 2),
      GameEvent(EventType.pin, target: 4, value: 3),
      GameEvent(EventType.suppress, target: 5),
      GameEvent(EventType.reveal, side: Side.b),
      GameEvent(
        EventType.deploy,
        side: Side.a,
        source: 11,
        slot: 0,
        cardId: 'tide.otter',
      ),
      GameEvent(EventType.advance, source: 11, slot: 2, side: Side.a),
      GameEvent(EventType.capture, source: 11, side: Side.a),
      GameEvent(EventType.recall, target: 11),
      GameEvent(EventType.attack, source: 8, target: 2),
      GameEvent(EventType.damage, target: 2, value: 4),
      GameEvent(EventType.death, source: 3),
    ];
    Future<void> play(bool instant) => d.play(
      events,
      view,
      from: view,
      rules: base.rules,
      instant: instant,
      onEffect: (cue) => effects.add(cue.sound),
    );
    final done = play(false);
    for (final e in events) {
      await t.pump();
      expect(d.event, same(e), reason: '${e.type} after ${d.event?.type}');
      final ms = d.cue!.durationMs;
      await t.pump(Duration(milliseconds: ms ~/ 2));
      if (e == events.first) {
        expect(find.text('抵挡'), findsOneWidget);
        expect(find.text('−0'), findsNothing);
      }
      if (e.type == EventType.death) {
        d.skip();
        await t.pump();
      } else {
        await t.pump(Duration(milliseconds: ms - ms ~/ 2 + 1));
      }
      expect(t.takeException(), isNull);
    }
    await done;
    expect(
      effects,
      containsAll([
        BattleSound.ricochet,
        BattleSound.tracks,
        BattleSound.breach,
      ]),
    );
    expect(effects.where((s) => s == BattleSound.repair), hasLength(1));
    effects.clear();
    await play(true);
    expect(effects, [BattleSound.howitzer]);
    expect(d.locked, isFalse);
    await t.pumpWidget(const SizedBox.shrink());
    input.dispose();
  });

  testWidgets('音量跨牌桌保存，静音不重置音量', (t) async {
    final store = MemoryStore();
    final data = await GameResources.load(base, store);
    await mount(
      t,
      const Scaffold(body: GameSettings()),
      data: data,
      viewport: const Size(390, 650),
    );
    expect(data.initial.volume, 1);
    await t.tap(by('fx-volume'));
    await t.pumpAndSettle();
    expect((await Desk.read(base, store)).volume, .5);
    await click(t, 'switch-sound');
    expect(by('fx-volume'), findsNothing);
    final muted = await Desk.read(base, store);
    expect(muted.sound, isFalse);
    expect(muted.volume, .5);
  });
}
