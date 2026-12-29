import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/official_catalog.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/platform/shelf_io.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';

import '../support/official_fixtures.dart';
import '../training_solutions.dart';

class _FullShelf implements PackShelf {
  final data = <String, Uint8List>{};
  bool full = false;
  @override
  Future<Uint8List?> read([String key = 'active']) async => data[key];
  @override
  Future<void> write(Uint8List? bytes, [String key = 'active']) async {
    if (full && key == catalogKey) throw const FileSystemException('full');
    if (bytes == null) {
      data.remove(key);
    } else {
      data[key] = bytes;
    }
  }
}

ProviderContainer _container(GameResources game) {
  final c = ProviderContainer(
    overrides: [resourcesProvider.overrideWithValue(game)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late KPack base;
  late OfficialCatalog catalog;
  setUpAll(() async {
    base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
    catalog = await OfficialCatalog.verify(catalogBytes());
  });

  test('offline native install, independent editing, live update, rollback and retained saves', () async {
    final dir = await Directory.systemTemp.createTemp('ls-official-');
    addTearDown(() => dir.delete(recursive: true));
    final store = MemoryStore();
    Future<GameResources> boot() => GameResources.load(
      base,
      store,
      repository: PackRepository(NativeShelf(() async => dir)),
    );
    final game = await boot();
    final repo = game.repository;
    final provider = _container(game);
    final desk = provider.read(deskProvider.notifier);
    Desk read() => provider.read(deskProvider);
    final previous = await desk.installOfficial(
      download(catalog, 'relay', '1.0.0'),
    );
    expect(repo.activeInstall, isNull);
    expect(read().pack, same(base));
    expect(repo.mods, isEmpty);
    expect(() => repo.entry(previous.slot), throwsA(ModIssue.missing));
    await expectLater(repo.remove(previous.slot), throwsA(ModIssue.missing));
    await desk.selectOfficial(previous);
    final deck = presets(read().pack)
        .firstWhere((d) => !base.rules.factions.containsKey(d.faction))
        .copyWith(name: '旧版接力');
    await desk.saveDeck(deck);
    final match = await desk.start(Lineup(a: deck, b: deck, seed: 778));
    final original = read().pack;
    final revision = match.view!.turn;
    final next = await desk.installOfficial(download(catalog, 'relay'));
    expect(repo.activeInstall?.key, previous.key);
    expect(repo.installed, hasLength(2));
    expect(match.view!.turn, revision);
    expect(read().pack, same(original));
    expect(read().pending, isTrue);
    await match.close();
    await desk.selectOfficial(next);
    expect(read().saved.single.code, deck.code);
    expect(read().pack.networkRulesHash, original.networkRulesHash);
    expect(repo.activeSlot, previous.slot);
    expect(repo.activeInstall?.blob, isNot(previous.blob));
    final resumed = await desk.resume();
    expect(resumed.view!.turn, revision);
    await resumed.close();
    await expectLater(
      desk.uninstallOfficial(next),
      throwsA(OfficialIssue.active),
    );
    final fresh = await boot();
    expect(fresh.restoreFailed, isFalse);
    expect(fresh.repository.activeInstall?.key, next.key);
    expect(fresh.initial.saved.single.name, deck.name);
    expect(fresh.initial.pending, isTrue);
    expect(fresh.initial.pack.rulesHash, original.rulesHash);
    final copy = await desk.copyOfficial(next);
    expect(copy.slot, isNot(next.slot));
    final editable = await repo.open(copy.slot);
    expect(editable.files.containsKey('assets/art/tide.webp'), isTrue);
    await desk.saveMod(
      copy,
      editable.withProfile(
        ModProfile(id: editable.id, title: '独立接力', author: '玩家'),
      ),
    );
    expect((await repo.openOfficial(next)).name(next.release.info.id), '信号群岛');
    expect(repo.activeInstall?.key, next.key);
    await desk.selectMod(copy.slot);
    expect(read().saved, isEmpty);
    expect(read().pending, isFalse);
    await desk.selectOfficial(previous);
    expect(read().pack.networkRulesHash, original.networkRulesHash);
    expect(read().pending, isTrue);
    // A second catalog entry with damaged bytes cannot be a fallback.
    await desk.selectMod(null);
    await repo.shelf.write(releaseBytes('relay')..[42] ^= 1, next.blob);
    await expectLater(
      desk.uninstallOfficial(previous),
      throwsA(OfficialIssue.pending),
    );
    expect(repo.installed, hasLength(2));
    await repo.shelf.write(releaseBytes('relay'), next.blob);
    await desk.selectOfficial(previous);
    await desk.uninstallOfficial(next);
    expect(await repo.shelf.read(next.blob), isNull);
    expect(await repo.shelf.read(previous.blob), isNotNull);
    await desk.selectMod(null);
    await expectLater(
      desk.uninstallOfficial(previous),
      throwsA(OfficialIssue.pending),
    );
    await desk.selectOfficial(previous);
    await desk.discard();
    await desk.selectMod(null);
    await desk.uninstallOfficial(previous);
    final again = await desk.installOfficial(download(catalog, 'relay'));
    await desk.selectOfficial(again);
    expect(read().saved.single.name, deck.name);
    expect(repo.mods.single.slot, copy.slot);
    expect(await repo.archive(again.slot), releaseBytes('relay'));
    expect(
      dir.listSync(recursive: true).where((f) => f.path.endsWith('.new')),
      isEmpty,
    );
  });

  test('1.17.3 single-country downloads retain personal saves and metadata independently of official installs', () async {
    final shelf = MemoryShelf();
    final store = MemoryStore();
    const slot = '0123456789abcdef01234567';
    const blob = '123456789abcdef012345678';
    final cn = download(catalog, 'china', '1.0.0');
    final original = KPack.decode(cn.bytes);
    final copy = ModEntry.of(
      slot,
      blob,
      original,
      downloadSha: cn.release.file.sha256,
    );
    await shelf.write(cn.bytes, blob);
    await shelf.write(
      jsonBytes({
        'version': 1,
        'active': slot,
        'mods': [copy.toJson()],
      }),
      catalogKey,
    );
    Future<GameResources> boot() =>
        GameResources.load(base, store, repository: PackRepository(shelf));

    final loaded = await boot();
    expect(loaded.initial.slot, slot);
    expect(loaded.initial.pack.rules.cards, hasLength(556));
    final provider = _container(loaded);
    final desk = provider.read(deskProvider.notifier);
    final deck = presets(loaded.initial.pack)
        .firstWhere((d) => d.faction == 'china')
        .copyWith(name: '1.17.3 的个人卡组');
    await desk.saveDeck(deck);
    final signed = await desk.installOfficial(cn);
    expect(signed.slot, isNot(slot));
    expect(loaded.repository.activeSlot, slot);
    await desk.selectOfficial(signed);
    expect(provider.read(deskProvider).saved, isEmpty);
    final restarted = await boot();
    expect(restarted.initial.slot, signed.slot);
    expect(
      restarted.repository.entry(slot).downloadSha,
      cn.release.file.sha256,
    );
    final user = _container(restarted);
    final next = user.read(deskProvider.notifier);
    await next.selectMod(slot);
    expect(user.read(deskProvider).saved.single.code, deck.code);
    expect(restarted.repository.activeInstall, isNull);
    await next.saveMod(restarted.repository.entry(slot), original);
    expect(restarted.repository.entry(slot).downloadSha, isNull);
    expect(await shelf.read(signed.blob), cn.bytes);
    expect(restarted.repository.installed.single.key, cn.release.key);
  });

  test('restoring web-deepshawn retains deck, lesson, replay, checkpoint and personal imports', () async {
    final shelf = MemoryShelf();
    final store = MemoryStore();
    Future<GameResources> boot() =>
        GameResources.load(base, store, repository: PackRepository(shelf));
    final old = await boot();
    final c = _container(old);
    final desk = c.read(deskProvider.notifier);
    final combined = download(catalog, 'deepshawn', '1.0.0');
    final signed = await desk.installOfficial(combined);
    await desk.selectOfficial(signed);
    final selected = c.read(deskProvider);
    final deck = presets(selected.pack)
        .firstWhere((d) => d.faction == 'china')
        .copyWith(name: '南京留守');
    final copy = await desk.addMod(
      KPack.decode(releaseBytes('deepshawn', '1.0.0')),
    );
    await desk.saveDeck(deck);
    final battle = await desk.start(Lineup(a: deck, b: deck, seed: 986));
    expect((await battle.submit(const Resign())).accepted, isTrue);
    await battle.close();
    final second = await desk.start(Lineup(a: deck, b: deck, seed: 298));
    await second.close();
    final lesson = (await TrainingLesson.load(
      selected.trainingPack,
      store,
    )).last;
    final training = lesson.start();
    for (final move in solutions[lesson.id]!) {
      expect((await training.submit(move)).accepted, isTrue);
    }
    expect(training.solved, isTrue);
    await training.close();
    final legacy = asJson(readJson((await shelf.read(catalogKey))!));
    // Simulate a 1.17 browser. Only the switch and the original slot exist.
    legacy.remove('official');
    legacy.remove('activeOfficial');
    legacy['webMod'] = 'web-deepshawn';
    await shelf.write(null, signed.blob);
    await shelf.write(jsonBytes(legacy), catalogKey);
    expect(legacy['webMod'], 'web-deepshawn');
    expect(legacy['official'], isNull);
    final vault = ModStore(store, PackRepository.webSlot);
    final prefix = 'friends.v1.${selected.pack.rulesHash}';
    await vault.put('$prefix.results', '{"wins":2,"losses":1,"recent":[]}');
    final pending = await boot();
    expect(pending.initial.pack, same(base));
    expect(pending.restoreFailed, isFalse);
    expect(pending.repository.needsWebRestore, isTrue);
    expect(pending.repository.installed, isEmpty);
    final recovered = await pending.repository.install(combined, base);
    expect((await boot()).repository.needsWebRestore, isTrue);
    await pending.repository.selectOfficial(recovered, base);
    final game = await boot();
    expect(game.repository.needsWebRestore, isFalse);
    expect(game.initial.slot, 'web-deepshawn');
    expect(game.repository.activeInstall?.key, 'deepshawn@1.0.0');
    expect(game.initial.saved.single.name, deck.name);
    expect(game.initial.stats.recent, hasLength(1));
    expect(game.initial.mods.single.slot, copy.slot);
    expect(
      game.initial.stats.recent.single.replay(game.initial.pack).winner,
      isNotNull,
    );
    expect(game.initial.pending, isTrue);
    expect(game.initial.pack.networkRulesHash, selected.pack.networkRulesHash);
    expect(
      await vault.get('$prefix.results'),
      '{"wins":2,"losses":1,"recent":[]}',
    );
    final after = await TrainingLesson.load(game.initial.trainingPack, store);
    expect(after, hasLength(31));
    expect(after.last.best, lesson.best);
    expect(after.last.best, isPositive);
    final offline = await boot();
    expect(offline.restoreFailed, isFalse);
    expect(offline.initial.saved.single.name, deck.name);
    expect(
      offline.initial.stats.recent.single.code,
      game.initial.stats.recent.single.code,
    );
    final d = _container(offline).read(deskProvider.notifier);
    await d.selectMod(null);
    await d.selectOfficial(offline.repository.installed.single);
    final resumed = await d.resume();
    await resumed.close();
  });

  test('full storage keeps the old browser switch and retries without silently enabling', () async {
    final shelf = _FullShelf();
    await shelf.write(
      jsonBytes({
        'version': 1,
        'mods': [],
        'active': null,
        'webMod': PackRepository.webSlot,
      }),
      catalogKey,
    );
    final previous = await shelf.read(catalogKey);
    Future<GameResources> boot() => GameResources.load(
      base,
      MemoryStore(),
      repository: PackRepository(shelf),
    );
    shelf.full = true;
    final game = await boot();
    expect(game.restoreFailed, isFalse);
    expect(game.initial.pack, same(base));
    expect(game.repository.needsWebRestore, isTrue);
    expect(game.repository.installed, isEmpty);
    final combined = download(catalog, 'deepshawn', '1.0.0');
    await expectLater(
      game.repository.install(combined, base),
      throwsA(isA<FileSystemException>()),
    );
    expect(shelf.data.keys, [catalogKey]);
    expect(await shelf.read(catalogKey), same(previous));
    shelf.full = false;
    final recovered = await boot();
    final item = await recovered.repository.install(combined, base);
    expect(recovered.repository.activeSlot, isNull);
    expect((await boot()).repository.needsWebRestore, isTrue);
    await recovered.repository.selectOfficial(item, base);
    expect((await boot()).repository.activeInstall?.key, 'deepshawn@1.0.0');
    // A legacy switch plus an existing compatible install works offline.
    final existing = asJson(readJson((await shelf.read(catalogKey))!));
    existing.remove('activeOfficial');
    existing['webMod'] = PackRepository.webSlot;
    existing['webChoice'] = item.key;
    await shelf.write(jsonBytes(existing), catalogKey);
    final migrated = await boot();
    expect(migrated.repository.needsWebRestore, isFalse);
    expect(migrated.repository.activeInstall?.key, item.key);
    expect(migrated.initial.pack.rules.cards, hasLength(604));
  });

  test('parallel native writers cannot displace one another', () async {
    final dir = await Directory.systemTemp.createTemp('ls-race-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = PackRepository(NativeShelf(() async => dir));
    final peer = PackRepository(NativeShelf(() async => dir));
    await repo.read();
    await peer.read();
    Future<bool> insert(PackRepository r, String slug) async {
      try {
        await r.install(download(catalog, slug), base);
        return true;
      } on ModIssue catch (e) {
        expect(e, ModIssue.stale);
        return false;
      }
    }

    final saved = await Future.wait([
      insert(repo, 'buoy'),
      insert(peer, 'relay'),
    ]);
    expect(saved.where((v) => v), hasLength(1));
    final next = PackRepository(NativeShelf(() async => dir));
    await next.read();
    expect(next.installed, hasLength(1));
    expect(await next.openOfficial(next.installed.single), isA<KPack>());
    expect(
      dir.listSync(recursive: true).where((f) => f.path.endsWith('.kpack')),
      hasLength(1),
    );
  });

  test('corrupted disk data cannot replace a working selection and is never auto-activated', () async {
    final shelf = MemoryShelf();
    final repo = PackRepository(shelf);
    await repo.read();
    final live = await repo.install(download(catalog, 'relay'), base);
    final inactive = await repo.install(download(catalog, 'buoy'), base);
    await repo.selectOfficial(live, base);
    await shelf.write(releaseBytes('buoy')..[77] ^= 1, inactive.blob);
    await expectLater(
      repo.selectOfficial(inactive, base),
      throwsA(OfficialIssue.checksum),
    );
    expect(repo.activeInstall, live);
    await shelf.write(Uint8List(0), live.blob);
    final boot = await GameResources.load(
      base,
      MemoryStore(),
      repository: PackRepository(shelf),
    );
    expect(boot.restoreFailed, isTrue);
    expect(boot.initial.pack, same(base));
    expect(boot.initial.slot, isNull);
    expect(boot.repository.installed, hasLength(2));
  });
}
