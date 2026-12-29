import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/advanced.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/rule_source.dart';
import 'package:lscards/ui/editor/abilities.dart';
import 'package:lscards/ui/editor/effect_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';
import '../../tool/test_archives.dart' show testArchive;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  final pack = KPack.decode(
    testArchive('mods/deepshawn.kpack').readAsBytesSync(),
  );
  late CardDraft draft;

  Future<void> studio(
    WidgetTester t,
    Size viewport, {
    String id = 'china.t34',
  }) async {
    draft = CardDraft.load(pack, id);
    await mount(
      t,
      Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: StatefulBuilder(
              builder: (c, write) => Abilities(
                draft: draft,
                pack: pack,
                onChanged: (d) => write(() => draft = d),
              ),
            ),
          ),
        ),
      ),
      viewport: viewport,
    );
  }

  testWidgets('所有专用效果拆解后逐步打开并应用，参数不丢失', (t) async {
    await mount(
      t,
      const Scaffold(body: SizedBox.shrink()),
      viewport: const Size(360, 640),
    );
    final c = t.element(find.byType(Scaffold));
    var cards = 0;
    for (final card in pack.rules.cards.values) {
      final list = AdvancedRules.expand(card.maneuver);
      if (list == null) continue;
      cards++;
      final next = card.copyWith(removeManeuver: true, abilities: list);
      for (final a in list) {
        for (final (i, e) in a.effects.indexed) {
          final value = editEffect(
            c,
            pack,
            card: next,
            trigger: a.trigger,
            effect: e,
            previous: i > 0,
            granted: a.granted,
          );
          await t.pumpAndSettle(const Duration(milliseconds: 250));
          expect(t.takeException(), isNull, reason: '${card.id} ${e.type}');
          expect(
            t.widget<FilledButton>(control('apply-block')).onPressed,
            isNotNull,
            reason: card.id,
          );
          await t.tap(control('apply-block'));
          await t.pumpAndSettle(const Duration(milliseconds: 250));
          expect((await value)?.toJson(), e.toJson(), reason: card.id);
        }
      }
    }
    expect(cards, 121);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('窄屏能从预览及错误返回代码，横屏软键盘弹出后仍可改错', (t) async {
    await studio(t, const Size(390, 844));
    await press(t, 'pattern-open');
    await press(t, 'pattern-accumulate');
    await press(t, 'source-open');
    final field = t.widget<TextField>(control('source-input'));
    final text = field.controller!.text;
    final c = t.element(control('source-input'));
    final controller = field.controller!;
    expect(field.style?.fontFamily, 'HarborSans');
    final highlighted = controller.buildTextSpan(
      context: c,
      withComposing: false,
      style: field.style,
    );
    expect(highlighted.toPlainText(), text);
    expect(
      highlighted.children!.map((s) => s.style?.color).toSet().length,
      greaterThan(2),
    );
    final composing = text.indexOf('补给');
    controller.value = controller.value.copyWith(
      composing: TextRange(start: composing, end: composing + 2),
    );
    final ime = controller.buildTextSpan(context: c, withComposing: true);
    expect(ime.toPlainText(), text);
    controller.clearComposing();
    final positions = RuleLocations();
    RuleSource.parse(text, locations: positions);
    await press(t, 'source-preview');
    await press(t, 'source-rule-1');
    expect(field.controller!.selection.extentOffset, positions.locate('2'));
    final duplicate = text.replaceFirst(
      '"trigger"',
      '"trigger":"deploy", "trigger"',
    );
    await enter(t, 'source-input', duplicate);
    expect(find.textContaining('重复出现'), findsOneWidget);
    expect(t.widget<FilledButton>(control('source-apply')).onPressed, isNull);
    await press(t, 'source-jump');
    expect(
      field.controller!.selection.extentOffset,
      duplicate.indexOf('"trigger"', duplicate.indexOf('"trigger"') + 1),
    );
    t.view.physicalSize = const Size(844, 390);
    t.view.viewInsets = const FakeViewPadding(bottom: 245);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final malformed = text.replaceFirst(']', '}');
    await enter(t, 'source-input', malformed);
    await capture(t, 'rules-keyboard');
    expect(control('source-jump').hitTestable(), findsOneWidget);
    await press(t, 'source-jump');
    expect(field.controller!.selection.extentOffset, text.indexOf(']'));
    await enter(t, 'source-input', text);
    await press(t, 'source-apply');
    expect(RuleSource.encode(draft.card.abilities), text);
    expect(t.takeException(), isNull);
  });

  for (final size in const [
    Size(320, 568),
    Size(390, 844),
    Size(844, 390),
    Size(1280, 800),
  ]) {
    testWidgets('模板搜索、筛选、公式、限次与文本往返 $size', (t) async {
      await studio(t, size);
      final suffix = size.width.toInt();
      await press(t, 'pattern-open');
      await capture(t, 'recipes-$suffix');
      await enter(t, 'recipe-query', '前线扩建');
      await press(t, 'pattern-front');
      expect(draft.card.abilities, hasLength(1));
      await press(t, 'effect-0-0');
      await press(t, 'formula-amount');
      await enter(t, 'formula-factor', '3');
      await enter(t, 'formula-divisor', '2');
      await enter(t, 'formula-offset', '-1');
      await enter(t, 'formula-sample', '6');
      await capture(t, 'formula-$suffix');
      expect(find.text(' =   8'), findsOneWidget);
      await press(t, 'metric-filter');
      await press(t, 'filter-kind');
      await press(t, 'filter-kind-${CardKind.infantry.index + 1}');
      await capture(t, 'filter-$suffix');
      await press(t, 'filter-apply');
      await press(t, 'formula-apply');
      await press(t, 'apply-block');
      final amount = draft.card.abilities.single.effects.first.amountFrom!;
      expect(amount.evaluate(6), 8);
      expect(amount.where!.kind, CardKind.infantry);
      expect(amount.where!.lane, Lane.front);
      await press(t, 'branch-0');
      await press(t, 'branch-limit');
      await press(t, 'branch-limit-1');
      await enter(t, 'branch-uses', '2');
      await press(t, 'apply-block');
      expect(draft.card.abilities.single.limit, RepeatLimit.perUnit);
      expect(draft.card.abilities.single.uses, 2);
      await press(t, 'source-open');
      expect(t.getSize(control('source-status')).height, lessThan(26));
      await capture(t, 'rules-$suffix');
      final original = RuleSource.encode(draft.card.abilities);
      await enter(
        t,
        'source-input',
        original.replaceFirst('"divisor": 2', '"divisor": 0'),
      );
      expect(t.widget<FilledButton>(control('source-apply')).onPressed, isNull);
      await enter(
        t,
        'source-input',
        original.replaceFirst('"divisor": 2', '"divisor": 3'),
      );
      await press(t, 'source-apply');
      expect(draft.card.abilities.single.effects.first.amountFrom!.divisor, 3);
      expect(draft.card.id, 'china.t34');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('草稿中新建的计数能在条件中直接引用，不混入同名特性', (t) async {
    await studio(t, const Size(390, 844));
    await press(t, 'pattern-open');
    await press(t, 'pattern-accumulate');
    await press(t, 'effect-0-0');
    await enter(t, 'effect-key', '新设航道');
    await press(t, 'apply-block');
    await press(t, 'check-a1');
    await press(t, 'check-key-names');
    await capture(t, 'names-390');
    await press(t, 'check-key-use-新设航道');
    await press(t, 'apply-block');
    expect(draft.card.abilities.last.checks.single.key, '新设航道');
    await press(t, 'branch-0');
    await press(t, 'branch-skill-names');
    expect(find.text('新设航道'), findsNothing);
    await press(t, 'branch-skill-use-补给');
    await press(t, 'apply-block');
    expect(t.takeException(), isNull);
  });

  testWidgets('长期效果可改为一次，副本改动与原有词条独立保存', (t) async {
    await studio(t, const Size(390, 844), id: 'china.longWar');
    await press(t, 'special-expand');
    await press(t, 'pattern-open');
    await press(t, 'pattern-long');
    await press(t, 'branch-1');
    await press(t, 'lifetime');
    await press(t, 'lifetime-1');
    await press(t, 'stack-limit');
    await press(t, 'stack-limit-0');
    await press(t, 'apply-block');
    expect(draft.card.abilities.last.lifetime, Lifetime.next);
    expect(draft.card.abilities.last.stackLimit, 1);
    await press(t, 'pattern-open');
    await press(t, 'pattern-refit');
    await press(t, 'effect-2-0');
    await press(t, 'adjust');
    await press(t, 'adjust-attack-enable');
    await enter(t, 'adjust-attack', '2');
    await capture(t, 'copy-390');
    await press(t, 'adjust-apply');
    await press(t, 'apply-block');
    final effect = draft.card.abilities.last.effects.single;
    expect(effect.adjust!.attack, 2);
    expect(effect.adjust!.cost, -1);
    expect(effect.zone, Zone.both);
    expect(effect.match!.kind, CardKind.infantry);
    expect(t.takeException(), isNull);
  });
}
