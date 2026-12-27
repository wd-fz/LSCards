import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/battle/status.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/editor/effect_dialog.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart' show press, enter;
import 'harness.dart';

MatchState table(List<String> hand) => MatchState(
  a: Commander(
    faction: 'river',
    credits: 8,
    capacity: 8,
    hand: hand,
    deck: ['river.lock'],
  ),
  b: Commander(faction: 'ridge', hand: ['ridge.relay']),
  phase: Phase.battle,
  turn: 9,
  nextUid: 4,
  rng: 17,
  pieces: [
    Piece.deploy(1, Side.a, base.rules['river.hq'], 0, fresh: false),
    Piece.deploy(2, Side.b, base.rules['ridge.hq'], 0, fresh: false),
    Piece.deploy(3, Side.b, base.rules['ridge.guard'], 1, fresh: false),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('转换牌与衍生牌有独立插画，五张可构筑牌能显示完整说明', (t) async {
    final cards = base.rules.cards.values
        .where((c) => base.style(c.id).art == 'convert.webp')
        .toList();
    expect(cards.where((c) => c.collectible), hasLength(5));
    expect(cards.map((c) => base.style(c.id).index).toSet(), hasLength(9));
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
      viewport: const Size(1140, 638),
    );
    await capture(t, 'convert-faces');
    expect(t.takeException(), isNull);
  });

  for (final vp in [const Size(390, 844), const Size(844, 390)]) {
    final w = vp.width.toInt();
    testWidgets('$w 拖动后手选，取消零扣费，点击牌不打出，确认只付费一次', (t) async {
      final session = PlaySession.sandbox(
        base,
        table(['river.barter', 'river.lock', 'pine.rush']),
      );
      await mount(
        t,
        BattleScreen(session: session, pack: base),
        viewport: vp,
      );
      await click(t, 'hand-0');
      await capture(t, 'convert-detail-$w');
      if (vp.height >= vp.width) {
        expect(by('inspect-dialog-river.barter'), findsNothing);
        expect(by('inspect-convert-neutral.stock'), findsNothing);
        await t.longPress(by('hand-0'));
        await t.pumpAndSettle();
        expect(by('card-zoom'), findsOneWidget);
        await click(t, 'enlarged-card');
      } else {
        expect(by('inspect-dialog-river.barter'), findsOneWidget);
        expect(by('inspect-convert-neutral.stock'), findsOneWidget);
        await press(t, 'inspect-convert-neutral.stock');
        expect(
          t
              .widgetList<BattleCardWidget>(find.byType(BattleCardWidget))
              .any((w) => w.card.id == 'neutral.stock'),
          true,
        );
        await capture(t, 'convert-result-$w');
        await back(t);
      }
      await back(t);
      expect(session.view!.revision, 0);
      for (final cancel in [true, false]) {
        await dragTo(t, 'hand-0', 'play-field');
        expect(by('convert-choice'), findsOneWidget);
        expect(by('convert-choice-0'), findsNothing);
        expect(session.view!.me.credits, 8);
        if (cancel) {
          await capture(t, 'convert-hand-$w');
          await click(t, 'convert-cancel');
          expect(session.view!.revision, 0);
        } else {
          await click(t, 'convert-choice-2');
        }
      }
      expect(session.view!.revision, 1);
      expect(session.view!.me.credits, 7);
      expect(session.view!.hand, ['river.lock', 'neutral.stock', 'river.lock']);
      expect(by('convert-choice'), findsNothing);
    });
  }

  testWidgets('工坊按名称或 ID 搜索，战场不允许选择指令，改为手牌后可用衍生指令', (t) async {
    Effect? effect;
    await mount(
      t,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            key: const ValueKey('editor-open'),
            onPressed: () async {
              effect = await editEffect(
                context,
                base,
                card: base.rules['river.lock'],
                trigger: Trigger.deploy,
              );
            },
            child: const Text('编辑'),
          ),
        ),
      ),
    );
    await click(t, 'editor-open');
    await press(t, 'effect-type');
    await press(t, 'effect-type-${EffectType.convert.index}');
    await press(t, 'convert-into');
    await enter(t, 'convert-search', '应急物资');
    expect(by('convert-to-neutral.stock'), findsNothing);
    await enter(t, 'convert-search', '散兵');
    await press(t, 'convert-to-neutral.straggler');
    await press(t, 'convert-scope');
    await press(t, 'convert-scope-${ConvertScope.chosenHand.index}');
    await press(t, 'convert-into');
    await enter(t, 'convert-search', 'NEUTRAL.');
    await capture(t, 'convert-editor');
    await press(t, 'convert-to-neutral.stock');
    await press(t, 'apply-block');
    expect(effect!.choosesHand, isTrue);
    expect(effect!.token, 'neutral.stock');
    expect(effect!.selector.side, Allegiance.ally);
    expect(effect!.selector.target, Target.self);
  });

  testWidgets('对战记录更新单位身份，隐藏区只显示区域和数量', (t) async {
    await mount(t, const Scaffold());
    final ctx = t.element(find.byType(Scaffold));
    final g = GameEngine(base.rules);
    final s = table(['ridge.collapse']);
    final result = g.apply(s, Side.a, const Play(0, target: 3));
    final cards = <List<String>>[];
    final lines = describeEvents(
      ctx,
      base,
      g.view(s, Side.a),
      g.view(result.state, Side.a),
      [
        ...result.events,
        const GameEvent(EventType.attack, source: 3, target: 1),
        const GameEvent(
          EventType.convert,
          side: Side.b,
          code: 'deck',
          value: 2,
        ),
        const GameEvent(
          EventType.convert,
          side: Side.a,
          code: 'hand',
          value: 1,
        ),
      ],
      onLine: (e, line, ids) => cards.add(ids),
    );
    expect(cards, contains(equals(['ridge.guard', 'neutral.straggler'])));
    expect(cards, contains(equals(['neutral.straggler', 'river.hq'])));
    expect(lines.join(), contains('散兵'));
    expect(lines.last, contains('1 张手牌'));
    expect(cards.last, isEmpty);
    expect(cards[cards.length - 2], isEmpty);
  });
}
