import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/desk.dart';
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
