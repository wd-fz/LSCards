import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/ui/editor/properties.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets(
    'editing an inactive mod protects its checkpoint, including changes in the card editor',
    (t) async {
      final repo = PackRepository(MemoryShelf());
      final store = MemoryStore();
      await repo.read();
      final mod = base.newMod(
        const ModProfile(id: 'bay', title: '海湾'),
        const FactionProfile(
          id: 'harp',
          title: '港口',
          headquarters: '船坞',
          color: 0x66bbaa,
        ),
        template: 'tide',
        starter: true,
      );
      final entry = await repo.add(mod);
      final deck = Deck.starter(mod.rules, 'harp', '守军');
      final vault = BattleVault(ModStore(store, entry.slot), mod);
      await t.runAsync(() async {
        final game = MatchController.start(
          mod,
          Lineup(a: deck, b: deck, seed: 18),
        );
        await vault.save(game);
        await game.close();
      });
      await mount(
        t,
        null,
        data: await GameResources.load(base, store, repository: repo),
      );
      await press(t, 'home-editor');
      await press(t, 'open-mod-0');
      await press(t, 'edit-mod');
      await enter(t, 'mod-name', '海湾演习');
      await press(t, 'mod-submit');
      expect(repo.mods.single.profile.title, '海湾演习');
      final message = find.text(base.lookup('mod.rulesChange')!);
      expect(message, findsNothing);
      await press(t, 'new-faction');
      await enter(t, 'mod-nation', '山地旅团');
      await press(t, 'mod-submit');
      expect(message, findsOneWidget);
      await tapText(t, '取消');
      expect(repo.mods.single.factions, 1);
      await press(t, 'edit-cards');
      await press(t, 'new-card');
      await enter(t, 'edit-title', '特遣队');
      await press(t, 'save-card');
      expect(message, findsOneWidget);
      await tapText(t, '取消');
      expect((await repo.open(entry.slot)).rulesHash, mod.rulesHash);
      expect(
        t.widget<CardProperties>(find.byType(CardProperties)).draft.title,
        '特遣队',
      );
      expect(await vault.hasPending(), isTrue);
      expect(repo.activeSlot, isNull);
      await press(t, 'save-card');
      await tapText(t, '保存');
      expect((await repo.open(entry.slot)).name('custom.1'), '特遣队');
      expect(await vault.hasPending(), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  for (final dims in const [
    Size(1280, 800),
    Size(390, 844),
    Size(844, 390),
    Size(320, 568),
  ]) {
    testWidgets(
      'fresh mod, separate ally, card editing and activation at $dims',
      (t) async {
        final w = dims.width.round();
        final data = await boot(t, viewport: dims);
        final repo = data.repository;
        await press(t, 'home-editor');
        await capture(t, 'library-$w');
        await press(t, 'new-mod');
        await enter(t, 'mod-name', '海角防线');
        await enter(t, 'mod-nation', '灯塔卫队');
        await enter(t, 'mod-hq', '晨光港');
        await capture(t, 'create-mod-$w');
        await press(t, 'mod-submit');
        expect(repo.mods, hasLength(1));
        final slot = repo.mods.single.slot;
        final fresh = await repo.open(slot);
        expect(fresh.rules.factions.keys, ['faction']);
        expect(fresh.name('faction.hq'), '晨光港');
        expect(fresh.name('faction'), '灯塔卫队');
        expect(fresh.rules['faction.hq'].health, 20);
        expect(
          Deck.starter(fresh.rules, 'faction', '灯塔卫队').inspect(fresh.rules),
          isEmpty,
        );
        expect(repo.activeSlot, isNull);
        await press(t, 'new-faction');
        await press(t, 'choice-ally');
        expect(by('mod-hq'), findsNothing);
        await enter(t, 'mod-nation', '岛屿巡逻队');
        await press(t, 'mod-kit');
        await capture(t, 'ally-form-$w');
        await press(t, 'mod-submit');
        final ally = await repo.open(slot);
        expect(ally.rules.factions['faction-2']!.allyOnly, isTrue);
        expect(ally.rules.cards.length, fresh.rules.cards.length);
        expect(ally.name('faction-2'), '岛屿巡逻队');
        await capture(t, 'overview-$w');
        await press(t, 'mod-cards-faction-2');
        CardDef draft() =>
            t.widget<CardProperties>(find.byType(CardProperties)).draft.card;
        expect(draft().faction, 'faction-2');
        await enter(t, 'edit-title', '海角巡逻兵');
        await press(t, 'edit-rarity');
        expect(by('edit-rarity-3'), findsNothing);
        await press(t, 'edit-rarity-2');
        expect(draft().rarity, Rarity.special);
        await press(t, 'save-card');
        expect((await repo.open(slot)).name('custom.1'), '海角巡逻兵');
        expect(repo.activeSlot, isNull);
        expect(currentPack(t), same(base));
        await back(t);
        await press(t, 'enable-mod');
        expect(repo.activeSlot, slot);
        expect(currentPack(t).rules['custom.1'].faction, 'faction-2');
        await back(t);
        await capture(t, 'my-mods-$w');
        await back(t);
        await capture(t, 'mod-home-$w');
        await press(t, 'home-decks');
        await press(t, 'new-blank');
        if (w < 855) await press(t, 'choice-true');
        await press(t, 'ally-faction');
        await tapText(t, '岛屿巡逻队');
        if (w < 855) await press(t, 'choice-false');
        await enter(t, 'find-card', '海角巡逻兵');
        await press(t, 'more-custom.1');
        expect(t.widget<IconButton>(by('more-custom.1')).onPressed, isNotNull);
        await press(t, 'more-custom.1');
        expect(t.widget<IconButton>(by('more-custom.1')).onPressed, isNull);
        if (w < 855) await press(t, 'choice-true');
        await press(t, 'fill-list');
        await press(t, 'save-deck');
        expect(find.text('39 / 39'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'rename, copy, delete, and enforce elite restrictions on reassignment',
    (t) async {
      final data = await boot(t);
      final repo = data.repository;
      await press(t, 'home-editor');
      await press(t, 'new-mod');
      await press(t, 'mod-submit');
      expect(find.text(base.lookup('mod.issue.title')!), findsOneWidget);
      await enter(t, 'mod-name', '山城防线');
      await press(t, 'mod-more');
      await enter(t, 'mod-author', '小舟');
      await enter(t, 'mod-identifier', 'city');
      await enter(t, 'mod-nationId', 'hill');
      await press(t, 'mod-submit');
      final slot = repo.mods.single.slot;
      final original = await repo.open(slot);
      expect(original.id, 'city');
      expect(ModProfile.read(original).author, '小舟');
      await press(t, 'edit-mod');
      await enter(t, 'mod-name', '海陆演习');
      await enter(t, 'mod-version', '2.0');
      await enter(t, 'mod-summary', '夺取狭长的海岸');
      await press(t, 'mod-submit');
      expect(repo.entry(slot).profile.title, '海陆演习');
      expect(repo.entry(slot).profile.version, '2.0');
      await press(t, 'mod-edit-hill');
      await enter(t, 'mod-hq', '东港');
      await enter(t, 'mod-nation', '山城');
      await press(t, 'mod-color-2');
      await press(t, 'mod-submit');
      final edited = await repo.open(slot);
      expect(edited.name('hill.hq'), '东港');
      expect(edited.rulesHash, original.rulesHash);
      expect(edited.cosmeticHash, isNot(original.cosmeticHash));
      await press(t, 'new-faction');
      await press(t, 'choice-ally');
      await enter(t, 'mod-nation', '海岸守军');
      await press(t, 'mod-submit');
      await press(t, 'mod-cards-hill');
      await press(t, 'new-card');
      await press(t, 'edit-rarity');
      await press(t, 'edit-rarity-3');
      CardDef draft() =>
          t.widget<CardProperties>(find.byType(CardProperties)).draft.card;
      expect(draft().rarity, Rarity.elite);
      await press(t, 'edit-faction');
      await press(t, 'edit-faction-1');
      expect(draft().rarity, Rarity.special);
      expect(draft().faction, 'faction');
      await press(t, 'save-card');
      await back(t);
      await press(t, 'nation-menu-hill');
      expect(
        t.widget<PopupMenuItem<String>>(by('remove-hill')).enabled,
        isFalse,
      );
      await back(t);
      expect((await repo.open(slot)).rules.factions, hasLength(2));
      await press(t, 'nation-menu-faction');
      await press(t, 'remove-faction');
      await tapText(t, '删除');
      final smaller = await repo.open(slot);
      expect(smaller.rules.factions.keys, ['hill']);
      expect(smaller.rules.cards.containsKey('custom.1'), isFalse);
      await back(t);
      await press(t, 'mod-menu-0');
      await press(t, 'mod-menu-duplicate');
      await enter(t, 'mod-name', '海陆演习二');
      await press(t, 'mod-submit');
      expect(repo.mods, hasLength(2));
      final copy = repo.mods.singleWhere((m) => m.slot != slot);
      expect(copy.profile.id, isNot('city'));
      expect((await repo.open(copy.slot)).rulesHash, smaller.rulesHash);
      await press(t, 'enable-mod');
      await back(t);
      await press(t, 'mod-menu-0');
      await press(t, 'mod-menu-delete');
      await tapText(t, '删除');
      expect(repo.mods.single.slot, slot);
      expect(repo.activeSlot, isNull);
      expect(currentPack(t), same(base));
      expect(t.takeException(), isNull);
    },
  );
}
