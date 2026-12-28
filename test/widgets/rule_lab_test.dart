import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:lscards/ui/editor/abilities.dart';
import 'package:lscards/ui/editor/rule_lab.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('直接试算未保存的草稿，撤回或关闭都不覆盖工作台', (t) async {
    await boot(t, viewport: const Size(390, 844));
    await editCopy(t);
    final hash = currentPack(t).rulesHash;
    await press(t, 'new-card');
    await enter(t, 'edit-title', '烽火观测所');
    await press(t, 'choice-effects');
    await press(t, 'advanced-open');
    await press(t, 'pattern-front');
    await press(t, 'lab-open');
    expect(
      find.descendant(
        of: find.byType(RuleLabDialog),
        matching: find.text('规则试算'),
      ),
      findsOneWidget,
    );
    await press(t, 'lab-run');
    expect(find.textContaining('输入 0'), findsWidgets);
    await press(t, 'lab-undo');
    await press(t, 'lab-settings');
    await press(t, 'lab-front');
    await press(t, 'lab-front-1');
    await press(t, 'lab-apply');
    await press(t, 'lab-run');
    expect(find.textContaining('输入 1'), findsWidgets);
    await capture(t, 'lab-390');
    await press(t, 'lab-undo');
    expect(find.textContaining('输入 1'), findsNothing);
    await press(t, 'lab-redo');
    expect(find.textContaining('输入 1'), findsWidgets);
    await press(t, 'lab-close');
    // Same draft, but no match state or undo history crosses the dialog.
    await press(t, 'lab-open');
    expect(find.textContaining('输入 1'), findsNothing);
    await press(t, 'lab-run');
    expect(find.textContaining('输入 1'), findsWidgets);
    await press(t, 'lab-close');
    expect(
      t
          .widget<Abilities>(find.byType(Abilities))
          .draft
          .card
          .abilities
          .single
          .effects,
      hasLength(2),
    );
    expect(currentPack(t).rulesHash, hash);
    expect(t.takeException(), isNull);
  });
  for (final size in const [Size(320, 568), Size(844, 390), Size(1280, 800)]) {
    testWidgets('设置场面、切换行动方并重置 $size', (t) async {
      final d = CardDraft.newUnit(base, '港口维护队');
      final card = d.card.copyWith(
        abilities: [
          Ability(Trigger.deploy, const [
            Effect(EffectType.mark, key: '检修', amount: 1),
            Effect(
              EffectType.draw,
              amountFrom: Formula(Metric.marks, key: '检修'),
            ),
          ]),
        ],
      );
      final pack = d.copyWith(card: card).apply(base, '');
      final board = trialBoard(pack, card.id, base);
      await mount(
        t,
        Scaffold(
          body: RuleLabDialog(
            source: pack,
            testId: card.id,
            board: board,
            fallback: base,
          ),
        ),
        viewport: size,
      );
      await press(t, 'lab-settings');
      await capture(t, 'lab-setup-${size.width.toInt()}');
      await enter(t, 'lab-mark-检修', '2');
      await enter(t, 'lab-credits', '21');
      await enter(t, 'lab-their-lost', '8');
      await enter(t, 'lab-their-mark-检修', '5');
      await press(t, 'lab-apply');
      await press(t, 'lab-run');
      expect(find.textContaining('输入 3'), findsWidgets);
      await capture(t, 'lab-${size.width.toInt()}');
      final column = control('lab-column');
      final scroll = t.widget<ListView>(column).controller!;
      await t.dragUntilVisible(
        find.text('检修 × 5'),
        column,
        const Offset(0, -250),
        maxIteration: 10,
      );
      await t.pumpAndSettle();
      expect(find.text('检修 × 5'), findsOneWidget);
      expect(find.text('已阵亡数 · 8'), findsOneWidget);
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      await press(t, 'lab-end');
      expect(find.textContaining('敌方行动'), findsOneWidget);
      await press(t, 'lab-reset');
      expect(find.textContaining('己方行动'), findsOneWidget);
      expect(find.textContaining('输入 3'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
