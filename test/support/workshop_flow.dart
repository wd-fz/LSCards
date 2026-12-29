import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/workshop_files.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:material_ui/material_ui.dart';

class Exchange implements WorkshopFiles {
  final files = <String, Uint8List>{};
  Uint8List? artwork;
  @override
  Future<Uint8List?> pick(WorkshopFile kind) async =>
      kind == WorkshopFile.artwork
      ? artwork
      : files.entries
            .where((e) => e.key.endsWith('.${kind.extensions.first}'))
            .lastOrNull
            ?.value;
  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    files[fileName] = Uint8List.fromList(bytes);
    return true;
  }
}

Finder control(String id) => find.byKey(ValueKey(id));
Future<void> reveal(WidgetTester t, String id) async {
  final finder = control(id);
  expect(finder, findsOneWidget, reason: id);
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
}

Future<void> press(WidgetTester t, String id) async {
  await reveal(t, id);
  await t.tap(control(id));
  await t.pumpAndSettle();
}

Future<void> enter(WidgetTester t, String id, String text) async {
  await reveal(t, id);
  await t.enterText(control(id), text);
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String id) async {
  await press(t, 'workshop-menu');
  await press(t, 'menu-$id');
}

KPack currentPack(WidgetTester t) => ProviderScope.containerOf(
  t.element(find.byType(Scaffold).first),
  listen: false,
).read(deskProvider).pack;

Future<void> editCopy(
  WidgetTester t, {
  bool activate = true,
  bool libraryOpen = false,
}) async {
  if (!libraryOpen) await press(t, 'home-editor');
  await press(t, 'copy-base');
  await press(t, 'mod-submit');
  if (activate) await press(t, 'enable-mod');
  await press(t, 'edit-cards');
}

/// Runs from the real home screen. Only OS file dialogs are replaced so the
/// same assertions work in a Flutter widget test and on a Linux desktop.
Future<void> workshopFlow(
  WidgetTester t,
  Exchange disk, {
  Future<void> Function(WidgetTester, String)? screenshot,
}) async {
  await editCopy(t);
  final original = currentPack(t);
  await screenshot?.call(t, 'editor');
  await press(t, 'new-card');
  await enter(t, 'edit-title', '海峡联络队');
  // Compact windows show the editor and its diagnostic preview in
  // separate tabs. Check the actual preview for both cost values.
  final tabbed = control('choice-preview').evaluate().isNotEmpty;
  await enter(t, 'stat-cost', '0');
  if (tabbed) await press(t, 'choice-preview');
  expect(control('lint-count'), findsOneWidget);
  expect(control('lint-cost.free'), findsOneWidget);
  if (tabbed) await press(t, 'choice-edit');
  await enter(t, 'stat-cost', '2');
  if (tabbed) await press(t, 'choice-preview');
  expect(control('lint-count'), findsOneWidget);
  expect(control('lint-cost.free'), findsNothing);
  if (tabbed) await press(t, 'choice-edit');

  await press(t, 'choice-effects');
  await press(t, 'ability-add');
  await press(t, 'quick-custom');
  await press(t, 'add-group-a0');
  await press(t, 'add-subgroup-a0');
  await press(t, 'effect-0-0');
  await enter(t, 'effect-value', '3');
  await press(t, 'apply-block');
  await press(t, 'effect-add-0');
  await press(t, 'effect-type');
  await press(t, 'effect-type-5');
  await press(t, 'apply-block');
  await reveal(t, 'drag-effect-0-1');
  final first = control('drag-effect-0-0');
  final second = control('drag-effect-0-1');
  if (tabbed) {
    await Scrollable.ensureVisible(t.element(first), alignment: .25);
    await t.pumpAndSettle();
  }
  expect(first.hitTestable(), findsOneWidget);
  expect(second.hitTestable(), findsOneWidget);
  final from = t.getCenter(first);
  final to = t.getCenter(second);
  final drag = await t.startGesture(from);
  // Cross the drag threshold before a slow frame can trigger the handle's
  // long-press tooltip. Wait for the second row to move into the open gap.
  await drag.moveBy(const Offset(0, 24));
  await t.pump();
  // Cross the next row's midpoint without skipping over its drop zone.
  for (final fraction in [.55, .7, .85, 1.0]) {
    await drag.moveTo(Offset.lerp(from, to, fraction)!);
    await t.pump(const Duration(milliseconds: 55));
  }
  await t.pumpAndSettle();
  expect(t.getCenter(second).dy, lessThan((from.dy + to.dy) / 2));
  await drag.up();
  await t.pumpAndSettle();
  await screenshot?.call(t, 'effects');
  await press(t, 'sandbox');
  final game = t.widget<BattleScreen>(find.byType(BattleScreen)).session;
  final start = game.view!;
  final id = start.hand.first;
  expect(start.me.credits, creditLimit);
  expect(id, 'custom.1');
  expect(original.rules.cards.containsKey(id), isFalse);
  await screenshot?.call(t, 'sandbox');
  final dragCard = await t.startGesture(t.getCenter(control('hand-0')));
  await dragCard.moveBy(const Offset(0, -25));
  await t.pump();
  await dragCard.moveTo(t.getCenter(control('cell-2-0')));
  await t.pump();
  await dragCard.up();
  await t.pumpAndSettle();
  final v = game.view!;
  expect(v.me.credits, creditLimit - 2);
  expect(v.piece(2)!.health, start.piece(2)!.health - 3);
  expect(v.hand.length, start.hand.length);
  expect(v.piece(9)!.cardId, id);
  await press(t, 'battle-menu');
  expect(control('effect-0-1'), findsOneWidget);
  expect(currentPack(t), same(original));
  await press(t, 'save-card');
  final saved = currentPack(t);
  expect(saved.rulesHash, isNot(original.rulesHash));
  expect(saved.name(id), '海峡联络队');
  final ability = saved.rules[id].abilities.single;
  expect((ability.condition as Group).children.length, 2);
  expect(ability.effects.map((e) => e.type), [
    EffectType.draw,
    EffectType.damage,
  ]);

  await menu(t, 'exportPack');
  final bytes = disk.files['${saved.id}.kpack']!;
  expect(KPack.decode(bytes).rulesHash, saved.rulesHash);
  for (var i = 0; i < 2; i++) {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }
  await press(t, 'use-base');
  expect(currentPack(t).rulesHash, original.rulesHash);
  await press(t, 'import-mod');
  await t.tap(find.text('导入副本').last);
  await t.pumpAndSettle();
  expect(currentPack(t).rulesHash, original.rulesHash);
  await press(t, 'enable-mod');
  expect(currentPack(t).rulesHash, saved.rulesHash);
  expect(currentPack(t).cosmeticHash, saved.cosmeticHash);
  expect(t.takeException(), isNull);
}
