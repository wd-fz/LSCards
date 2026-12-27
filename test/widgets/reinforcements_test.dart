import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('五组主盟转换牌与黄尾截击机均有独立插画和卡面', (t) async {
    final cards = base.rules.cards.values
        .where((c) => base.style(c.id).art == 'shift.webp')
        .toList();
    expect(cards.where((c) => c.collectible), hasLength(15));
    expect(cards.map((c) => base.style(c.id).index).toSet(), hasLength(16));
    await mount(
      t,
      Scaffold(
        backgroundColor: Tone.ground,
        body: Center(
          child: Wrap(
            spacing: 12,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: [
              for (final card in cards)
                SizedBox(
                  width: 212,
                  height: 294,
                  child: BattleCardWidget(pack: base, card: card, tilt: false),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(916, 1256),
    );
    await capture(t, 'reinforcements');
    expect(t.takeException(), isNull);
  });

  testWidgets('整批转换零等待，按区域合并音效和提示，快进与减少动态保留单次音效', (t) async {
    final director = AnimationDirector(t);
    addTearDown(director.dispose);
    const events = [
      GameEvent(EventType.convert, source: 3, side: Side.a, code: 'unit'),
      GameEvent(EventType.convert, source: 4, side: Side.a, code: 'unit'),
      GameEvent(EventType.convert, side: Side.a, code: 'hand', value: 2),
      GameEvent(EventType.convert, side: Side.a, code: 'hand', value: 1),
      GameEvent(EventType.convert, side: Side.b, code: 'deck', value: 2),
    ];
    final sounds = <BattleSound?>[];
    void record(BattleCue cue) => sounds.add(cue.sound);
    await director.play(events, null, onEffect: record);
    expect(director.locked, false);
    expect(director.conversions!.units, {3, 4});
    expect(director.conversions!.zones, {
      (Side.a, 'hand'): 3,
      (Side.b, 'deck'): 2,
    });
    expect(sounds, [BattleSound.convert, BattleSound.shuffle]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(director.conversions, isNotNull);
    await t.pump(const Duration(milliseconds: 180));
    expect(director.conversions, isNull);
    await director.play(events, null, quick: true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    expect(director.conversions, isNull);
    for (final instant in [false, true]) {
      sounds.clear();
      await director.play(
        events,
        null,
        instant: instant,
        reduce: !instant,
        onEffect: record,
      );
      expect(sounds, [BattleSound.convert]);
      expect(director.conversions, isNull);
    }
    await director.play(events, null);
    director.skip();
    expect(director.conversions, isNull);
  });

  Future<PlaySession> open(WidgetTester t, String id, Size vp) async {
    final store = MemoryStore();
    await store.put('sound', 'off');
    final lessons = await TrainingLesson.load(base, store);
    final session = lessons.singleWhere((l) => l.id == id).start();
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      data: await GameResources.load(base, store),
      viewport: vp,
    );
    return session;
  }

  AnimationDirector active(WidgetTester t) =>
      t.widget<BattleBoard>(find.byType(BattleBoard)).director;

  for (final vp in [const Size(390, 844), const Size(1080, 720)]) {
    final w = vp.width.toInt();
    testWidgets('$w 同时照亮两翼，扫光未结束可从第一次拖动直接开火', (t) async {
      final session = await open(t, 'cloudbreak', vp);
      await dragTo(t, 'hand-0', 'unit-4', settle: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 184));
      expect(session.view!.revision, 1);
      expect(active(t).event!.type, EventType.order);
      expect(active(t).conversions!.units, {4, 5});
      expect(by('conversion-sweep'), findsOneWidget);
      expect(session.view!.piece(4)!.cardId, 'neutral.straggler');
      await capture(t, 'conversion-board-$w');
      final fire = await beginDrag(t, 'unit-3');
      expect(active(t).conversions, isNull);
      expect(by('conversion-sweep'), findsNothing);
      await releaseOn(t, fire, 'unit-2', settle: false);
      await t.pump();
      expect(session.view!.revision, 2);
      expect(session.solved, true);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('铁塔工团一批改造两张牌，提示仍在时可以直接部署', (t) async {
    final store = MemoryStore();
    await store.put('sound', 'off');
    final session = PlaySession.sandbox(
      base,
      MatchState(
        a: Commander(
          faction: 'ridge',
          credits: 7,
          capacity: 7,
          hand: ['forge.refit'],
          deck: ['ridge.guard', 'ridge.puma'],
        ),
        b: Commander(faction: 'tide'),
        phase: Phase.battle,
        turn: 6,
        nextUid: 3,
        rng: 54,
        pieces: [
          Piece.deploy(1, Side.a, base.rules['ridge.hq'], 0, fresh: false),
          Piece.deploy(2, Side.b, base.rules['tide.hq'], 0, fresh: false),
        ],
      ),
    );
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      data: await GameResources.load(base, store),
      viewport: const Size(844, 390),
    );
    await dragTo(t, 'hand-0', 'play-field', settle: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(active(t).conversions!.zones, {(Side.a, 'deck'): 2});
    expect(by('conversion-deck'), findsOneWidget);
    expect(session.view!.hand, ['forge.gray', 'forge.gray']);
    await capture(t, 'conversion-deck');
    await dragTo(t, 'hand-1', 'cell-2-1', settle: false);
    await t.pump();
    expect(session.view!.revision, 2);
    expect(session.view!.piece(3)!.cardId, 'forge.gray');
    expect(active(t).conversions, isNull);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('手牌提示只带公开区域和数量，点刚转换的牌直接查看结果', (t) async {
    final session = await open(t, 'barter', const Size(390, 844));
    await dragTo(t, 'hand-0', 'play-field');
    await t.tap(by('convert-choice-1'));
    await t.pump();
    for (var i = 0; i < 12 && session.view!.revision == 0; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(const Duration(milliseconds: 100));
    expect(active(t).conversions!.zones, {(Side.a, 'hand'): 1});
    expect(by('convert-choice'), findsNothing);
    expect(by('conversion-hand'), findsOneWidget);
    await capture(t, 'conversion-hand');
    expect(session.view!.hand.first, 'neutral.stock');
    await click(t, 'hand-0');
    expect(by('inspect-dialog-neutral.stock'), findsNothing);
    final changed = t.widget<BattleCardWidget>(
      find.descendant(
        of: by('hand-0'),
        matching: find.byType(BattleCardWidget),
      ),
    );
    expect(changed.selected, isTrue);
    expect(changed.card.id, 'neutral.stock');
    expect(active(t).conversions, isNull);
    expect(session.view!.revision, 1);
    await back(t);
  });
}
