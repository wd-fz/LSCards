import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/platform/shelf_io.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';

final class FailingShelf implements PackShelf {
  final data = MemoryShelf();
  bool fail = false;
  @override
  Future<Uint8List?> read([String key = 'active']) => data.read(key);
  @override
  Future<void> write(Uint8List? bytes, [String key = 'active']) async {
    if (fail && key == catalogKey) throw const FileSystemException('No room');
    await data.write(bytes, key);
  }
}

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final mod = base.newMod(
    const ModProfile(id: 'sea', title: '海上演习'),
    const FactionProfile(
      id: 'sail',
      title: '东舰队',
      headquarters: '码头',
      color: 0xaaaaaa,
    ),
    template: 'tide',
    starter: true,
  );
  final deck = Deck.starter(mod.rules, 'sail', '南岸');

  test('switching two identical imports isolates decks and checkpoints, including after restart', () async {
    final shelf = MemoryShelf();
    final store = MemoryStore();
    final data = await GameResources.load(
      base,
      store,
      repository: PackRepository(shelf),
    );
    final container = ProviderContainer(
      overrides: [resourcesProvider.overrideWithValue(data)],
    );
    addTearDown(container.dispose);
    final ctl = container.read(deskProvider.notifier);
    Desk desk() => container.read(deskProvider);
    final left = await ctl.addMod(mod);
    final right = await ctl.addMod(mod);
    expect(left.slot, isNot(right.slot));
    expect(desk().mods.length, 2);
    expect(desk().pack, same(base));
    await ctl.selectMod(left.slot);
    await ctl.saveDeck(deck);
    final session = await ctl.start(Lineup(a: deck, b: deck, seed: 123));
    await session.close();
    await ctl.selectMod(right.slot);
    expect(desk().saved, isEmpty);
    expect(desk().pending, isFalse);
    final renamed = mod.withProfile(const ModProfile(id: 'sea', title: '二号演习'));
    await ctl.saveMod(left, renamed);
    expect(desk().pack.name('sea'), '海上演习');
    expect(desk().pending, isFalse);
    await ctl.selectMod(left.slot);
    expect(desk().pack.name('sea'), '二号演习');
    expect(desk().pending, isTrue);
    expect(desk().saved.single.code, deck.code);
    final restarted = await GameResources.load(
      base,
      store,
      repository: PackRepository(shelf),
    );
    expect(restarted.initial.slot, left.slot);
    expect(restarted.initial.mods.length, 2);
    expect(restarted.initial.pending, isTrue);
    final restored = await ctl.resume();
    await restored.close();
    await ctl.deleteMod(left.slot);
    expect(desk().pack, same(base));
    expect(desk().slot, isNull);
    expect(desk().mods.single.slot, right.slot);
    expect(
      await BattleVault(ModStore(store, left.slot), mod).hasPending(),
      isFalse,
    );
    expect(await data.repository.read(), isNull);
    expect((await data.repository.open(right.slot)).name('sea'), '海上演习');
  });

  test('legacy slot migrates without changing the source pack or copying decks again', () async {
    final shelf = MemoryShelf();
    final store = MemoryStore();
    final raw = mod.encode();
    await shelf.write(raw);
    await DeckLibrary(store, mod.id, mod.rules).save(deck);
    final oldGame = MatchController.start(
      mod,
      Lineup(a: deck, b: deck, seed: 173),
    );
    await BattleVault(store, mod).save(oldGame);
    final oldHash = oldGame.stateHash;
    await oldGame.close();
    final res = await GameResources.load(
      base,
      store,
      repository: PackRepository(shelf),
    );
    expect(res.restoreFailed, isFalse);
    final slot = res.initial.slot!;
    expect(res.initial.pending, isTrue);
    final merged = res.initial.pack;
    final pending = await BattleVault(ModStore(store, slot), merged).pending();
    final resumed = MatchController.resume(merged, pending!);
    expect(resumed.stateHash, oldHash);
    expect(resumed.log.rulesHash, mod.rulesHash);
    await resumed.close();
    expect(res.initial.mods.single.legacy, isTrue);
    expect(res.initial.saved.single.name, deck.name);
    expect(await shelf.read(), raw);
    await DeckLibrary(
      ModStore(store, slot),
      mod.id,
      mod.rules,
    ).remove(deck.name);
    await res.repository.select(null);
    final inactive = await GameResources.load(
      base,
      store,
      repository: PackRepository(shelf),
    );
    expect(inactive.initial.pack, same(base));
    await inactive.repository.select(slot);
    final active = await GameResources.load(
      base,
      store,
      repository: PackRepository(shelf),
    );
    expect(active.initial.saved, isEmpty);
    expect(active.initial.pack.rulesHash, base.withMod(mod).rulesHash);
    expect(await DeckLibrary(store, mod.id, mod.rules).load(), hasLength(1));
  });

  test('failed index write, stale editor or stale browser tab cannot replace a saved mod', () async {
    final shelf = FailingShelf();
    final repo = PackRepository(shelf);
    await repo.read();
    final first = await repo.add(mod);
    await repo.select(first.slot);
    final otherTab = PackRepository(shelf);
    await otherTab.read();
    final changed = mod.withProfile(const ModProfile(id: 'sea', title: '改名'));
    shelf.fail = true;
    await expectLater(
      repo.setAddons({FactionAddon.china}),
      throwsA(isA<FileSystemException>()),
    );
    expect(repo.addons, isEmpty);
    await expectLater(
      repo.update(first, changed),
      throwsA(isA<FileSystemException>()),
    );
    expect((await repo.read())!.name('sea'), '海上演习');
    expect(await shelf.read(first.blob), isNotNull);
    shelf.fail = false;
    await repo.update(first, changed);
    expect(await shelf.read(first.blob), isNull);
    await expectLater(repo.update(first, mod), throwsA(ModIssue.stale));
    await expectLater(otherTab.add(mod), throwsA(ModIssue.stale));
    final restored = PackRepository(shelf);
    expect((await restored.read())!.name('sea'), '改名');
    expect(restored.mods.length, 1);
  });

  test(
    'removing a missing active archive still permits recovery of other mods',
    () async {
      final shelf = MemoryShelf();
      final repo = PackRepository(shelf);
      await repo.read();
      final first = await repo.add(mod);
      final second = await repo.add(mod);
      await repo.select(first.slot);
      await shelf.write(null, first.blob);
      final fallback = await GameResources.load(
        base,
        MemoryStore(),
        repository: PackRepository(shelf),
      );
      expect(fallback.restoreFailed, isTrue);
      expect(fallback.initial.pack, same(base));
      expect(fallback.initial.slot, isNull);
      expect(fallback.initial.mods.length, 2);
      await fallback.repository.remove(first.slot);
      expect(
        (await fallback.repository.select(second.slot))!.rulesHash,
        mod.rulesHash,
      );
    },
  );

  test(
    'native archive writes are scoped and survive a fresh repository instance',
    () async {
      final directory = await Directory.systemTemp.createTemp('mods-native-');
      addTearDown(() => directory.delete(recursive: true));
      final shelf = NativeShelf(() async => directory);
      final repo = PackRepository(shelf);
      await repo.read();
      final entry = await repo.add(mod);
      await repo.select(entry.slot);
      expect((await PackRepository(shelf).read())!.rulesHash, mod.rulesHash);
      await expectLater(
        shelf.write(mod.encode(), '../bad'),
        throwsFormatException,
      );
      await repo.remove(entry.slot);
      expect(await PackRepository(shelf).read(), isNull);
      expect(await shelf.read(entry.blob), isNull);
      expect(
        directory
            .listSync(recursive: true)
            .where((f) => f.path.endsWith('.new')),
        isEmpty,
      );
    },
  );
}
