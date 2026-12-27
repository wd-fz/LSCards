import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/cards/faction_mark.dart';
import 'package:lscards/ui/cards/stock.dart';
import 'package:lscards/ui/cards/insignia.dart';
import 'package:lscards/ui/cards/rule_text.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  setUpAll(prepareUi);

  testWidgets('战斗词条和触发时机用粗体，效果正文及导出内容保持原文', (t) async {
    const sample = '闪击 · 重甲 2\n部署 · 一个友军获得守护。\n亡计 · 抽 1 张牌。';
    await mount(
      t,
      Scaffold(
        body: Builder(
          builder: (context) => cardRules(
            context,
            sample,
            style: const TextStyle(fontWeight: FontWeight.w400),
          ),
        ),
      ),
    );
    final rich = t
        .widgetList<Text>(find.byType(Text))
        .singleWhere((t) => t.textSpan?.toPlainText() == sample);
    final parts = (rich.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(
      parts
          .where((s) => s.style?.fontWeight == FontWeight.w700)
          .map((s) => s.text),
      ['闪击', '重甲 2', '部署', '守护', '亡计'],
    );
    expect(
      parts.where((s) => s.style == null).map((s) => s.text).join(),
      contains('抽 1 张牌'),
    );
    expect(rich.textSpan!.toPlainText(), sample);
    expect(t.takeException(), isNull);
  });

  testWidgets('四档军衔和无底色的粗体效果词条', (t) async {
    const ids = [
      'ridge.sniper',
      'ember.howitzer',
      'frost.sledge',
      'ember.formation',
    ];
    final cards = ids.map((id) => base.rules[id]).toList();
    expect(cards.map((c) => c.rarity), Rarity.values);
    await mount(
      t,
      Scaffold(
        backgroundColor: Stock.leather,
        body: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final card in cards)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 300,
                      height: 420,
                      child: BattleCardWidget(
                        key: ValueKey(card.id),
                        card: card,
                        pack: base,
                        tilt: false,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      base.lookup('rarity.${card.rarity.name}')!,
                      style: heading(26, color: Stock.ivory),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(1280, 580),
    );
    for (final card in cards) {
      final text = t
          .widgetList<Text>(
            find.descendant(of: by(card.id), matching: find.byType(Text)),
          )
          .singleWhere(
            (w) => w.textSpan?.toPlainText() == base.description(card.id),
          );
      expect(text.style!.fontWeight, FontWeight.w400);
      final runs = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(runs.any((s) => s.style?.fontWeight == FontWeight.w700), isTrue);
      for (final run in runs) {
        expect(run.style?.backgroundColor, isNull);
        expect(run.style?.background, isNull);
      }
    }
    await capture(t, 'rank-lineup');
  });

  testWidgets('十国支援牌均有独立插画，指令和反制使用叹号和问号', (t) async {
    final cards =
        base.rules.cards.values
            .where(
              (c) =>
                  base.beforeRally!.rules.cards.containsKey(c.id) &&
                  !base.beforeSupport!.rules.cards.containsKey(c.id),
            )
            .toList()
          ..sort(
            (a, b) => base.style(a.id).index.compareTo(base.style(b.id).index),
          );
    expect(cards, hasLength(20));
    expect(kindIcon(CardKind.order), Icons.priority_high_rounded);
    expect(kindIcon(CardKind.counter), Icons.question_mark_rounded);
    await mount(
      t,
      Scaffold(
        backgroundColor: Stock.leather,
        body: Center(
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final card in cards)
                SizedBox(
                  width: 240,
                  height: 336,
                  child: BattleCardWidget(card: card, pack: base, tilt: false),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(1296, 1424),
    );
    expect(t.takeException(), isNull);
    await capture(t, 'support-lineup');
  });

  if (const bool.fromEnvironment('CAPTURE')) {
    for (final id in [
      'ridge.guard',
      'ridge.repair',
      'ridge.howitzer',
      'ridge.redoubt',
      'river.twins',
    ]) {
      testWidgets('capture print for $id', (t) async {
        await mount(
          t,
          Scaffold(
            backgroundColor: Tone.ground,
            body: Center(
              child: SizedBox(
                width: 420,
                height: 420 / BattleCardWidget.ratio,
                child: BattleCardWidget(
                  card: base.rules[id],
                  pack: base,
                  tilt: false,
                ),
              ),
            ),
          ),
          viewport: const Size(452, 618),
        );
        await capture(t, 'card-${id.split('.').last}');
      });
    }
  }

  testWidgets(
    'every branch has its own stencil and appropriate printed values',
    (t) async {
      const ids = [
        'river.twins',
        'ridge.howitzer',
        'tide.fog',
        'reef.dart',
        'pine.silver',
        'tide.salvo',
        'dune.pit',
        'tide.hq',
      ];
      final cards = ids.map((id) => base.rules[id]).toList();
      expect(cards.map((c) => c.kind), unorderedEquals(CardKind.values));
      final view = Scaffold(
        backgroundColor: Tone.ground,
        body: Center(
          child: Wrap(
            spacing: 18,
            runSpacing: 18,
            children: [
              for (final card in cards)
                SizedBox(
                  width: 261,
                  height: 360,
                  child: BattleCardWidget(
                    key: ValueKey(card.id),
                    card: card,
                    pack: base,
                    tilt: false,
                  ),
                ),
            ],
          ),
        ),
      );
      await mount(t, view, viewport: const Size(1134, 774));
      for (final card in cards) {
        Finder within(Finder finder) =>
            find.descendant(of: by(card.id), matching: finder);
        expect(within(find.text(base.name(card.id))), findsOneWidget);
        final crest = within(find.byType(FactionMark));
        expect(t.widget<FactionMark>(crest).faction, card.faction);
        expect(
          within(
            find.byWidgetPredicate(
              (w) =>
                  w is CustomPaint &&
                  w.painter is RankMark &&
                  (w.painter as RankMark).rarity == card.rarity,
            ),
          ),
          card.collectible ? findsOneWidget : findsNothing,
        );
        final mark = within(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is BranchMark,
          ),
        );
        expect(
          (t.widget<CustomPaint>(mark).painter as BranchMark).kind,
          card.kind,
        );
        expect(
          within(find.byType(FieldStat)),
          findsNWidgets(card.kind.isUnit ? 3 : 1),
        );
        expect(
          within(find.byType(OperationBadge)),
          card.kind.isUnit ? findsOneWidget : findsNothing,
        );
      }
      expect(t.takeException(), isNull);
      await capture(t, 'field-prints');
    },
  );
}
