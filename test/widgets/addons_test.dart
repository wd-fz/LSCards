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

  testWidgets('升级后保留中国卡组，提示开启对应附加包', (t) async {
    final store = MemoryStore();
    final expanded = await PackRepository(MemoryShelf())
        .loadBuiltIn(base, {FactionAddon.china});
    final deck = presets(expanded)
        .firstWhere((d) => d.faction == 'china')
        .copyWith(name: '南京守军');
    await DeckLibrary(store, expanded.id, expanded.rules).save(deck);
    final data = await GameResources.load(base, store);
    expect(data.initial.saved.single.code, deck.code);
    await mount(t, null, data: data);
    await press(t, 'home-decks');
    expect(find.text('南京守军'), findsOneWidget);
    expect(find.textContaining('请在模组工坊启用中国附加包'), findsOneWidget);
    await back(t);
    await press(t, 'home-editor');
    await press(t, 'addon-china');
    await back(t);
    await press(t, 'home-decks');
    expect(find.textContaining('请在模组工坊启用'), findsNothing);
    await press(t, 'edit-南京守军');
    expect(t.takeException(), isNull);
  });

  test('附加包与模组同存，重启、编辑、停用和删除都保留应有的牌组', () async {
    final shelf = MemoryShelf();
    final store = MemoryStore();
    Future<GameResources> boot() =>
        GameResources.load(base, store, repository: PackRepository(shelf));
    final game = await boot();
    final provider = ProviderContainer(
      overrides: [resourcesProvider.overrideWithValue(game)],
    );
    addTearDown(provider.dispose);
    final ctl = provider.read(deskProvider.notifier);
    Desk desk() => provider.read(deskProvider);
    expect(game.repository.addons, isEmpty);
    expect(desk().playable, hasLength(10));
    final raw = KPack.decode(
      File('docs/examples/cape-defense.kpack').readAsBytesSync(),
    );
    final entry = await ctl.addMod(raw);
    await ctl.selectMod(entry.slot);
    final original = await game.repository.archive(entry.slot);
    expect(desk().pack.name('faction.hq'), '晨光港');
    expect(desk().pack.rules.cards.containsKey('tide.scout'), isTrue);
    expect(desk().playable.length, greaterThan(10));
    await ctl.setAddon(FactionAddon.china, true);
    final deck = presets(desk().pack).firstWhere((d) => d.faction == 'china');
    await ctl.saveDeck(deck);
    await ctl.setAddon(FactionAddon.japan, true);
    expect(
      desk().pack.rules.factions.keys,
      containsAll(['tide', 'china', 'japan', 'faction']),
    );
    expect((await boot()).initial.pack.rulesHash, desk().pack.rulesHash);
    expect(await game.repository.archive(entry.slot), same(original));
    await ctl.setAddon(FactionAddon.china, false);
    expect(desk().playable.where((d) => d.faction == 'china'), isEmpty);
    expect(desk().pack.rules.factions.containsKey('japan'), isTrue);
    final updated = raw.withProfile(ModProfile(id: raw.id, title: '海角测试'));
    await ctl.saveMod(entry, updated);
    expect(desk().pack.name(raw.id), '海角测试');
    expect(
      desk().pack.rules.factions.keys,
      containsAll(['tide', 'japan', 'faction']),
    );
    final restart = await boot();
    expect(restart.repository.addons, {FactionAddon.japan});
    expect(restart.initial.pack.rulesHash, desk().pack.rulesHash);
    expect(restart.initial.saved.single.code, deck.code);
    await ctl.setAddon(FactionAddon.china, true);
    expect(desk().saved.single.inspect(desk().pack.rules), isEmpty);
    await ctl.selectMod(null);
    expect(desk().pack.rules.cards, hasLength(604));
    await ctl.selectMod(entry.slot);
    await ctl.deleteMod(entry.slot);
    expect(desk().pack.rules.cards, hasLength(604));
    await ctl.setAddon(FactionAddon.china, false);
    await ctl.setAddon(FactionAddon.japan, false);
    expect((await boot()).initial.pack, same(base));
  });

  for (final viewport in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('工坊独立开关、组合牌库和原包导出 $viewport', (t) async {
      final files = Exchange();
      final raw = KPack.decode(
        File('docs/examples/cape-defense.kpack').readAsBytesSync(),
      );
      final repo = PackRepository(MemoryShelf());
      await repo.read();
      final copy = await repo.add(raw);
      await repo.select(copy.slot);
      final data = await GameResources.load(
        base,
        MemoryStore(),
        repository: repo,
      );
      await mount(t, null, data: data, viewport: viewport, files: files);
      await press(t, 'home-editor');
      expect(t.widget<SwitchListTile>(by('addon-china')).value, isFalse);
      expect(t.widget<SwitchListTile>(by('addon-japan')).value, isFalse);
      await capture(t, 'addons-${viewport.width.toInt()}');
      await press(t, 'export-active');
      final exported = KPack.decode(files.files.values.single);
      expect(exported.rulesHash, raw.rulesHash);
      expect(exported.rules.factions.containsKey('tide'), isFalse);
      await press(t, 'addon-china');
      expect(
        currentPack(t).rules.factions.keys,
        containsAll(['china', 'faction', 'tide']),
      );
      await press(t, 'addon-japan');
      expect(currentPack(t).rules.factions.containsKey('japan'), isTrue);
      await capture(t, 'addons-on-${viewport.width.toInt()}');
      await press(t, 'use-base');
      expect(currentPack(t).rules.cards, hasLength(604));
      await back(t);
      await press(t, 'home-decks');
      await press(t, 'new-blank');
      if (viewport.width < 855) await press(t, 'choice-true');
      final main = t.widget<DropdownButton<String>>(by('main-faction'));
      expect(
        main.items!.map((item) => item.value),
        containsAll(['tide', 'china', 'japan']),
      );
      expect(t.takeException(), isNull);
    });
  }
}
