import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/store.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  final bytes = File('mods/deepshawn.kpack').readAsBytesSync();
  final raw = KPack.decode(bytes);

  test('1.13 的旧开关不会触发资源读取，独立启用、重启与删除后旧数据仍可用', () async {
    final shelf = MemoryShelf();
    final store = MemoryStore();
    final old = base.withMod(raw).restoredCatalog!;
    final deck = presets(old)
        .firstWhere((d) => d.faction == 'china')
        .copyWith(name: '南京守军');
    await DeckLibrary(store, old.id, old.rules).save(deck);
    await store.put(
      'matches.v2.${old.rulesHash}',
      '{"wins":4,"losses":2,"hotseat":0,"recent":[]}',
    );
    await shelf.write(
      jsonBytes({
        'version': 1,
        'mods': [],
        'active': null,
        'addons': ['china', 'japan'],
      }),
      catalogKey,
    );
    Future<GameResources> boot() =>
        GameResources.load(base, store, repository: PackRepository(shelf));
    final game = await boot();
    final provider = ProviderContainer(
      overrides: [resourcesProvider.overrideWithValue(game)],
    );
    addTearDown(provider.dispose);
    final ctl = provider.read(deskProvider.notifier);
    Desk desk() => provider.read(deskProvider);
    expect(game.restoreFailed, isFalse);
    expect(desk().pack, same(base));
    expect(desk().playable, hasLength(10));
    expect(desk().saved.single.code, deck.code);
    final entry = await ctl.addMod(raw);
    expect(desk().pack, same(base));
    await ctl.selectMod(entry.slot);
    expect(desk().trainingPack.rulesHash, old.rulesHash);
    expect(desk().stats.wins, 4);
    expect(desk().saved.single.inspect(desk().pack.rules), isEmpty);
    expect(desk().builtIn, same(base));
    expect((await boot()).initial.pack.rulesHash, old.rulesHash);
    await ctl.deleteDeck(deck.name);
    await ctl.selectMod(null);
    expect(desk().saved.single.code, deck.code);
    expect(desk().trainingPack, same(base));
    await ctl.selectMod(entry.slot);
    expect(desk().saved, isEmpty);
    await ctl.deleteMod(entry.slot);
    expect(desk().saved.single.code, deck.code);
    expect((await boot()).initial.pack, same(base));
  });

  for (final viewport in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('导入合包，手动启用，导出原件再恢复内置 $viewport', (t) async {
      final files = Exchange()..files['deepshawn.kpack'] = bytes;
      final data = await GameResources.load(base, MemoryStore());
      await mount(t, null, data: data, viewport: viewport, files: files);
      await press(t, 'home-editor');
      expect(find.text('阵营附加包'), findsNothing);
      expect(find.textContaining('中国'), findsNothing);
      await press(t, 'import-mod');
      await t.tap(find.text('导入副本').last);
      await t.pumpAndSettle();
      expect(currentPack(t), same(base));
      await press(t, 'enable-mod');
      expect(currentPack(t).rules.cards, hasLength(604));
      expect(currentPack(t).restoredCatalog, isNotNull);
      files.files.clear();
      await press(t, 'export-mod');
      final exported = KPack.decode(files.files.values.single);
      expect(exported.rulesHash, raw.rulesHash);
      expect(exported.cosmeticHash, raw.cosmeticHash);
      await press(t, 'disable-mod');
      expect(currentPack(t), same(base));
      expect(t.takeException(), isNull);
    });
  }
}
