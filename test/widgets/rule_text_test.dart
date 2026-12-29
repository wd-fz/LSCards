import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/rule_source.dart';
import 'package:lscards/ui/editor/source_editor.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  final text = File('docs/examples/buoy.json').readAsStringSync().trim();
  Future<void> pause(WidgetTester t) async {
    // Flutter batches consecutive edits into one undo operation.
    await t.pump(const Duration(milliseconds: 650));
    await t.pumpAndSettle();
  }

  for (final width in [320.0, 1280.0]) {
    testWidgets('规则文本保留撤销记录，切换预览、旋转和整理格式后仍能恢复 $width', (t) async {
      await mount(t, const Scaffold(), viewport: Size(width, 700));
      final card = base.rules.cards.values
          .firstWhere((c) => c.kind == CardKind.infantry)
          .copyWith(abilities: const []);
      final result = editSource(t.element(find.byType(Scaffold)), base, card);
      await t.pumpAndSettle();
      await pause(t);
      String current() =>
          t.widget<TextField>(control('source-input')).controller!.text;
      expect(current(), '[]');
      final padded = '  $text  ';
      await enter(t, 'source-input', padded);
      await pause(t);
      await press(t, 'source-format');
      await pause(t);
      expect(current(), text);
      if (width < 430) {
        await press(t, 'source-preview');
        await press(t, 'source-rule-0');
      }
      await press(t, 'source-undo');
      expect(current(), padded);
      t.view.physicalSize = Size(width < 430 ? 1120 : 320, 790);
      await t.pumpAndSettle();
      await press(t, 'source-undo');
      expect(current(), '[]');
      await press(t, 'source-redo');
      expect(current(), padded);
      await press(t, 'source-redo');
      expect(current(), text);
      await press(t, 'source-apply');
      expect(RuleSource.encode((await result)!), text);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('误碰遮罩、系统返回或点关闭都会保护未应用的规则，未改动时直接退出', (t) async {
    await mount(t, const Scaffold(), viewport: const Size(390, 844));
    final c = t.element(find.byType(Scaffold));
    final card = base.rules.cards.values.firstWhere(
      (c) => c.kind == CardKind.infantry,
    );
    final result = editSource(c, base, card);
    await t.pumpAndSettle();
    await enter(t, 'source-input', '[{');
    await t.tapAt(const Offset(2, 2));
    await t.pumpAndSettle();
    expect(find.text('放弃修改'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(control('source-input')).controller!.text, '[{');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('放弃修改'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await press(t, 'source-close');
    await t.tap(find.text('放弃修改'));
    await t.pumpAndSettle();
    expect(await result, isNull);
    final unchanged = editSource(c, base, card);
    await t.pumpAndSettle();
    await press(t, 'source-close');
    expect(find.text('放弃修改'), findsNothing);
    expect(await unchanged, isNull);
    expect(t.takeException(), isNull);
  });
}
