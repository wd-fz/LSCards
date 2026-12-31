import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/network/room_protocol.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/official_catalog.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/friend_vault.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/store.dart';
import 'package:material_ui/material_ui.dart';

import '../support/official_fixtures.dart';
import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OfficialCatalog catalog;
  late MemoryShelf shelf;
  late MemoryStore store;
  late GameResources game;
  late ProviderContainer container;
  Desk desk() => container.read(deskProvider);
  DeskController ctl() => container.read(deskProvider.notifier);
  PackRepository repo() => game.repository;
  Future<GameResources> bootGame() =>
      GameResources.load(base, store, repository: PackRepository(shelf));
  Future<void> restart() async {
    game = await bootGame();
    expect(game.restoreFailed, isFalse);
    container = ProviderContainer(
      overrides: [resourcesProvider.overrideWithValue(game)],
    );
    addTearDown(container.dispose);
  }

  KPack local(String id, String nation) => base.newMod(
    ModProfile(id: id, title: '演习$id'),
    FactionProfile(
      id: nation,
      title: '卫队$nation',
      color: 0x65dec2,
      headquarters: '港口$nation',
    ),
    template: 'tide',
    starter: true,
  );

  setUpAll(() async {
    await prepareUi();
    catalog = await OfficialCatalog.verify(catalogBytes());
  });
  setUp(() async {
    shelf = MemoryShelf();
    store = MemoryStore();
    await restart();
  });

  test('independent official versions and a local mod survive reboot, rollback and removal', () async {
    final relay = await ctl().installOfficial(
      download(catalog, 'relay', '1.0.0'),
    );
    final buoy = await ctl().installOfficial(download(catalog, 'buoy'));
    final mine = await ctl().addMod(local('harp', 'harpIsle'));
    await ctl().selectOfficial(relay);
    await ctl().selectMod(mine.slot);
    await ctl().selectOfficial(buoy);
    final initial = desk();
    expect(
      initial.pack.rules.factions.keys,
      containsAll(['tide', 'relay', 'buoy', 'harpIsle']),
    );
    expect(repo().enabled.length, 3);
    expect(repo().enabled.selected(relay.key), isTrue);
    expect(repo().enabled.selected(buoy.key), isTrue);
    await expectLater(
      ctl().uninstallOfficial(relay),
      throwsA(OfficialIssue.active),
    );
    final next = await ctl().installOfficial(download(catalog, 'relay'));
    await ctl().selectOfficial(next);
    expect(repo().enabled.length, 3);
    expect(repo().enabled.selected(relay.key), isFalse);
    expect(desk().slot, initial.slot);
    expect(desk().pack.networkRulesHash, initial.pack.networkRulesHash);
    await restart();
    expect(desk().slot, initial.slot);
    expect(desk().pack.networkRulesHash, initial.pack.networkRulesHash);
    expect(repo().enabled.selected(next.key), isTrue);
    await ctl().selectOfficial(repo().installedVersion(relay.key)!);
    expect(repo().enabled.length, 3);
    await ctl().disableMod(buoy.slot);
    expect(desk().pack.rules.factions.containsKey('buoy'), isFalse);
    expect(desk().pack.rules.factions.keys, containsAll(['relay', 'harpIsle']));
    final modified = local(
      'harp',
      'harpIsle',
    ).withProfile(const ModProfile(id: 'harp', title: '新名'));
    await ctl().saveMod(repo().entry(mine.slot), modified);
    expect(desk().pack.name('harp'), '新名');
    await ctl().deleteMod(mine.slot);
    expect(desk().slot, relay.slot);
    expect(repo().enabled.length, 1);
    await ctl().disableMod(relay.slot);
    expect(desk().pack, same(base));
    expect((await bootGame()).initial.slot, isNull);
  });

  test('group checkpoints are isolated, resumable in either selection order and protected on uninstall', () async {
    final old = await ctl().installOfficial(
      download(catalog, 'deepshawn', '1.0.0'),
    );
    final extra = await ctl().addMod(local('island', 'harpIsle'));
    await ctl().selectOfficial(old);
    expect(desk().slot, PackRepository.webSlot);
    final stock = Deck.starter(desk().pack.rules, 'china', '旧网页卡组');
    await ctl().saveDeck(stock);
    await ctl().selectMod(extra.slot);
    expect(desk().saved, isEmpty);
    final group = desk().slot!;
    final hash = desk().pack.networkRulesHash;
    final deck = Deck.starter(desk().pack.rules, 'harpIsle', '组合演习');
    await ctl().saveDeck(deck);
    final session = await ctl().start(Lineup(a: deck, b: stock, seed: 233));
    await ctl().disableMod(extra.slot);
    expect(session.pack.networkRulesHash, hash);
    await session.close();
    expect(desk().pending, isFalse);
    expect(desk().saved.single.code, stock.code);
    expect(desk().slot, old.slot);
    await ctl().selectMod(null);
    await restart();
    final release = repo().installed.single;
    await expectLater(
      ctl().uninstallOfficial(release),
      throwsA(OfficialIssue.pending),
    );
    await ctl().selectMod(extra.slot);
    expect(desk().pending, isFalse);
    expect(
      await ctl().hasModCheckpoint(
        repo().entry(extra.slot),
        await repo().open(extra.slot),
      ),
      isTrue,
    );
    await ctl().selectOfficial(release);
    expect(desk().slot, group);
    expect(desk().pack.networkRulesHash, hash);
    expect(desk().saved.single.code, deck.code);
    expect(desk().pending, isTrue);
    final resumed = await ctl().resume();
    await resumed.close();
    await ctl().discard();
    final vault = FriendVault(ModStore(store, group), desk().pack);
    final ticket = RoomTicket.fresh(newInvitation()).bind(Side.b);
    await vault.remember(ticket);
    await ctl().selectMod(null);
    await expectLater(
      ctl().uninstallOfficial(release),
      throwsA(OfficialIssue.pending),
    );
    await vault.remember(ticket, forget: true);
    await ctl().uninstallOfficial(release);
    expect(repo().installed, isEmpty);
  });

  test('failed selection and failed edits roll back all components, even across competing tabs', () async {
    final a = await ctl().addMod(local('one', 'east'));
    final b = await ctl().addMod(local('two', 'west'));
    final collision = await ctl().addMod(local('three', 'east'));
    await ctl().selectMod(a.slot);
    await ctl().selectMod(b.slot);
    final index = await shelf.read(catalogKey);
    final selected = desk();
    await expectLater(
      ctl().selectMod(collision.slot),
      throwsA(ModIssue.modConflict),
    );
    await expectLater(
      ctl().saveMod(b, local('two', 'east')),
      throwsA(ModIssue.modConflict),
    );
    expect(await shelf.read(catalogKey), index);
    expect(desk(), same(selected));
    expect((await repo().open(b.slot)).rules.factions.keys, ['west']);
    final competing = (await bootGame()).repository;
    await competing.disable(a.slot, base);
    await expectLater(ctl().disableMod(b.slot), throwsA(ModIssue.stale));
    expect(desk().slot, selected.slot);
    await restart();
    expect(desk().slot, b.slot);
  });

  test('a tampered component never yields a partially enabled game, and can be disabled offline', () async {
    final first = await ctl().installOfficial(download(catalog, 'relay'));
    final other = await ctl().installOfficial(download(catalog, 'buoy'));
    await ctl().selectOfficial(first);
    await ctl().selectOfficial(other);
    await shelf.write(releaseBytes('relay')..[33] ^= 1, first.blob);
    final original = await shelf.read(catalogKey);
    await expectLater(
      ctl().disableMod(other.slot),
      throwsA(OfficialIssue.checksum),
    );
    expect(await shelf.read(catalogKey), original);
    final failed = await bootGame();
    expect(failed.restoreFailed, isTrue);
    expect(failed.initial.pack, same(base));
    expect(failed.initial.slot, isNull);
    expect(failed.repository.enabled.length, 2);
    await failed.repository.disable(first.slot, base);
    await restart();
    expect(desk().slot, other.slot);
  });
  for (final screen in [const Size(360, 740), const Size(1024, 640)]) {
    testWidgets(
      'workshop selects, exports, and stops one member at a time $screen',
      (t) async {
        final official = await ctl().installOfficial(download(catalog, 'buoy'));
        await ctl().selectOfficial(official);
        final a = await ctl().addMod(local('first', 'faction'));
        final b = await ctl().addMod(local('second', 'faction'));
        final data = await bootGame();
        final library = data.repository;
        final files = Exchange();
        await mount(t, null, viewport: screen, data: data, files: files);
        await press(t, 'home-editor');
        await press(t, 'activate-mod-0');
        await press(t, 'activate-mod-1');
        expect(library.enabled.length, 3);
        expect(library.enabled.contains(a.slot), isTrue);
        expect(library.enabled.contains(b.slot), isTrue);
        expect(currentPack(t).rules.cards.length, base.rules.cards.length + 33);
        await press(t, 'export-active');
        await t.tap(find.text('演习first').last);
        await t.pumpAndSettle();
        expect(files.files.keys, ['first.kpack']);
        expect(KPack.decode(files.files.values.single).rules.factions.keys, [
          'faction',
        ]);
        await press(t, 'deactivate-mod-1');
        expect(library.enabled.length, 2);
        expect(library.enabled.contains(a.slot), isFalse);
        await press(t, 'open-mod-0');
        await press(t, 'disable-mod');
        expect(library.activeSlot, official.slot);
        await back(t);
        await press(t, 'use-base');
        expect(library.enabled.length, 0);
        expect(currentPack(t), same(base));
        expect(t.takeException(), isNull);
      },
    );
  }
}
