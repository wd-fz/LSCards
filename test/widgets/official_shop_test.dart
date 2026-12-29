import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart' show asJson, hashBytes;
import 'package:lscards/main.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/official_catalog.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/official_store.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/editor/official_shop.dart';
import 'package:material_ui/material_ui.dart';

import '../support/official_fixtures.dart';
import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  // Stream.timeout finishes cancelling its source on the root event loop.
  // Give that callback one turn outside the widget test's fake timer zone.
  Future<void> pressNetwork(WidgetTester t, String id) async {
    await reveal(t, id);
    await t.tap(control(id));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pumpAndSettle();
  }

  Future<PackRepository> open(
    WidgetTester t,
    Size viewport, {
    bool offline = false,
    bool combined = false,
    bool oldCache = false,
    bool retired = false,
    bool corrupt = false,
  }) async {
    size(t, viewport);
    final store = MemoryStore();
    if (oldCache) {
      await store.put(OfficialStore.cacheKey, utf8.decode(catalogBytes()));
    }
    final data = await GameResources.load(base, store);
    final repo = data.repository;
    if (offline || retired) {
      final trusted = await OfficialCatalog.verify(catalogBytes());
      await repo.install(download(trusted, 'buoy'), base);
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          resourcesProvider.overrideWithValue(data),
          officialStoreProvider.overrideWithValue(
            fakeShop(
              store,
              offline: offline,
              corrupt: corrupt,
              combined: combined,
            ),
          ),
        ],
        child: const RepaintBoundary(key: frameKey, child: LSCards()),
      ),
    );
    await t.pumpAndSettle();
    await press(t, 'home-editor');
    await pressNetwork(t, 'official-shop');
    return repo;
  }

  testWidgets(
    'old signed cache does not re-list withdrawn downloads when offline',
    (t) async {
      final repo = await open(
        t,
        const Size(1280, 800),
        offline: true,
        oldCache: true,
      );
      expect(find.textContaining('暂时无法连接'), findsOneWidget);
      for (final slug in ['china', 'japan', 'relay', 'deepshawn']) {
        expect(control('official-$slug'), findsNothing);
      }
      await press(t, 'official-filter-已安装');
      await press(t, 'official-buoy');
      await press(t, 'official-activate');
      expect(repo.activeInstall?.key, 'buoy@1.0.1');
      expect(control('official-install'), findsNothing);
    },
  );

  testWidgets(
    'withdrawn release warns before uninstall, supports local copies and never offers a redownload',
    (t) async {
      final repo = await open(
        t,
        const Size(1280, 800),
        combined: true,
        retired: true,
      );
      await press(t, 'official-filter-已安装');
      await press(t, 'official-buoy');
      expect(find.textContaining('此模组已下架'), findsOneWidget);
      await press(t, 'official-copy');
      expect(repo.mods.single.profile.title, '夜航信标');
      await press(t, 'official-uninstall');
      expect(find.textContaining('卸载后无法从官方仓库重新下载'), findsOneWidget);
      await t.tap(find.text('确认卸载'));
      await t.pumpAndSettle();
      expect(repo.installed, isEmpty);
      expect(repo.mods, hasLength(1));
      expect(control('official-install'), findsNothing);
      expect(find.text('此版本已下架'), findsOneWidget);
    },
  );

  for (final viewport in [const Size(320, 568), const Size(1280, 800)]) {
    testWidgets(
      'combined-only directory keeps withdrawn installs in the local filter $viewport',
      (t) async {
        final repo = await open(t, viewport, combined: true, retired: true);
        expect(find.text('已验签'), findsOneWidget);
        expect(control('official-deepshawn'), findsOneWidget);
        for (final slug in ['china', 'japan', 'relay', 'buoy']) {
          expect(control('official-$slug'), findsNothing);
        }
        expect(control('official-filter-玩法'), findsNothing);
        await press(t, 'official-filter-已安装');
        expect(control('official-deepshawn'), findsNothing);
        expect(control('official-buoy'), findsOneWidget);
        await press(t, 'official-filter-合集');
        await enter(t, 'official-search', '中日合包');
        await press(t, 'official-deepshawn');
        await press(t, 'official-version');
        await press(t, 'official-version-1');
        await pressNetwork(t, 'official-install');
        expect(repo.activeSlot, isNull);
        expect(repo.installed, hasLength(2));
        await press(t, 'official-activate');
        expect(repo.activeInstall?.key, 'deepshawn@1.0.0');
        expect(repo.activeSlot, PackRepository.webSlot);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'manual imports hydrate verified stock assets but never gain official status',
    (t) async {
      const refs = 'assets/stock-files.json';
      final raw = releaseBytes('relay');
      final source = KPack.decode(raw);
      final stock = asJson(readJson(source.files[refs]!));
      final forged = source.change({
        refs: jsonBytes({...stock, stock.keys.first: '0' * 64}),
      });
      final files = Exchange()..files['relay.kpack'] = forged.encode();
      final data = await GameResources.load(base, MemoryStore());
      await mount(t, null, data: data, files: files);
      await press(t, 'home-editor');
      await press(t, 'import-mod');
      expect(find.text('导入副本'), findsNothing);
      expect(data.repository.mods, isEmpty);

      files.files['relay.kpack'] = raw;
      await press(t, 'import-mod');
      await t.tap(find.text('导入副本').last);
      await t.pumpAndSettle();
      expect(data.repository.installed, isEmpty);
      expect(data.repository.mods, hasLength(1));
      expect(data.repository.activeSlot, isNull);
      files.files.clear();
      await press(t, 'export-mod');
      final exported = KPack.decode(files.files.values.single);
      expect(exported.files.containsKey(refs), isFalse);
      expect(exported.rulesHash, source.rulesHash);
      expect(stock, hasLength(34));
      for (final item in stock.entries) {
        expect(hashBytes(exported.files[item.key]!), item.value);
      }
      expect(t.takeException(), isNull);
    },
  );

  for (final viewport in const [
    Size(1280, 800),
    Size(800, 600),
    Size(390, 844),
    Size(320, 568),
    Size(844, 390),
  ]) {
    testWidgets(
      'official store supports search, updates and private copies at $viewport',
      (t) async {
        final repo = await open(t, viewport);
        expect(find.text('已验签'), findsOneWidget);
        await press(t, 'official-filter-玩法');
        await enter(t, 'official-search', '信号');
        expect(control('official-buoy'), findsNothing);
        expect(control('official-relay'), findsOneWidget);
        await press(t, 'official-relay');
        expect(find.text('官方只读'), findsOneWidget);
        await press(t, 'official-version');
        await press(t, 'official-version-1');
        await pressNetwork(t, 'official-install');
        expect(repo.activeInstall, isNull);
        expect(repo.installed.single.key, 'relay@1.0.0');
        await press(t, 'official-activate');
        expect(repo.activeInstall?.key, 'relay@1.0.0');
        await press(t, 'official-version');
        await press(t, 'official-version-0');
        expect(find.text('更新至 1.0.1'), findsOneWidget);
        await pressNetwork(t, 'official-install');
        expect(repo.activeInstall?.key, 'relay@1.0.0');
        expect(repo.installed, hasLength(2));
        await press(t, 'official-copy');
        expect(repo.mods.single.profile.title, '信号群岛');
        await press(t, 'official-activate');
        expect(repo.activeInstall?.key, 'relay@1.0.1');
        await press(t, 'official-activate');
        expect(repo.activeInstall, isNull);
        await press(t, 'official-uninstall');
        await t.tap(find.text('确认卸载'));
        await t.pumpAndSettle();
        expect(repo.installed.single.key, 'relay@1.0.0');
        expect(repo.mods, hasLength(1));
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await press(t, 'official-filter-可更新');
        expect(control('official-relay'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'local receipts populate the library without an internet connection or cached catalog',
    (t) async {
      final repo = await open(t, const Size(420, 780), offline: true);
      expect(find.textContaining('暂时无法连接'), findsOneWidget);
      await press(t, 'official-filter-已安装');
      await press(t, 'official-buoy');
      await press(t, 'official-activate');
      expect(repo.activeInstall?.key, 'buoy@1.0.1');
      await press(t, 'official-copy');
      expect(repo.mods.single.profile.title, '夜航信标');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a failed download shows an error and never installs unverified data',
    (t) async {
      final repo = await open(t, const Size(980, 720), corrupt: true);
      await press(t, 'official-buoy');
      await pressNetwork(t, 'official-install');
      expect(find.textContaining('SHA-256 校验失败'), findsOneWidget);
      expect(repo.installed, isEmpty);
      expect(repo.activeSlot, isNull);
    },
  );
}
