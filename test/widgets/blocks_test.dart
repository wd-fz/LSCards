import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/ui/editor/block_studio.dart';
import 'package:lscards/ui/editor/script_editor.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  const desktop = Size(1280, 800);
  const phone = Size(390, 844);
  const sample = '''// 岸防电台
fn 频率(强度: int) -> int {
  return max(1, 强度 * 2);
}

on deploy {
  let 脉冲 = 频率(2);
  add(me, "信道", 脉冲);
  for 对手 in enemies {
    if 对手.attack > 2 {
      damage(对手, 1);
    }
  }
}''';

  Future<void> open(
    WidgetTester t, {
    Size size = desktop,
    String source = '',
    CardKind? kind = CardKind.infantry,
    ScriptTrial? trial,
  }) => mount(
    t,
    ScriptEditor(
      pack: base,
      book: base.rules,
      kind: kind,
      name: '岸防电台',
      initial: source,
      trial: trial,
      key: UniqueKey(),
    ),
    viewport: size,
  );

  ScriptBlocks doc(WidgetTester t) =>
      t.widget<BlockStudio>(find.byType(BlockStudio)).doc;
  String code(WidgetTester t) =>
      t.widget<TextField>(by('script-code')).controller!.text;
  Future<void> tap(WidgetTester t, String key) async {
    final f = by(key).last;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('从空白搭出部署伤害、编辑数值、撤销重做、源码往返与试算定位', (t) async {
    String? played;
    await open(
      t,
      trial: (context, s, locate) async {
        played = s;
        locate(s.indexOf('enemyHQ'));
      },
    );
    await tap(t, 'script-blocks');
    await capture(t, 'blocks-empty');
    await tap(t, 'choice-on-deploy');
    await tap(t, 'choice-call-damage');
    final initial = doc(t).source;
    expect(initial, contains('damage(enemyHQ, 1);'));
    await tap(t, 'socket-${initial.indexOf('1')}');
    await t.enterText(by('block-literal'), '4');
    await tap(t, 'block-value-apply');
    final changed = doc(t).source;
    expect(changed, contains('damage(enemyHQ, 4);'));
    await tap(t, 'script-undo');
    expect(doc(t).source, initial);
    await tap(t, 'script-redo');
    expect(doc(t).source, changed);
    await tap(t, 'script-trial');
    expect(played, changed);
    await tap(t, 'script-source');
    expect(code(t), changed);
    await tap(t, 'script-undo');
    expect(code(t), initial);
    await tap(t, 'script-blocks');
    await tap(t, 'script-redo');
    expect(doc(t).source, changed);
    expect(t.takeException(), isNull);
  });

  for (final viewport in [
    desktop,
    const Size(840, 520),
    phone,
    const Size(780, 360),
    const Size(320, 610),
  ]) {
    testWidgets('嵌套积木、缩放和精确保留源文本 · $viewport', (t) async {
      await open(t, size: viewport, source: sample, trial: (_, _, _) async {});
      await tap(t, 'script-blocks');
      expect(doc(t).source, sample);
      await capture(t, 'blocks-${viewport.width.toInt()}');
      await tap(t, 'block-zoom-out');
      await tap(t, 'block-zoom-in');
      await tap(t, 'block-collapse');
      expect(find.text('遍历单位'), findsNothing);
      await tap(t, 'block-collapse');
      await tap(t, 'socket-${sample.indexOf("2)")}');
      await capture(t, 'blocks-slot-${viewport.width.toInt()}');
      await tap(t, 'block-dismiss');
      await tap(t, 'script-source');
      expect(code(t), sample);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('词条脚本、手选限制、语法不完整时不覆盖原稿', (t) async {
    const invalid = 'on entry { return -level;';
    await open(t, source: invalid, kind: null);
    await tap(t, 'script-blocks');
    expect(find.byType(BlockStudio), findsNothing);
    expect(code(t), invalid);
    await t.enterText(by('script-code'), ScriptKeyword.resistance.source);
    await t.pumpAndSettle();
    await tap(t, 'script-blocks');
    expect(doc(t).source, ScriptKeyword.resistance.source);
    await capture(t, 'blocks-keyword');
    await tap(t, 'block-headers');
    expect(by('choice-target'), findsNothing);
    await t.enterText(by('block-search'), 'stacksChanged');
    await t.pumpAndSettle();
    await tap(t, 'choice-on-stacksChanged');
    expect(doc(t).source, contains('on stacksChanged'));
    expect(t.takeException(), isNull);
  });

  testWidgets('选择代码行定位积木，改函数名和参数顺序，同步已有调用', (t) async {
    const input = '''fn 取差(攻击: int, 防御: int) -> int {
  return 攻击 - 防御;
}
on deploy {
  damage(enemyHQ, 取差(7, 2));
}''';
    await open(t, source: input);
    await tap(t, 'script-blocks');
    await tap(t, 'block-code-line-4');
    await tap(t, 'block-code-line-0');
    await tap(t, 'block-edit');
    await t.enterText(by('function-name'), '突破');
    await t.enterText(by('param-1'), '护盾');
    await t.tap(find.byTooltip('向前移动').last);
    await t.pumpAndSettle();
    await tap(t, 'param-add');
    await t.enterText(by('param-2'), '临时');
    await t.tap(find.byTooltip('删除参数').last);
    await t.pumpAndSettle();
    await tap(t, 'function-apply');
    expect(doc(t).source, contains('突破(2, 7)'));
    expect(doc(t).source, contains('return 攻击 - 护盾'));
    expect(CardScript.compile(doc(t).source).problem, isNull);
    await tap(t, 'block-preview-close');
    expect(by('block-code-line-0'), findsNothing);
    await tap(t, 'block-preview');
    expect(by('block-code-line-0'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('拖动手柄移动整段分支，长按互换两个参数', (t) async {
    const input = 'on deploy { if true { draw(me, 1); } damage(enemyHQ, 3); }';
    await open(t, source: input);
    await tap(t, 'script-blocks');
    Future<void> move(String from, String to, {bool hold = false}) async {
      final start = t.getCenter(by(from)), end = t.getCenter(by(to));
      final finger = await t.startGesture(start);
      if (hold) await t.pump(const Duration(milliseconds: 420));
      await finger.moveBy(const Offset(26, 0));
      await t.pump();
      expect(t.getCenter(by(to)), end, reason: '拖动时目标不能移动');
      await finger.moveTo(end);
      await t.pump();
      await finger.up();
      await t.pumpAndSettle();
    }

    await move('block-drag-${input.indexOf('if ')}', 'gap-0-body-2');
    final moved = doc(t).source;
    expect(moved.indexOf('damage'), lessThan(moved.indexOf('if ')));
    expect(doc(t).declarations.first.body.last.body.length, 1);
    await move(
      'socket-${moved.indexOf('3')}',
      'socket-${moved.indexOf('1')}',
      hold: true,
    );
    expect(doc(t).source, contains('damage(enemyHQ, 1)'));
    expect(doc(t).source, contains('draw(me, 3)'));
    await tap(t, 'script-undo');
    expect(doc(t).source, moved);
    await tap(t, 'script-undo');
    expect(doc(t).source, input);
    expect(t.takeException(), isNull);
  });

  testWidgets('从参数库拖运算到另一个插槽时使用落点的值，点选也能包裹表达式', (t) async {
    const input = 'on deploy { damage(enemyHQ, 2); damage(enemyHQ, 5); }';
    await open(t, source: input);
    await tap(t, 'script-blocks');
    final state = t.state<BlockStudioState>(find.byType(BlockStudio));
    state.locate(input.indexOf('2'));
    await t.pumpAndSettle();
    await tap(t, 'block-values');
    await t.enterText(by('block-search'), 'op-+');
    await t.pumpAndSettle();
    final start = t.getCenter(by('choice-op-+'));
    final target = by('socket-${input.indexOf('5')}');
    final finger = await t.startGesture(start);
    await finger.moveBy(const Offset(32, 0));
    await t.pump();
    await finger.moveTo(t.getCenter(target));
    await t.pump();
    await finger.up();
    await t.pumpAndSettle();
    expect(doc(t).source, contains('damage(enemyHQ, 2);'));
    expect(doc(t).source, contains('damage(enemyHQ, 5 + 1);'));
    await t.enterText(by('block-search'), 'op-*');
    await t.pumpAndSettle();
    await tap(t, 'choice-op-*');
    expect(doc(t).source, contains('damage(enemyHQ, (5 + 1) * 1);'));
    expect(CardScript.compile(doc(t).source).problem, isNull);
    await tap(t, 'script-undo');
    await tap(t, 'script-undo');
    expect(doc(t).source, input);
    expect(t.takeException(), isNull);
  });

  testWidgets('键盘可复制、粘贴、创建副本、调序和删除，在搜索框内不改积木', (t) async {
    const input = 'on deploy { trace(1); trace(2); }';
    await open(t, source: input);
    await tap(t, 'script-blocks');
    await tap(t, 'block-evaluate-${input.indexOf('trace')}');
    Future<void> shortcut(LogicalKeyboardKey key, {bool alt = false}) async {
      final modifier = alt
          ? LogicalKeyboardKey.altLeft
          : LogicalKeyboardKey.controlLeft;
      await t.sendKeyDownEvent(modifier);
      await t.sendKeyEvent(key);
      await t.sendKeyUpEvent(modifier);
      await t.pumpAndSettle();
    }

    List<String> order() => [
      for (final b in doc(t).declarations.single.body)
        b.inputs.single.inputs.single.value,
    ];
    await shortcut(LogicalKeyboardKey.keyC);
    await shortcut(LogicalKeyboardKey.keyV);
    expect(order(), ['1', '1', '2']);
    await shortcut(LogicalKeyboardKey.arrowDown, alt: true);
    expect(order(), ['1', '2', '1']);
    await shortcut(LogicalKeyboardKey.keyD);
    expect(order(), ['1', '2', '1', '1']);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    expect(order(), ['1', '2', '1']);
    await t.enterText(by('block-search'), 'abc');
    await shortcut(LogicalKeyboardKey.keyD);
    expect(order(), ['1', '2', '1']);
    expect(doc(t).declarations.length, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('手机从声明插槽粘贴函数，保留签名和函数体，并能独立编辑', (t) async {
    const input =
        'fn 试验(x: int) -> int { return x + 1; }\non deploy { trace(试验(1)); }';
    await open(t, size: phone, source: input);
    await tap(t, 'script-blocks');
    await tap(t, 'block-copy');
    await tap(t, 'gap-root-body-2');
    await tap(t, 'choice-paste');
    expect(doc(t).source, contains('fn 函数副本(x: int) -> int'));
    expect('return x + 1;'.allMatches(doc(t).source).length, 2);
    await tap(t, 'block-edit');
    await t.enterText(by('function-name'), '加一');
    await tap(t, 'function-apply');
    expect(doc(t).source, contains('fn 加一(x: int) -> int'));
    expect(doc(t).source, contains('trace(试验(1));'));
    expect(CardScript.compile(doc(t).source).problem, isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('复制文字参数再粘贴，可跨函数、分支保留原义', (t) async {
    const input = 'on deploy { trace("一"); if true { trace("二"); } }';
    await open(t, source: input);
    await tap(t, 'script-blocks');
    await tap(t, 'socket-${input.indexOf('"一"')}');
    await tap(t, 'block-copy-input');
    await tap(t, 'socket-${input.indexOf('"二"')}');
    await tap(t, 'choice-paste');
    expect('"一"'.allMatches(doc(t).source).length, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('窄屏多层嵌套、缩放以及输入时键盘挤压视窗', (t) async {
    final source =
        'on deploy { damage(enemyHQ, ${'max(1, ' * 11}3${')' * 11}); }';
    await open(t, source: source, size: const Size(320, 580));
    await tap(t, 'script-blocks');
    await tap(t, 'block-zoom-in');
    await tap(t, 'socket-${source.indexOf("3")}');
    t.view.viewInsets = const FakeViewPadding(bottom: 290);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    await t.enterText(by('block-literal'), '7');
    await tap(t, 'block-value-apply');
    expect(doc(t).source, contains('7)'));
    expect(t.takeException(), isNull);
  });

  testWidgets('长脚本按段绘制，跨段定位、编辑和撤销仍使用整篇源码的位置', (t) async {
    final source =
        'on deploy {\n${List.generate(110, (i) => '  trace($i);').join('\n')}\n}';
    await open(t, source: source);
    await tap(t, 'script-blocks');
    await tap(t, 'block-collapse');
    if (by('page-0-body-36').evaluate().isEmpty) await tap(t, 'block-collapse');
    await tap(t, 'page-0-body-36');
    expect(by('block-evaluate-${source.indexOf('trace(36)')}'), findsOneWidget);
    final state = t.state<BlockStudioState>(find.byType(BlockStudio));
    state.locate(source.indexOf('109'));
    await t.pumpAndSettle();
    await tap(t, 'socket-${source.indexOf('109')}');
    await t.enterText(by('block-literal'), '127');
    await tap(t, 'block-value-apply');
    expect(doc(t).source, source.replaceFirst('109', '127'));
    await tap(t, 'script-undo');
    expect(doc(t).source, source);
    expect(t.takeException(), isNull);
  });

  testWidgets('手机选事件、嵌套条件和动作，全程不需要输入代码', (t) async {
    await open(t, size: phone, kind: CardKind.order, trial: (_, _, _) async {});
    await tap(t, 'script-blocks');
    await tap(t, 'block-target');
    await tap(t, 'symbol-enemyAll');
    await tap(t, 'block-event');
    await tap(t, 'choice-on-deploy');
    await tap(t, 'block-library');
    await tap(t, 'block-group-flow');
    await tap(t, 'choice-if-else');
    final cond = doc(t).source.indexOf('true');
    await tap(t, 'socket-$cond');
    await t.enterText(by('block-search').last, 'wounded');
    await t.pumpAndSettle();
    await tap(t, 'choice-member-unit-wounded');
    final branch = doc(t).source.indexOf('if ');
    await tap(t, 'gap-$branch-body-0');
    await tap(t, 'choice-call-damage');
    await tap(t, 'gap-$branch-alternate-0');
    await t.enterText(by('block-search').last, '抽牌');
    await t.pumpAndSettle();
    await tap(t, 'choice-call-draw');
    final text = doc(t).source;
    expect(text, contains('if target.wounded'));
    expect(text, contains('damage(target, 1)'));
    expect(text, contains('draw(me, 1)'));
    expect(CardScript.compile(text).problem, isNull);
    await capture(t, 'blocks-conditional');
    expect(t.takeException(), isNull);
  });
}
