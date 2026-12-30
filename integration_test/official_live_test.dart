// Explicit production check for a native desktop build. All app storage
// lives in a new temporary directory. No real player data is accessed.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/main.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/official_store.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/platform/shelf_io.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/cards/art.dart';
import 'package:lscards/ui/editor/official_shop.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/workshop_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('live native workshop, update, copy, rollback and reopen', (
    t,
  ) async {
    final base = KPack.decode(
      Uint8List.sublistView(await rootBundle.load('assets/harbor.kpack')),
    );
    await Shaders.load();
    // On a fresh macOS sandbox the cache directory may not exist yet.
    final cache = await getTemporaryDirectory();
    await cache.create(recursive: true);
    final temp = await cache.createTemp('lscards-official-');
    addTearDown(() => temp.delete(recursive: true));
    final store = MemoryStore();
    await store.put('sound', 'off');
    await store.put('fast', 'on');
    PackRepository disk() =>
        PackRepository(NativeShelf(() async => temp), worker: true);
    final repo = disk();
    final data = await GameResources.load(base, store, repository: repo);
    final source = OfficialStore(store);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          resourcesProvider.overrideWithValue(data),
          officialStoreProvider.overrideWithValue(source),
        ],
        child: const LSCards(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> awaitResult(bool Function() done, String label) async {
      final clock = Stopwatch()..start();
      while (!done()) {
        if (clock.elapsed > const Duration(minutes: 2)) fail(label);
        await t.pump(const Duration(milliseconds: 200));
      }
      await t.pumpAndSettle();
    }

    await press(t, 'home-editor');
    await press(t, 'official-shop');
    // The store builds rows lazily. At 800x600 the last row is initially
    // off screen. Check the signed header before filtering the list.
    await awaitResult(
      () => find.text('已验签').evaluate().isNotEmpty,
      'signed catalog',
    );
    expect(find.text('已验签'), findsOneWidget);
    final catalog = (await source.cached())!;
    final versions = catalog.mods
        .singleWhere((m) => m.info.slug == 'deepshawn')
        .versions;
    await press(t, 'official-filter-合集');
    await enter(t, 'official-search', '中国与日本');
    expect(control('official-deepshawn'), findsOneWidget);
    for (final retired in ['buoy', 'relay', 'china', 'japan']) {
      expect(control('official-$retired'), findsNothing);
    }
    await press(t, 'official-deepshawn');
    expect(find.text('官方只读'), findsOneWidget);
    Future<void> choose(String version) async {
      final i = versions.indexWhere((v) => v.version == version);
      expect(i, greaterThanOrEqualTo(0));
      await press(t, 'official-version');
      await press(t, 'official-version-$i');
    }

    Future<void> install(String version) async {
      await choose(version);
      await press(t, 'official-install');
      await awaitResult(
        () => repo.installedVersion('deepshawn@$version') != null,
        'install $version',
      );
    }

    Future<void> activate(String version) async {
      await press(t, 'official-activate');
      await awaitResult(
        () => repo.activeInstall?.key == 'deepshawn@$version',
        'activate $version',
      );
    }

    await install('1.0.0');
    expect(repo.activeInstall, isNull);
    await activate('1.0.0');
    final hash = currentPack(t).networkRulesHash;
    await install('1.0.1');
    expect(repo.activeInstall?.key, 'deepshawn@1.0.0');
    await activate('1.0.1');
    expect(currentPack(t).networkRulesHash, hash);
    await press(t, 'official-copy');
    await awaitResult(() => repo.mods.length == 1, 'copy');
    expect(repo.mods.single.profile.title, '中国与日本');
    final legacySlot = repo.activeInstall!.slot;
    expect(legacySlot, PackRepository.webSlot);
    await install('1.1.0');
    expect(repo.activeInstall?.key, 'deepshawn@1.0.1');
    await activate('1.1.0');
    final japan = currentPack(t);
    final updatedHash = japan.networkRulesHash;
    expect(updatedHash, isNot(hash));
    expect(repo.activeInstall!.slot, isNot(legacySlot));
    expect(japan.restoredCatalog, isNull);
    for (final nation in ['china', 'japan']) {
      expect(
        japan.rules.cards.values.where(
          (c) => c.collectible && c.faction == nation,
        ),
        hasLength(130),
      );
    }
    final decks = presets(japan, strict: true);
    expect(decks.where((d) => d.faction == 'japan'), hasLength(4));
    expect(decks.where((d) => d.faction == 'china'), hasLength(3));
    await choose('1.0.0');
    await activate('1.0.0');
    // Reconstruct the library from disk, without a store client or a
    // catalog cache. All three versions and the copy must still work.
    final fresh = disk();
    final loaded = await GameResources.load(
      base,
      MemoryStore(),
      repository: fresh,
    );
    expect(loaded.restoreFailed, isFalse);
    expect(loaded.initial.pack.networkRulesHash, hash);
    expect(fresh.activeInstall?.key, 'deepshawn@1.0.0');
    expect(fresh.mods.single.profile.title, '中国与日本');
    expect(fresh.installed, hasLength(3));
    for (final entry in fresh.installed) {
      final mod = await fresh.openOfficial(entry, builtIn: base);
      final isJapanUpdate = entry.release.version == '1.1.0';
      expect(
        base.withMod(mod).networkRulesHash,
        isJapanUpdate ? updatedHash : hash,
      );
      expect(entry.slot == legacySlot, !isJapanUpdate);
    }
  });
}
