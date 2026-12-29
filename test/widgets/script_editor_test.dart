import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/ui/editor/abilities.dart';
import 'package:lscards/ui/editor/keyword_manager.dart';
import 'package:lscards/ui/editor/properties.dart';
import 'package:lscards/ui/editor/script_editor.dart';
import 'package:lscards/ui/cards/inspect.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';
import '../../tool/test_archives.dart' show testArchive;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  late CardDraft draft;
  late KPack blank;
  setUp(() {
    blank = base.newMod(
      const ModProfile(
        id: 'signal',
        title: '雾港',
        author: '工坊',
        version: '1',
        summary: '',
      ),
      const FactionProfile(
        id: 'beacon',
        title: '港务队',
        color: 0xc3a040,
        headquarters: '西港',
      ),
      template: 'tide',
    );
    draft = CardDraft.newUnit(blank, '岸防电台');
  });
  Future<void> studio(
    WidgetTester t,
    Size viewport, {
    bool basic = false,
    Exchange? disk,
  }) async {
    await mount(
      t,
      Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: StatefulBuilder(
              builder: (context, update) {
                void write(CardDraft d) => update(() => draft = d);
                return basic
                    ? CardProperties(
                        draft: draft,
                        locked: false,
                        pack: blank,
                        description: '',
                        onChanged: write,
                      )
                    : Abilities(draft: draft, pack: blank, onChanged: write);
              },
            ),
          ),
        ),
      ),
      viewport: viewport,
      files: disk,
    );
  }

  String text(WidgetTester t, String field) =>
      t.widget<TextField>(by(field)).controller!.text;

  const source = '''fn 频率(n: int): int {
  return max(1, n * 2);
}

on deploy {
  let 脉冲 = 频率(2);
  trace(脉冲);
  add(me, "信道", 脉冲);
  for u in enemies {
    if u.attack > 2 {
      damage(u, 1);
    }
  }
}

on turnStart when get(me, "信道") >= 4 {
  draw(me, 1);
  set(me, "信道", 0);
}''';

  testWidgets('高级编辑器直接编程，自定义函数可试算、可定位错误，应用前不改草稿', (t) async {
    await studio(t, const Size(1280, 800));
    await press(t, 'advanced-open');
    expect(find.byType(ScriptEditor), findsOneWidget);
    expect(text(t, 'script-code'), isEmpty);
    expect(find.byKey(const ValueKey('pattern-front')), findsNothing);
    await enter(t, 'script-code', 'on deploy {\n  buff(self, true, 1);\n}');
    expect(find.textContaining('2:'), findsWidgets);
    expect(t.widget<FilledButton>(by('script-apply')).onPressed, isNull);
    await press(t, 'script-status');
    expect(
      t.widget<TextField>(by('script-code')).controller!.selection.start,
      greaterThan(11),
    );
    await enter(
      t,
      'script-code',
      'fn 频率(n: int): int {return n;} on deploy { trace(频',
    );
    await press(t, 'script-complete');
    await press(t, 'complete-频率');
    expect(text(t, 'script-code'), endsWith('trace(频率()'));
    await enter(t, 'script-code', 'on deploy { grant(self, "gua');
    await press(t, 'script-complete');
    await press(t, 'complete-guard');
    expect(text(t, 'script-code'), endsWith('grant(self, "guard"'));
    await enter(t, 'script-code', source);
    expect(find.textContaining('已通过'), findsOneWidget);
    await press(t, 'guide-calls');
    await capture(t, 'script-studio-wide');
    await press(t, 'script-trial');
    await press(t, 'lab-run');
    expect(find.textContaining('trace  →  4'), findsWidgets);
    await capture(t, 'script-trial');
    await t.tap(find.textContaining('deploy · 7:3').first);
    await t.pumpAndSettle();
    expect(
      t.widget<TextField>(by('script-code')).controller!.selection.start,
      source.indexOf('trace('),
    );
    expect(draft.card.script, isEmpty);
    expect(text(t, 'script-code'), source);
    await press(t, 'script-apply');
    expect(draft.card.script, source);
    await enter(t, 'script-description', '部署时积累信道。');
    expect(draft.apply(blank, '').description(draft.card.id), '部署时积累信道。');
    await press(t, 'advanced-open');
    expect(text(t, 'script-code'), source);
    await enter(t, 'script-code', '');
    await press(t, 'script-close');
    expect(find.text('放弃脚本修改？'), findsOneWidget);
    await t.tap(find.text('放弃修改'));
    await t.pumpAndSettle();
    expect(draft.card.script, source);
  });

  for (final viewport in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('小屏编写、查找、补全、切换参考与软键盘 · $viewport', (t) async {
      await studio(t, viewport);
      await press(t, 'advanced-open');
      if (viewport.width < 760) {
        await press(t, 'script-help');
        await enter(t, 'guide-search', '部署');
        await capture(t, 'script-guide-${viewport.width.toInt()}');
        await t.tap(find.text('on deploy').first);
        await t.pumpAndSettle();
        expect(text(t, 'script-code'), contains('on deploy {'));
      }
      await enter(t, 'script-code', 'on dep');
      await press(t, 'script-complete');
      await press(t, 'complete-deploy');
      expect(text(t, 'script-code'), startsWith('on deploy {'));
      await enter(t, 'script-code', source);
      await press(t, 'script-find');
      await enter(t, 'script-query', '信道');
      await press(t, 'script-query');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      final ctrl = t.widget<TextField>(by('script-code')).controller!;
      expect(ctrl.selection.textInside(source), '信道');
      await t.tap(find.byTooltip('关闭查找'));
      await t.pumpAndSettle();
      await capture(t, 'script-studio-${viewport.width.toInt()}');
      t.view.viewInsets = FakeViewPadding(
        bottom: viewport.height > 500 ? 282 : 233,
      );
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await press(t, 'script-apply');
      expect(draft.card.script, source);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('词条库里新建、编程、绑定和查引用，名称与解释只由共享定义决定', (t) async {
    await studio(t, const Size(390, 844));
    await press(t, 'ability-keywords');
    await press(t, 'keyword-new');
    await enter(t, 'keyword-name', '潮涌');
    expect(text(t, 'keyword-id'), '潮涌');
    await enter(t, 'keyword-id', 'surge');
    await enter(t, 'keyword-level', '5');
    await enter(t, 'keyword-description', '入场获得 {n} 防御。');
    await press(t, 'keyword-script');
    await enter(t, 'script-code', 'on entry { return level; }');
    await press(t, 'script-trial');
    await press(t, 'lab-run');
    expect(find.textContaining('return  →  1'), findsWidgets);
    await press(t, 'lab-close');
    await press(t, 'script-apply');
    await capture(t, 'keyword-form');
    await press(t, 'keyword-confirm');
    await press(t, 'keyword-bind-surge');
    await press(t, 'keyword-plus-surge');
    await press(t, 'keyword-refs-surge');
    expect(find.textContaining('已绑定 2 层'), findsWidgets);
    await t.tap(find.text('关闭').last);
    await t.pumpAndSettle();
    await capture(t, 'keyword-binding');
    await press(t, 'keyword-apply');
    expect(draft.card.keywordLevels, {'surge': 2});
    expect(blank.rules.keywords, isEmpty);
    final first = draft.apply(blank, '');
    expect(first.description(draft.card.id), '潮涌 2');
    await press(t, 'ability-keywords');
    await press(t, 'keyword-edit-surge');
    await enter(t, 'keyword-name', '潮升');
    await enter(t, 'keyword-level', '1');
    expect(find.textContaining('请先调整卡牌层数'), findsOneWidget);
    await enter(t, 'keyword-level', '4');
    await press(t, 'keyword-confirm');
    await press(t, 'keyword-apply');
    final next = draft.apply(blank, '');
    expect(next.description(draft.card.id), '潮升 2');
    final context = t.element(find.byType(Scaffold).first);
    final result = inspectCard(context, next, draft.card.id);
    await t.pumpAndSettle();
    expect(find.textContaining('入场获得 2 防御。'), findsWidgets);
    await capture(t, 'keyword-glossary');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await result;
    expect(t.takeException(), isNull);
  });

  testWidgets('导入与导出 UTF-8 脚本，覆盖前确认，未应用时保留原卡', (t) async {
    final disk = Exchange();
    await studio(t, const Size(390, 844), disk: disk);
    await press(t, 'advanced-open');
    await disk.save('example.ls', utf8.encode(source.replaceAll('\n', '\r\n')));
    await press(t, 'script-files');
    await press(t, 'script-import');
    expect(text(t, 'script-code'), source);
    await enter(t, 'script-code', '$source\n// 本地编辑');
    await press(t, 'script-files');
    await press(t, 'script-import');
    await t.tap(find.text('取消').last);
    await t.pumpAndSettle();
    expect(text(t, 'script-code'), endsWith('本地编辑'));
    await press(t, 'script-files');
    await press(t, 'script-export');
    expect(disk.files.length, 2);
    expect(disk.files.keys.last, endsWith('.ls'));
    expect(utf8.decode(disk.files.values.last), '$source\n// 本地编辑');
    expect(draft.card.script, isEmpty);
    await press(t, 'script-apply');
    expect(draft.card.script, endsWith('本地编辑'));
    expect(t.takeException(), isNull);
  });

  testWidgets('词条库按查询批量分配并单独调整层数，一次应用全部修改', (t) async {
    final first = draft.withId('beacon.a').apply(blank, '');
    final second = CardDraft.newUnit(
      first,
      '岸防班',
    ).withId('beacon.b').apply(first, '');
    final pack = CardDraft.newUnit(second, '地勤队')
        .withId('beacon.c')
        .apply(second, '')
        .withKeywords([ScriptKeyword.resistance]);
    await mount(
      t,
      const Scaffold(body: SizedBox()),
      viewport: const Size(320, 568),
    );
    final result = manageKeywords(t.element(find.byType(Scaffold)), pack);
    await t.pumpAndSettle();
    await press(t, 'keyword-batch-resistance');
    await enter(t, 'binding-query', '岸防');
    expect(by('bind-beacon.c'), findsNothing);
    await press(t, 'binding-all');
    await press(t, 'bind-plus-beacon.a');
    await capture(t, 'keyword-batch');
    await press(t, 'binding-apply');
    expect(pack.rules['beacon.a'].keywordLevels, isEmpty);
    await press(t, 'keyword-apply');
    final applied = (await result)!;
    expect(applied.rules['beacon.a'].keywordLevels, {'resistance': 2});
    expect(applied.rules['beacon.b'].keywordLevels, {'resistance': 1});
    expect(applied.rules['beacon.c'].keywordLevels, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('旧扩展包的抵抗也从相同入口管理，禁止删除仍在使用的定义', (t) async {
    final pack = KPack.decode(
      testArchive('mods/china.kpack').readAsBytesSync(),
    );
    blank = pack;
    draft = CardDraft.load(pack, 'china.cadre');
    await studio(t, const Size(844, 390), basic: true);
    expect(by('trait-resistance'), findsNothing);
    await press(t, 'card-keywords');
    await press(t, 'keyword-menu-resistance');
    await t.tap(find.text('删除词条'));
    await t.pumpAndSettle();
    expect(find.text('仍在使用，无法删除'), findsOneWidget);
    await t.tap(find.text('关闭').last);
    await t.pumpAndSettle();
    await press(t, 'keyword-edit-resistance');
    await press(t, 'keyword-script');
    expect(text(t, 'script-code'), ScriptKeyword.resistance.source);
    await enter(t, 'script-code', 'on entry { return 2 * level; }');
    await press(t, 'script-apply');
    await press(t, 'keyword-confirm');
    await press(t, 'keyword-apply');
    expect(draft.definitions!.single.source, contains('2 * level'));
    final changed = draft.apply(pack, '');
    expect(changed.rules.usesOf('resistance').cards.length, greaterThan(2));
    expect(pack.rules.definitions, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('模组总览直接管理定义，无需建牌，窄屏与取消可用', (t) async {
    await mount(
      t,
      const Scaffold(body: SizedBox()),
      viewport: const Size(320, 568),
    );
    final context = t.element(find.byType(Scaffold));
    final result = manageKeywords(context, blank);
    await t.pumpAndSettle();
    await press(t, 'keyword-resistance');
    await press(t, 'keyword-confirm');
    await press(t, 'keyword-apply');
    final next = await result;
    expect(next!.rules.definitions.keys, ['resistance']);
    expect(blank.rules.definitions, isEmpty);
    expect(t.takeException(), isNull);
  });
}
