import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/battle/showcase.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:material_ui/material_ui.dart';

import 'combat_fx_test.dart' show position;
import 'harness.dart';

PlaySession _table() {
  final s = position();
  return PlaySession.sandbox(
    base,
    s.copyWith(
      a: s.a.copyWith(
        hand: ['tide.flags', 'tide.radio', 'tide.medic', 'tide.salvo'],
        deck: ['tide.tern', 'ridge.howitzer'],
      ),
      pieces: [
        for (final p in s.pieces)
          if (p.uid == 3)
            Piece.deploy(3, Side.b, base.rules['ridge.ditch'], 0, fresh: false)
          else
            p,
      ],
    ),
  );
}

void main() {
  setUpAll(prepareUi);
  for (final screen in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('新牌落定后才提示拖动该牌 $screen', (t) async {
      final s = position();
      final game = MatchController.sandbox(
        base,
        s.copyWith(
          a: s.a.copyWith(hand: ['tide.quay'], deck: ['tide.tern']),
          pieces: s.pieces.take(2),
        ),
      );
      addTearDown(game.close);
      final session = PlaySession.online(base, game, Side.a);
      final store = MemoryStore();
      await store.put('sound', 'off');
      await mount(
        t,
        BattleScreen(session: session, pack: base),
        data: await GameResources.load(base, store),
        viewport: screen,
      );
      expect((await game.dispatch(Side.a, const Play(0))).accepted, isTrue);
      await t.pump();
      final waiting = find.text(base.lookup('ui.waitDraw')!);
      final deploy = find.text(base.lookup('ui.deployUnit')!);
      expect(session.view!.hand, ['tide.tern']);
      expect(waiting, findsOneWidget);
      expect(deploy, findsNothing);
      await t.pumpAndSettle();
      expect(waiting, findsNothing);
      expect(deploy, findsOneWidget);
    });
  }

  testWidgets('反制退回不计作抽牌，回合开始的新牌在飞行结束前不显示牌面', (t) async {
    final s = position();
    final game = MatchController.sandbox(
      base,
      s.copyWith(
        active: Side.b,
        a: s.a.copyWith(secrets: ['ridge.jam'], deck: ['tide.tern']),
      ),
    );
    addTearDown(game.close);
    final session = PlaySession.online(base, game, Side.a);
    final store = MemoryStore();
    await store.put('sound', 'off');
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      data: await GameResources.load(base, store),
      viewport: const Size(844, 390),
    );
    final director = t.widget<BattleBoard>(find.byType(BattleBoard)).director;
    final before = t.getCenter(by('hand-4'));
    expect((await game.dispatch(Side.b, const EndTurn())).accepted, isTrue);
    await t.pump();
    final v = session.view!;
    expect(v.hand, [...s.a.hand, 'ridge.jam', 'tide.tern']);
    void pending() {
      expect(director.fanOrder(v), [0, 1, 2, 3, 4]);
      expect(t.widget<Opacity>(by('arrival-4')).opacity, 1);
      expect(t.widget<Opacity>(by('arrival-5')).opacity, 0);
      expect(
        find.descendant(
          of: by('hand-5'),
          matching: find.byType(BattleCardWidget),
        ),
        findsNothing,
        reason: '没有落地的牌只能出现在飞牌层',
      );
    }

    pending();
    expect(t.getCenter(by('hand-4')), before);
    for (var i = 0; i < 10 && director.draw == null; i++) {
      director.next();
      await t.pump();
      pending();
    }
    expect(director.draw?.cards.single.face, 'tide.tern');
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(by('draw-face-0'), findsOneWidget);
    pending();
    await t.pump(const Duration(milliseconds: 540));
    pending();
    await t.pumpAndSettle();
    expect(by('draw-flight'), findsNothing);
    expect(t.widget<Opacity>(by('arrival-5')).opacity, 1);
    expect(director.fanOrder(v), v.handOrder);
  });

  testWidgets('抽到的同名牌在后续动作移位或离手时，等待的牌仍然准确', (t) async {
    final director = AnimationDirector(t);
    addTearDown(director.dispose);
    final engine = GameEngine(base.rules);
    final s = position();
    final start = s.copyWith(
      a: s.a.copyWith(
        hand: ['tide.radio', 'tide.guard', 'tide.guard'],
        deck: ['tide.guard', 'tide.guard'],
      ),
    );
    final result = engine.apply(start, Side.a, const Play(0));
    expect(result.accepted, isTrue);
    final v = engine.view(result.state, Side.a);
    director.reserveDraws(engine.view(start, Side.a), v, result.events);
    expect(director.fanOrder(v), [0, 1]);
    final shifted = result.state.copyWith(
      a: result.state.a.withoutCard(0),
      revision: v.revision + 1,
    );
    expect(director.fanOrder(engine.view(shifted, Side.a)), [0]);
    final replaced = shifted.copyWith(
      a: shifted.a.withoutCard(1).copyWith(hand: List.filled(3, 'tide.guard')),
      revision: v.revision + 2,
    );
    expect(director.fanOrder(engine.view(replaced, Side.a)), [0, 2]);
    director.skip();
    expect(director.fanOrder(engine.view(replaced, Side.a)), [0, 1, 2]);
  });

  testWidgets('对手出牌动画未结束就换回合，己方新牌只在翻面落下后进入手牌', (t) async {
    final s = position();
    final controller = MatchController.sandbox(
      base,
      s.copyWith(
        active: Side.b,
        b: s.b.copyWith(
          hand: ['tide.radio'],
          deck: ['tide.guard', 'ridge.puma'],
        ),
      ),
    );
    addTearDown(controller.close);
    final session = PlaySession.online(base, controller, Side.a);
    final store = MemoryStore();
    await store.put('sound', 'off');
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      data: await GameResources.load(base, store),
      viewport: const Size(390, 844),
    );
    final director = t.widget<BattleBoard>(find.byType(BattleBoard)).director;
    final oldPosition = t.getCenter(by('hand-3'));
    expect((await controller.dispatch(Side.b, const Play(0))).accepted, isTrue);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(director.event?.type, EventType.order);
    Finder away(int count) =>
        find.descendant(of: by('intel-away'), matching: find.text('$count'));
    expect(session.view!.opponent.handCount, 2);
    expect(away(0), findsOneWidget);
    expect(
      (await controller.dispatch(Side.b, const EndTurn())).accepted,
      isTrue,
    );
    await t.pump();
    expect(session.view!.hand.last, 'tide.tern');
    double opacity() => t.widget<Opacity>(by('arrival-4')).opacity;
    await t.pump(const Duration(milliseconds: 240));
    expect(director.event?.type, EventType.order);
    expect(opacity(), 0, reason: '抽牌还在队列里时不能提前露出新牌');
    expect(t.getCenter(by('hand-3')), oldPosition);
    for (var i = 0; i < 10 && director.draw?.mine != true; i++) {
      director.next();
      await t.pump();
      expect(opacity(), 0);
    }
    expect(director.draw?.mine, isTrue);
    expect(away(2), findsOneWidget);
    await t.pump();
    await t.pump(const Duration(milliseconds: 510));
    expect(by('draw-face-0'), findsOneWidget);
    expect(opacity(), 0);
    expect(t.getCenter(by('hand-3')), oldPosition);
    await t.pump(const Duration(milliseconds: 220));
    await t.pump(const Duration(milliseconds: 150));
    expect(opacity(), 0);
    expect(t.getCenter(by('hand-3')), isNot(oldPosition));
    await t.pumpAndSettle();
    expect(by('draw-flight'), findsNothing);
    expect(opacity(), 1);
    expect(t.getCenter(by('hand-3')), isNot(oldPosition));
  });

  for (final size in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets('手牌、部署和受伤加成直接落在各自攻防格，取消不结算 $size', (t) async {
      final game = _table();
      final w = size.width.toInt();
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: size,
      );
      final revision = game.view!.revision;
      await click(t, 'hand-0');
      expect(by('projected-attack-6'), findsOneWidget);
      expect(by('projected-defense-6'), findsOneWidget);
      expect(by('projected-attack-7'), findsNothing);
      expect(by('preview-draw-a'), findsOneWidget);
      await capture(t, 'stat-buff-$w');
      await click(t, 'dock-close');
      expect(by('preview-draw-a'), findsNothing);
      await click(t, 'hand-2');
      expect(by('projected-defense-1'), findsOneWidget);
      expect(by('projected-attack-1'), findsNothing);
      await capture(t, 'stat-heal-$w');
      await click(t, 'dock-close');
      final aim = await beginDrag(t, 'unit-6');
      await aim.moveTo(t.getCenter(by('unit-3')));
      await t.pumpAndSettle();
      expect(by('projected-attack-3'), findsOneWidget);
      expect(by('projected-defense-3'), findsOneWidget);
      expect(by('projected-defense-6'), findsOneWidget);
      await capture(t, 'stat-hurt-$w');
      await aim.cancel();
      await t.pumpAndSettle();
      expect(by('projected-attack-3'), findsNothing);
      expect(game.view!.revision, revision);
    });

    testWidgets('指令连抽两张，先翻牌再进入新手牌位置 $size', (t) async {
      final game = _table();
      final store = MemoryStore();
      await store.put('sound', 'off');
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        data: await GameResources.load(base, store),
        viewport: size,
      );
      final director = t.widget<BattleBoard>(find.byType(BattleBoard)).director;
      final gesture = await beginDrag(t, 'hand-1');
      await gesture.moveTo(t.getCenter(by('unit-3')));
      await t.pumpAndSettle();
      expect(find.textContaining('抽 2 张'), findsWidgets);
      await capture(t, 'stat-draw-${size.width.toInt()}');
      await gesture.up();
      await t.pump();
      for (var i = 0; i < 8 && director.draw == null; i++) {
        director.next();
        await t.pump();
      }
      expect(director.draw?.cards, hasLength(2));
      expect(director.event!.cardId, isNull);
      expect(game.view!.hand, hasLength(5));
      double opacity(int i) => t.widget<Opacity>(by('arrival-$i')).opacity;
      expect(opacity(3), 0);
      expect(opacity(4), 0);
      await t.pump();
      expect(by('draw-back-0'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 570));
      expect(
        t.widget<BattleCardWidget>(by('draw-face-0')).card.id,
        'tide.tern',
      );
      expect(
        t.widget<BattleCardWidget>(by('draw-face-1')).card.id,
        'ridge.howitzer',
      );
      await capture(t, 'draw-reveal-${size.width.toInt()}');
      await t.pump(const Duration(milliseconds: 500));
      expect(opacity(4), 0);
      await t.pumpAndSettle();
      expect(by('draw-flight'), findsNothing);
      expect(by('hand-3'), findsOneWidget);
      expect(by('hand-4'), findsOneWidget);
      expect(opacity(3), 1);
      expect(opacity(4), 1);
    });
  }

  testWidgets('连续两次结算抽到同名牌，手牌只为当前批次让位，跳过后全部可见', (t) async {
    final director = AnimationDirector(t);
    addTearDown(director.dispose);
    final g = GameEngine(base.rules);
    final s = position();
    PlayerView after(int draws) => g.view(
      s.copyWith(
        revision: s.revision + draws,
        a: s.a.copyWith(
          hand: [...s.a.hand, ...List.filled(draws, 'tide.guard')],
        ),
      ),
      Side.a,
    );
    final before = after(0), one = after(1), two = after(2);
    const events = [GameEvent(EventType.draw, side: Side.a)];
    final first = director.play(events, one, from: before);
    await t.pump();
    director.reserveDraws(one, two, events);
    expect(director.fanOrder(two), before.handOrder);
    expect(director.fanOrder(after(2)), before.handOrder);
    expect(director.fanOrder(two, entering: director.draw), one.handOrder);
    await t.pump(const Duration(milliseconds: 760));
    expect(director.fanOrder(two, entering: director.landing), one.handOrder);
    expect(director.fanOrder(two), before.handOrder);
    director.next();
    await first;
    expect(director.fanOrder(two), one.handOrder);
    final second = director.play(events, two, from: one);
    final three = after(3);
    director.reserveDraws(two, three, events);
    expect(director.fanOrder(three), one.handOrder);
    director.skip();
    await second;
    expect(director.fanOrder(three), three.handOrder);
    expect(director.landing, isNull);
  });

  testWidgets('相同牌按手牌索引逐批入手，跳过不隐藏旧牌或后续手牌', (t) async {
    final director = AnimationDirector(t);
    addTearDown(director.dispose);
    final g = GameEngine(base.rules);
    final s = position();
    final before = g.view(s, Side.a);
    final next = g.view(
      s.copyWith(
        a: s.a.copyWith(hand: [...s.a.hand, ...List.filled(4, 'tide.guard')]),
      ),
      Side.a,
    );
    final events = List.filled(
      4,
      const GameEvent(EventType.draw, side: Side.a),
    );
    final announced = <GameEvent>[];
    final result = director.play(
      events,
      next,
      from: before,
      onCue: announced.add,
    );
    await t.pump();
    expect(director.awaitingDraw(before, 4), isFalse);
    expect(director.awaitingDraw(next, 1), isFalse);
    expect(director.awaitingDraw(next, 7), isTrue);
    expect(director.draw!.cards.map((c) => c.index), [4, 5, 6]);
    director.next();
    await t.pump();
    expect(director.draw!.cards.single.index, 7);
    expect(director.awaitingDraw(next, 4), isFalse);
    expect(director.awaitingDraw(next, 7), isTrue);
    director.skip();
    await result;
    expect(announced, events);
    expect(director.awaitingDraw(next, 7), isFalse);
    expect(director.draw, isNull);
    await director.play(events, next, from: before, instant: true);
    await director.play(events, next, from: before, reduce: true);
    expect(director.awaitingDraw(next, 4), isFalse);
    expect(director.locked, isFalse);
  });

  testWidgets('对方抽牌始终朝下，满手牌溢出不占入手位置', (t) async {
    final director = AnimationDirector(t);
    addTearDown(director.dispose);
    final before = _table().view!;
    await mount(
      t,
      Scaffold(
        body: CardShowcase(director: director, pack: base, viewer: Side.a),
      ),
    );
    const events = [GameEvent(EventType.draw, side: Side.b)];
    final result = director.play(events, before, from: before);
    await t.pump();
    await t.pump(const Duration(milliseconds: 280));
    expect(by('draw-back-0'), findsOneWidget);
    expect(find.byType(BattleCardWidget), findsNothing);
    expect(director.draw!.cards.single.face, isNull);
    director.skip();
    await result;
    await t.pump();
    expect(by('draw-flight'), findsNothing);
    for (final side in Side.values) {
      final overflow = director.play(
        [GameEvent(EventType.overdraw, side: side, cardId: 'tide.tern')],
        before,
        from: before,
      );
      await t.pump();
      await t.pump(Duration(milliseconds: side == Side.a ? 500 : 270));
      expect(find.text('手牌已满'), findsOneWidget);
      expect(director.draw!.cards.single.index, isNull);
      expect(by('draw-face-0'), side == Side.a ? findsOneWidget : findsNothing);
      director.skip();
      await overflow;
      await t.pump();
    }
  });
}
