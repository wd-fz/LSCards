import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/ui/battle/status.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/deck_builder/collection.dart';
import 'package:lscards/ui/deck_builder/keyword_filter.dart';
import 'package:lscards/ui/editor/abilities.dart';
import 'package:lscards/ui/editor/effect_dialog.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  test('词条取规则值，筛选按交集，精确匹配情报和重甲', () {
    final cards = base.rules.cards.values.where((c) => c.collectible);
    for (final t in Trait.values.where((t) => !t.runtimeOnly)) {
      if (t == Trait.armor || t == Trait.resistance) continue;
      expect(
        cards.where(KeywordFilter(traits: {t}).matches),
        isNotEmpty,
        reason: t.name,
      );
    }
    expect(
      cards.where(const KeywordFilter(traits: {Trait.veteran}).matches),
      hasLength(3),
    );
    expect(cards.where(const KeywordFilter(exile: true).matches), hasLength(5));
    expect(cards.where(const KeywordFilter(ramp: true).matches), hasLength(20));
    expect(
      cards.where(const KeywordFilter(disrupt: true).matches),
      hasLength(10),
    );
    expect(
      cards
          .where(const KeywordFilter(disrupt: true, intel: 1).matches)
          .single
          .id,
      'frost.thinice',
    );
    expect(
      cards.where(const KeywordFilter(ramp: true, intel: 1).matches).single.id,
      'reef.airbridge',
    );
    expect(
      const KeywordFilter(ramp: true).matches(base.rules['dune.fuel']),
      isFalse,
    );
    expect(
      cards
          .where(
            const KeywordFilter(sweep: true, traits: {Trait.salvage}).matches,
          )
          .single
          .id,
      'forge.scrap',
    );
    expect(
      const KeywordFilter(
        intel: 2,
        exile: true,
      ).matches(base.rules['reef.albatross']),
      isTrue,
    );
    expect(
      const KeywordFilter(intel: 1).matches(base.rules['reef.albatross']),
      isFalse,
    );
    expect(
      const KeywordFilter(armor: 2).matches(base.rules['ridge.winch']),
      isFalse,
    );
    expect(
      const KeywordFilter(armor: 2).matches(base.rules['forge.expedition']),
      isTrue,
    );
    expect(
      const KeywordFilter(traits: {Trait.covert, Trait.ambush})
          .matches(base.rules['dusk.ferryman']),
      isFalse,
    );
  });

  testWidgets('收缴记录可追溯到被击毁的卡牌，复制牌单独显示费用与标记', (t) async {
    final replay = ReplayTimeline.verify(
      base,
      MatchLog.decode(File('docs/replays/v1.8.0.txt').readAsStringSync()),
    );
    final before = replay.view(85, Side.b), after = replay.view(86, Side.b);
    final copies = after.hand
        .map((id) => base.rules[id])
        .where((c) => c.traits.contains(Trait.captured))
        .toList();
    expect(copies, hasLength(2));
    await mount(
      t,
      Scaffold(
        body: Center(
          child: Wrap(
            children: [
              for (final c in copies)
                SizedBox(
                  width: 200,
                  height: 280,
                  child: BattleCardWidget(pack: base, card: c, tilt: false),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(560, 360),
    );
    final seen = <String>[];
    describeEvents(
      t.element(find.byType(Scaffold)),
      base,
      before,
      after,
      replay.events(86),
      onLine: (e, text, cards) {
        if (e.type == EventType.salvage) {
          expect(cards, hasLength(1));
          expect(text, contains(base.name(cards.single)));
          seen.add(cards.single);
        }
      },
    );
    expect(seen, copies.map((c) => RuleBook.printId(c.id)));
    await capture(t, 'captured');
    expect(t.takeException(), isNull);
  });

  for (final atlas in ['rally', 'interdiction']) {
    testWidgets('二十张独立卡面按阵营配对排序 $atlas', (t) async {
      final cards =
          base.rules.cards.values
              .where((c) => base.style(c.id).art == '$atlas.webp')
              .toList()
            ..sort(
              (a, b) =>
                  base.style(a.id).index.compareTo(base.style(b.id).index),
            );
      expect(cards, hasLength(20));
      expect(cards.map((c) => base.style(c.id).index).toSet(), hasLength(20));
      await mount(
        t,
        Scaffold(
          backgroundColor: Tone.ground,
          body: Center(
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final c in cards)
                  SizedBox(
                    width: 240,
                    height: 336,
                    child: BattleCardWidget(pack: base, card: c, tilt: false),
                  ),
              ],
            ),
          ),
        ),
        viewport: const Size(1040, 1776),
      );
      expect(t.takeException(), isNull);
      await capture(t, atlas);
    });
  }

  for (final viewport in [
    const Size(390, 844),
    const Size(1100, 740),
    const Size(844, 390),
  ]) {
    testWidgets('组牌筛选群解、收缴与流亡，取消不改变结果 $viewport', (t) async {
      await mount(
        t,
        Scaffold(
          body: Collection(
            pack: base,
            deck: Deck('筛选', 'ridge', [], ally: 'forge'),
            add: (_) {},
            remove: (_) {},
            inspect: (_) {},
          ),
        ),
        viewport: viewport,
      );
      Future<void> tap(String key) async {
        await t.ensureVisible(by(key));
        await t.pumpAndSettle();
        await click(t, key);
      }

      await tap('keyword-filter');
      expect(find.text('奋战'), findsWidgets);
      expect(by('keyword-ramp'), findsOneWidget);
      await tap('keyword-salvage');
      await tap('keyword-sweep');
      await capture(t, 'filters-${viewport.width.toInt()}');
      await tap('apply-keywords');
      List<String> visible() => t
          .widgetList<BattleCardWidget>(find.byType(BattleCardWidget))
          .map((w) => w.card.id)
          .toList();
      expect(visible(), ['forge.scrap']);
      await tap('keyword-filter');
      await t.tap(find.text('清空').last);
      await t.pumpAndSettle();
      await t.tap(find.text('取消').last);
      await t.pumpAndSettle();
      expect(visible(), ['forge.scrap']);
      await tap('keyword-filter');
      await t.tap(find.text('清空').last);
      await t.pumpAndSettle();
      await tap('keyword-exile');
      await tap('armor-1');
      await tap('armor-1');
      await tap('apply-keywords');
      expect(visible(), ['forge.expedition']);
      await tap('keyword-filter');
      await tap('armor--1');
      await tap('armor--1');
      await tap('apply-keywords');
      expect(visible(), containsAll(['forge.expedition', 'dune.strider']));
      await tap('keyword-filter');
      await t.tap(find.text('清空').last);
      await t.pumpAndSettle();
      await tap('keyword-ramp');
      await tap('apply-keywords');
      expect(
        visible(),
        unorderedEquals([
          'ridge.freight',
          'forge.furnace',
          'ridge.tunnel',
          'forge.casters',
        ]),
      );
      await tap('keyword-filter');
      await tap('keyword-ramp');
      await tap('keyword-disrupt');
      await tap('apply-keywords');
      expect(
        visible(),
        unorderedEquals(['ridge.demolition', 'forge.cablecut']),
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('工坊可快速添加老兵、全体齐射和按攻击力消灭', (t) async {
    CardDraft? changed;
    await mount(
      t,
      Scaffold(
        body: Abilities(
          draft: CardDraft.newUnit(base, '试制部队'),
          pack: base,
          onChanged: (draft) => changed = draft,
        ),
      ),
      viewport: const Size(390, 844),
    );
    for (final (name, type) in [
      ('veteran', EffectType.promote),
      ('barrage', EffectType.barrage),
      ('destroy', EffectType.destroy),
    ]) {
      await click(t, 'ability-add');
      await t.ensureVisible(by('quick-$name'));
      await t.pumpAndSettle();
      await click(t, 'quick-$name');
      final ability = changed!.card.abilities.single;
      expect(ability.effects.single.type, type);
      if (type == EffectType.promote) {
        expect(ability.trigger, Trigger.kill);
      } else {
        expect(ability.effects.single.selector.target, Target.allEnemies);
      }
    }
  });

  testWidgets('工坊重新打开和保存齐射、消灭、老兵和摧毁指挥点槽的目标与数值', (t) async {
    for (final id in [
      'dune.sandwall',
      'ridge.fault',
      'tide.kestrel',
      'ridge.demolition',
    ]) {
      final c = base.rules[id];
      final ability = c.abilities.first;
      final original = ability.effects.first;
      Effect? result;
      await mount(
        t,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await editEffect(
                  context,
                  base,
                  effect: original,
                  card: c,
                  trigger: ability.trigger,
                );
              },
              child: const Text('编辑'),
            ),
          ),
        ),
        viewport: const Size(390, 844),
      );
      await t.tap(find.text('编辑'));
      await t.pumpAndSettle();
      await click(t, 'apply-block');
      expect(result?.toJson(), original.toJson(), reason: id);
      expect(t.takeException(), isNull);
    }
  });
}
