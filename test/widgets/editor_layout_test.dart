import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/platform/shelf_io.dart';
import 'package:lscards/state/workbench.dart';
import 'package:lscards/ui/editor/preview.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  for (final dims in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(320, 568),
    const Size(1024, 680),
  ]) {
    testWidgets('editor tabs and state survive sandbox at $dims', (t) async {
      await boot(t, viewport: dims);
      await editCopy(t);
      final wide = dims.width >= 995;
      await press(t, 'new-card');
      await enter(t, 'edit-title', '岸防小队');
      await press(t, 'trait-armor');
      await enter(t, 'stat-armor', '2');
      await press(t, 'choice-effects');
      await press(t, 'ability-add');
      await press(t, 'quick-custom');
      await press(t, 'add-check-a0');
      await press(t, 'apply-block');
      await press(t, 'effect-add-0');
      await press(t, 'effect-type');
      await press(t, 'effect-type-2');
      await press(t, 'apply-block');
      await capture(t, 'editor-tree-${dims.width.toInt()}');
      if (!wide) await press(t, 'choice-preview');
      await capture(t, 'editor-card-${dims.width.toInt()}');
      final preview = t.widget<CardPreview>(find.byType(CardPreview));
      expect(preview.draft.title, '岸防小队');
      expect(preview.draft.card.armor, 2);
      expect(preview.draft.card.abilities.first.effects.length, 2);
      await press(t, 'sandbox');
      await press(t, 'battle-menu');
      expect(
        t.widget<CardPreview>(find.byType(CardPreview)).draft.title,
        '岸防小队',
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'change atlas, wheel zoom, drag, two-finger zoom, filter and save',
    (t) async {
      final data = await boot(t);
      await editCopy(t);
      final id = t.widget<CardPreview>(find.byType(CardPreview)).draft.card.id;
      await press(t, 'choice-design');
      await press(t, 'art-templates');
      expect(control('template-prompt'), findsOneWidget);
      await back(t);
      expect(t.widget<IconButton>(control('undo')).onPressed, isNull);
      await press(t, 'reuse-art');
      await press(t, 'art-tide.hq');
      CardDraft selected() =>
          t.widget<CardPreview>(find.byType(CardPreview)).draft;
      final at = t.getCenter(control('live-preview'));
      await t.sendEventToBinding(
        PointerScrollEvent(position: at, scrollDelta: const Offset(0, -220)),
      );
      await t.pumpAndSettle();
      final zoom = selected().look.zoom;
      expect(zoom, greaterThan(1));
      await t.drag(control('live-preview'), const Offset(45, 22));
      await t.pumpAndSettle();
      expect(selected().look.x, lessThan(0));
      final left = await t.startGesture(at - const Offset(34, 0), pointer: 4);
      final right = await t.startGesture(at + const Offset(34, 0), pointer: 5);
      await t.pump();
      for (var i = 0; i < 6; i++) {
        await left.moveBy(const Offset(-7, 0));
        await right.moveBy(const Offset(7, 0));
        await t.pump(const Duration(milliseconds: 20));
      }
      await left.up();
      await right.up();
      await t.pumpAndSettle();
      expect(selected().look.zoom, greaterThan(zoom));
      await press(t, 'look-ink');
      await press(t, 'look-foil');
      expect(selected().look.foil, isTrue);
      await press(t, 'undo');
      expect(selected().look.foil, isFalse);
      await press(t, 'redo');
      await capture(t, 'editor-art');
      await press(t, 'save-card');
      final saved = await data.repository.read();
      expect(saved!.rulesHash, base.rulesHash);
      expect(saved.style(id).zoom, greaterThan(zoom));
      expect(saved.style(id).ink, greaterThan(0));
      expect(saved.style(id).foil, isTrue);
      expect(saved.artwork(id), base.artwork('tide.hq'));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'share a custom card, import it with a new ID, retain manual text',
    (t) async {
      final disk = Exchange();
      await mount(t, null, files: disk);
      await editCopy(t);
      await press(t, 'new-card');
      await enter(t, 'edit-title', '看守队');
      await press(t, 'edit-auto');
      await enter(t, 'edit-text', '自定义行动说明。');
      await press(t, 'save-card');
      await menu(t, 'share');
      final code = t.widget<SelectableText>(control('share-code')).data!;
      expect(CardDraft.fromCode(code).text, '自定义行动说明。');
      await tapText(t, '关闭');
      await menu(t, 'shareFile');
      expect(disk.files.keys, contains('custom.1.lscard'));
      await menu(t, 'openCardFile');
      await press(t, 'save-card');
      final pack = currentPack(t);
      expect(pack.description('custom.2'), '自定义行动说明。');
      expect(pack.rules.cards.length, base.rules.cards.length + 2);
    },
  );

  test(
    'native persistence stages, reads, validates and clears a pack',
    () async {
      final dir = await Directory.systemTemp.createTemp('lscards-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = PackRepository(NativeShelf(() async => dir));
      expect(await repo.read(), isNull);
      final saved = await repo.add(base);
      await repo.select(saved.slot);
      expect((await repo.read())!.rulesHash, base.rulesHash);
      expect(dir.listSync().length, 1);
      await repo.remove(saved.slot);
      expect(await repo.read(), isNull);
    },
  );

  test('typing coalesces into one history step, preserving dirty state', () {
    final bench = Workbench.open(base, 'ridge.sniper');
    bench.change(bench.current.copyWith(title: 'A'));
    bench.change(bench.current.copyWith(title: 'AB'));
    bench.undo();
    expect(bench.dirty, isFalse);
    bench.redo();
    expect(bench.current.title, 'AB');
    final dup = bench.duplicate('Copy');
    expect(dup.card.id, 'custom.1');
    expect(bench.current.card.id, 'ridge.sniper');
  });
  testWidgets(
    'local PNG upload is decoded, shared and preserved byte for byte',
    (t) async {
      final png = File('web/icons/Icon-192.png').readAsBytesSync();
      final files = Exchange()..artwork = png;
      final data = await GameResources.load(base, MemoryStore());
      await mount(t, null, data: data, files: files);
      await editCopy(t);
      await press(t, 'new-card');
      await press(t, 'choice-design');
      await t.runAsync(() async {
        await t.tap(control('upload-art'));
        for (var i = 0; i < 6; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 12));
        }
      });
      await t.pumpAndSettle();
      final preview = t.widget<CardPreview>(find.byType(CardPreview));
      expect(preview.draft.image, png);
      await press(t, 'save-card');
      final saved = await data.repository.read();
      expect(saved!.artwork('custom.1'), png);
      await menu(t, 'shareFile');
      final raw = files.files['custom.1.lscard']!;
      expect(CardDraft.fromCode(String.fromCharCodes(raw)).image, png);
    },
  );

  test('corrupt persisted ZIP falls back to built-in pack without deleting the file', () async {
    final shelf = MemoryShelf();
    final bad = Uint8List.fromList([0, 1, 2]);
    await shelf.write(bad);
    final data = await GameResources.load(
      base,
      MemoryStore(),
      repository: PackRepository(shelf),
    );
    expect(data.restoreFailed, isTrue);
    expect(data.initial.pack, same(base));
    expect(await shelf.read(), bad);
  });
  testWidgets(
    'corrupt imports and invalid cards never replace an active pack',
    (t) async {
      final files = Exchange();
      files.files['bad.kpack'] = Uint8List.fromList([1, 2, 3, 4]);
      files.files['bad.lscard'] = Uint8List.fromList([5, 6, 7]);
      final data = await GameResources.load(base, MemoryStore());
      await mount(t, null, data: data, files: files);
      await press(t, 'home-editor');
      await press(t, 'import-mod');
      expect(data.repository.mods, isEmpty);
      await editCopy(t, activate: false, libraryOpen: true);
      expect(currentPack(t), same(base));
      await menu(t, 'openCardFile');
      expect(currentPack(t), same(base));
      await press(t, 'new-card');
      for (final cost in [13, 24]) {
        await enter(t, 'stat-cost', '$cost');
        expect(control('lint-cost.range'), findsNothing);
        expect(
          t.widget<CardPreview>(find.byType(CardPreview)).draft.card.cost,
          cost,
        );
      }
      await enter(t, 'stat-cost', '25');
      expect(control('lint-cost.range'), findsOneWidget);
      await press(t, 'save-card');
      await press(t, 'sandbox');
      expect(currentPack(t), same(base));
      expect(await data.repository.read(), isNull);
      await back(t);
      await tapText(t, '取消');
      expect(
        t.widget<CardPreview>(find.byType(CardPreview)).draft.card.cost,
        25,
      );
      expect(t.takeException(), isNull);
    },
  );
}
