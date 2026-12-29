import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show CachingAssetBundle;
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

class _WebAssets extends CachingAssetBundle {
  _WebAssets(this.bytes);
  final Uint8List bytes;
  int reads = 0;
  bool offline = false;

  @override
  Future<ByteData> load(String key) async {
    expect(key, 'mods/deepshawn.kpack');
    reads++;
    if (offline) throw FlutterError('Unavailable asset');
    return ByteData.sublistView(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  final bytes = File('mods/deepshawn.kpack').readAsBytesSync();
  final raw = KPack.decode(bytes);

  test('网页内置合包按需加载，重启保留选择，与同名导入副本隔离', () async {
    final assets = _WebAssets(bytes);
    final shelf = MemoryShelf();
    final store = MemoryStore();
    Future<GameResources> boot({bool web = true}) => GameResources.load(
      base,
      store,
      repository: PackRepository(shelf, webAssets: web ? assets : null),
    );
    final game = await boot();
    final provider = ProviderContainer(
      overrides: [resourcesProvider.overrideWithValue(game)],
    );
    addTearDown(provider.dispose);
    final ctl = provider.read(deskProvider.notifier);
    Desk desk() => provider.read(deskProvider);
    expect(assets.reads, 0);
    expect(desk().pack, same(base));
    await ctl.selectMod(PackRepository.webSlot);
    expect(assets.reads, 1);
    expect(desk().mods, isEmpty);
    expect(desk().pack.rulesHash, base.withMod(raw).rulesHash);
    expect(
      desk().pack.rules.mainFactions.map((f) => f.id),
      containsAll(['china', 'japan', 'tide']),
    );
    final deck = presets(desk().pack)
        .firstWhere((d) => d.faction == 'china')
        .copyWith(name: '网页南京守军');
    await ctl.saveDeck(deck);
    final imported = await ctl.addMod(raw);
    final reloaded = (await boot()).initial;
    expect(reloaded.slot, PackRepository.webSlot);
    expect(reloaded.saved.single.name, deck.name);
    expect(reloaded.mods.single.slot, imported.slot);
    final native = await boot(web: false);
    expect(native.restoreFailed, isFalse);
    expect(native.initial.pack, same(base));
    expect(native.initial.mods.single.slot, imported.slot);
    await expectLater(
      native.repository.open(PackRepository.webSlot),
      throwsA(ModIssue.missing),
    );
    await ctl.selectMod(imported.slot);
    expect(desk().saved, isEmpty);
    assets.offline = true;
    await expectLater(
      ctl.selectMod(PackRepository.webSlot),
      throwsFormatException,
    );
    expect((await boot()).initial.slot, imported.slot);
    assets.offline = false;
    await ctl.selectMod(PackRepository.webSlot);
    await ctl.deleteMod(imported.slot);
    expect(desk().saved.single.name, deck.name);
    expect(desk().mods, isEmpty);
    await ctl.selectMod(null);
    final reads = assets.reads;
    expect((await boot()).initial.pack, same(base));
    expect(assets.reads, reads);
  });

  testWidgets('旧中日卡组按平台提示网页开关或应用内下载', (t) async {
    final full = base.withMod(raw).restoredCatalog!;
    final deck = presets(full).firstWhere((d) => d.faction == 'china');
    for (final web in [true, false]) {
      final store = MemoryStore();
      await DeckLibrary(store, full.id, full.rules).save(deck);
      final assets = _WebAssets(bytes);
      final repo = PackRepository(
        MemoryShelf(),
        webAssets: web ? assets : null,
      );
      final data = await GameResources.load(base, store, repository: repo);
      await mount(t, null, data: data);
      await press(t, 'home-decks');
      expect(
        find.textContaining(web ? '开启「中国与日本」' : '下载并启用「中国」'),
        findsOneWidget,
      );
      expect(assets.reads, 0);
      await t.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final viewport in [const Size(320, 568), const Size(1280, 800)]) {
    testWidgets('网页工坊直接开关中国与日本，不占用本地模组位置 $viewport', (t) async {
      final files = Exchange();
      final assets = _WebAssets(bytes);
      final repo = PackRepository(MemoryShelf(), webAssets: assets);
      final data = await GameResources.load(
        base,
        MemoryStore(),
        repository: repo,
      );
      await mount(t, null, data: data, viewport: viewport, files: files);
      await press(t, 'home-editor');
      const key = 'web-deepshawn';
      expect(t.widget<SwitchListTile>(by(key)).value, isFalse);
      expect(assets.reads, 0);
      await capture(t, 'web-mod-off-${viewport.width.toInt()}');
      await press(t, key);
      expect(t.widget<SwitchListTile>(by(key)).value, isTrue);
      expect(currentPack(t).rules.cards, hasLength(604));
      expect(currentPack(t).restoredCatalog, isNotNull);
      expect(repo.mods, isEmpty);
      await capture(t, 'web-mod-on-${viewport.width.toInt()}');
      await press(t, 'export-active');
      expect(KPack.decode(files.files.values.single).rulesHash, raw.rulesHash);
      await press(t, key);
      expect(currentPack(t), same(base));
      expect(repo.activeSlot, isNull);
      expect(t.takeException(), isNull);
    });
  }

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

  testWidgets('空模组保留所有内置预组，组牌默认选有牌的主国；重名编号不会替换原包', (t) async {
    KPack blank(String nation) => base.newMod(
      const ModProfile(id: 'empty', title: '空白模组'),
      FactionProfile(
        id: nation,
        title: '新阵营',
        headquarters: '前哨',
        color: 0x345678,
      ),
      template: 'tide',
    );
    final shelf = MemoryShelf();
    final repo = PackRepository(shelf);
    final store = MemoryStore();
    await repo.read();
    final raw = blank('emptyNation');
    final original = base.manifest;
    final entry = await repo.add(raw);
    final collision = await repo.add(blank('tide'));
    await repo.select(entry.slot, builtIn: base);
    await expectLater(
      repo.select(collision.slot, builtIn: base),
      throwsA(ModIssue.stockConflict),
    );
    expect(repo.activeSlot, entry.slot);
    final game = await GameResources.load(
      base,
      store,
      repository: PackRepository(shelf),
    );
    final desk = game.initial;
    expect(desk.playable, hasLength(10));
    expect(desk.pack.rules.cards.keys, containsAll(base.rules.cards.keys));
    expect(desk.pack.name('tide.hq'), base.name('tide.hq'));
    expect(
      desk.pack.rules.cards.values.where((c) => c.collectible),
      hasLength(390),
    );
    expect(desk.trainingPack, same(base));
    expect((await repo.open(entry.slot)).rules.cards, hasLength(1));
    await mount(t, null, data: game, viewport: const Size(1280, 800));
    await press(t, 'home-decks');
    await press(t, 'new-blank');
    final select = t.widget<DropdownButton<String>>(by('main-faction'));
    expect(select.value, base.rules.mainFactions.first.id);
    expect(select.items!.map((e) => e.value), contains('emptyNation'));
    expect(base.manifest, original);
    expect(t.takeException(), isNull);
  });

  for (final viewport in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('导入合包，手动启用，导出原件再恢复内置 $viewport', (t) async {
      final files = Exchange()..files['deepshawn.kpack'] = bytes;
      final data = await GameResources.load(base, MemoryStore());
      await mount(t, null, data: data, viewport: viewport, files: files);
      await press(t, 'home-editor');
      expect(find.text('阵营附加包'), findsNothing);
      expect(by('web-deepshawn'), findsNothing);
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
