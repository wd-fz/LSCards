import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/ui/editor/preview.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

CardDraft _current(WidgetTester t) =>
    t.widget<CardPreview>(find.byType(CardPreview)).draft;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets(
    'template, quick abilities and PNG export work on an unsaved draft',
    (t) async {
      final disk = Exchange();
      await mount(t, null, files: disk);
      await editCopy(t, activate: false);
      final initial = _current(t);
      await press(t, 'new-from-template');
      await capture(t, 'studio-templates');
      final guard = t.semantics.find(control('template-tide.guard'));
      expect(guard.label, '灯塔守卫');
      expect(guard.hint, contains('部署费用 2，行动费用 1，攻击力 2，防御力 4'));
      await enter(t, 'source-search', '海岬 情报 listener');
      await press(t, 'template-tide.listener');
      final draft = _current(t);
      expect(draft.card.id, 'custom.1');
      expect(draft.card.faction, initial.card.faction);
      expect(draft.automatic, isTrue);
      expect(draft.card.abilities.single.effects.single.type, EffectType.intel);
      await enter(t, 'edit-title', '海岬情报站');
      await press(t, 'new-from-template');
      await back(t);
      expect(_current(t).title, '海岬情报站');
      await press(t, 'new-from-template');
      await press(t, 'template-tide.guard');
      expect(find.text('放弃未保存的修改？'), findsOneWidget);
      await tapText(t, '取消');
      expect(_current(t).title, '海岬情报站');

      await press(t, 'choice-effects');
      await press(t, 'ability-add');
      await capture(t, 'studio-abilities');
      await press(t, 'quick-draw');
      await press(t, 'ability-tools-1');
      await tapText(t, '复制整组能力');
      expect(_current(t).card.abilities, hasLength(3));
      await press(t, 'undo');
      expect(_current(t).card.abilities, hasLength(2));
      await press(t, 'ability-tools-1');
      await tapText(t, '上移');
      expect(
        _current(t).card.abilities.first.effects.single.type,
        EffectType.draw,
      );
      await press(t, 'undo');
      final edited = _current(t);
      expect(edited.card.abilities.first.effects.single.type, EffectType.intel);
      await capture(t, 'studio-editor');

      // Real codecs and scene capture complete outside of the widget fake clock.
      await t.tap(control('export-print'));
      await _waitFor(t, () => control('save-print').evaluate().isNotEmpty);
      await t.pumpAndSettle();
      await capture(t, 'studio-print');
      await t.tap(control('save-print'));
      await _waitFor(t, () => disk.files.isNotEmpty);
      await t.pumpAndSettle();
      expect(disk.files.keys, ['custom.1-card.png']);
      expect(_current(t), same(edited));
      final bytes = disk.files.values.single;
      expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      await t.runAsync(() async {
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (1000, 1400));
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        expect(data!.getUint8(3), 0);
        expect(data.getUint8((500 * 1000 + 500) * 4 + 3), 255);
        image.dispose();
        codec.dispose();
        if (const bool.fromEnvironment('CAPTURE')) {
          File('build/review/studio-card.png').writeAsBytesSync(bytes);
        }
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('phone searches both libraries and filters by kind', (t) async {
    await mount(t, null, viewport: const Size(320, 568));
    await editCopy(t, activate: false);
    await enter(t, 'editor-search', 'tide.guard');
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(control('catalog-tide.guard'), findsOneWidget);
    await press(t, 'new-from-template');
    await press(t, 'choice-false');
    await press(t, 'source-kind');
    await press(t, 'source-kind-2');
    await enter(t, 'source-search', '火山');
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await capture(t, 'studio-phone');
    await press(t, 'template-ember.titan');
    await press(t, 'choice-preview');
    final original = _current(t);
    expect(original.card.kind, CardKind.tank);
    await press(t, 'reuse-art');
    await press(t, 'choice-true');
    await enter(t, 'source-search', 'tide 海岬');
    await capture(t, 'studio-phone-art');
    await enter(t, 'source-search', 'tide.guard');
    final art = t.semantics.find(control('art-tide.guard'));
    expect(art.label, '灯塔守卫');
    expect(art.hint, '海岬卫队，步兵');
    await press(t, 'art-tide.guard');
    final selected = _current(t);
    expect(selected.card, same(original.card));
    expect(selected.look.index, base.style('tide.guard').index);
    expect(selected.look.art, base.style('tide.guard').art);
    await menu(t, 'undo');
    expect(_current(t), same(original));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'counter choices keep non-reaction triggers and manual targets disabled',
    (t) async {
      await mount(t, null);
      await editCopy(t, activate: false);
      await press(t, 'new-card');
      await press(t, 'edit-kind');
      await press(t, 'edit-kind-6');
      await press(t, 'choice-effects');
      await press(t, 'trigger-0');
      bool enabled(String id) =>
          t.widget<PopupMenuItem<int>>(control(id)).enabled;
      expect(enabled('trigger-0-${Trigger.deploy.index}'), isFalse);
      expect(enabled('trigger-0-${Trigger.enterFront.index}'), isFalse);
      expect(find.text('进入前线时'), findsOneWidget);
      expect(find.text('夺取前线时'), findsNothing);
      expect(enabled('trigger-0-${Trigger.enemyAttack.index}'), isTrue);
      await back(t);
      await press(t, 'ability-add');
      expect(control('quick-draw'), findsNothing);
      await press(t, 'quick-intercept');
      final added = _current(t).card.abilities.last;
      expect(added.trigger, Trigger.enemyAttack);
      expect(added.effects.map((e) => e.type), [
        EffectType.cancel,
        EffectType.draw,
      ]);
      await press(t, 'effect-add-1');
      await press(t, 'target-type');
      expect(enabled('target-type-${Target.manual.index}'), isFalse);
      await back(t);
      await back(t);
      expect(t.takeException(), isNull);
    },
  );
}

Future<void> _waitFor(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 150 && !done(); i++) {
    await t.pump(const Duration(milliseconds: 60));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
  }
  expect(done(), isTrue);
}
