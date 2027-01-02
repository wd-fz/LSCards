import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  testWidgets('touch search survives keyboard insets and edits in portrait', (
    t,
  ) async {
    await boot(t, viewport: const Size(390, 844));
    await t.ensureVisible(by('home-decks'));
    await click(t, 'home-decks');
    await click(t, 'new-blank');
    await t.tap(by('find-card'));
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    addTearDown(t.view.resetViewInsets);
    t.view.viewInsets = const FakeViewPadding(bottom: 340);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    t.testTextInput.enterText('迂回路线');
    await t.pumpAndSettle();
    expect(by('add-ridge.flank'), findsOneWidget);
    expect(by('add-tide.scout'), findsNothing);
    await t.tap(
      find.descendant(of: by('find-card'), matching: find.byIcon(Icons.close)),
    );
    await t.pumpAndSettle();
    expect(t.widget<TextField>(by('find-card')).controller!.text, isEmpty);
    await t.tap(by('find-card'));
    await t.pumpAndSettle();
    t.testTextInput.enterText('闪击');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(by('add-tide.scout'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('search accepts numbered titles in any common spelling', (
    t,
  ) async {
    final words = base.locales['zh_CN']!;
    final renamed = base.change({
      'locale/zh_CN.json': jsonBytes({
        ...words,
        'name.tide.scout': 'SCP-173',
        'name.ridge.flank': 'MTF Alpha-1 红右手',
        'alias.ridge.flank': '迂回路线',
      }),
    });
    final store = MemoryStore();
    await store.put('sound', 'off');
    await mount(t, null, data: await GameResources.load(renamed, store));
    await t.ensureVisible(by('home-decks'));
    await click(t, 'home-decks');
    await click(t, 'new-blank');
    for (final (query, hit, miss) in [
      ('SCP-173', 'tide.scout', 'ridge.flank'),
      ('scp173', 'tide.scout', 'ridge.flank'),
      ('SCP 173', 'tide.scout', 'ridge.flank'),
      ('ＳＣＰ－１７３', 'tide.scout', 'ridge.flank'),
      ('173', 'tide.scout', 'ridge.flank'),
      ('mtf alpha1', 'ridge.flank', 'tide.scout'),
      ('红右手 alpha', 'ridge.flank', 'tide.scout'),
      ('迂回路线', 'ridge.flank', 'tide.scout'),
    ]) {
      await t.enterText(by('find-card'), query);
      await t.pumpAndSettle();
      expect(by('add-$hit'), findsOneWidget, reason: query);
      expect(by('add-$miss'), findsNothing, reason: query);
    }
    // Separators alone still match literally instead of listing everything.
    await t.enterText(by('find-card'), '--');
    await t.pumpAndSettle();
    expect(by('add-tide.scout'), findsNothing);
  });

  testWidgets(
    'importing a borrowed elite identifies the rule and leaves the old list untouched',
    (t) async {
      await boot(t);
      await click(t, 'home-decks');
      await click(t, 'new-blank');
      final starter = Deck.starter(base.rules, 'tide', '联队');
      final borrowed = Deck('外军', 'tide', [
        'ember.titan',
        ...starter.cards.skip(1),
      ], ally: 'ember');
      await click(t, 'deck-import');
      await t.enterText(by('import-text'), borrowed.code);
      await click(t, 'import-ok');
      expect(find.text(base.lookup('deck.importAllyElite')!), findsOneWidget);
      expect(find.text('0 / 39'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final viewport in [
    const Size(1280, 800),
    const Size(390, 844),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    testWidgets('responsive command, setup and deck builder at $viewport', (
      t,
    ) async {
      final w = viewport.width.round();
      await boot(t, viewport: viewport);
      final version = File('pubspec.yaml')
          .readAsLinesSync()
          .singleWhere((line) => line.startsWith('version:'))
          .split(':')
          .last
          .trim()
          .split('+')
          .first;
      // The compact landscape menu trades its footer for room for controls.
      expect(
        find.text('V.$version'),
        viewport.height < 530 ? findsNothing : findsOneWidget,
      );
      await capture(t, 'home-$w');
      await click(t, 'home-start');
      await capture(t, 'setup-$w');
      await click(t, 'choice-MatchMode.hotseat');
      await back(t);
      await t.ensureVisible(by('home-decks'));
      await click(t, 'home-decks');
      await click(t, 'new-blank');
      await capture(t, 'deck-$w');
      await t.enterText(by('find-card'), '迂回路线');
      await t.pumpAndSettle();
      await click(t, 'add-ridge.flank');
      expect(by('inspect-dialog-ridge.flank'), findsOneWidget);
      await back(t);
      await t.ensureVisible(by('more-ridge.flank'));
      await t.pumpAndSettle();
      await click(t, 'more-ridge.flank');
      if (w < 855) await click(t, 'choice-true');
      expect(find.text('还差 38 张，总部自动加入'), findsOneWidget);
      await capture(t, 'list-$w');
      await t.ensureVisible(by('fill-list'));
      await click(t, 'fill-list');
      expect(find.text('39 / 39'), findsOneWidget);
      await click(t, 'save-deck');
      if (w < 855) await back(t);
      await back(t);
      await back(t);
      expect(by('home-start'), findsOneWidget);
      await click(t, 'home-settings');
      expect(by('switch-sound'), findsOneWidget);
      await back(t);
      await click(t, 'home-manual');
      await tapText(t, '战斗词条');
      expect(find.text('闪击'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'main and ally pickers, rarity filters and preserving saved choices',
    (t) async {
      final data = await boot(t);
      final library = DeckLibrary(data.store, base.id, base.rules);
      await click(t, 'home-decks');
      await click(t, 'new-blank');
      final main = t.widget<DropdownButton<String>>(by('main-faction'));
      expect(main.items!.map((i) => i.value), hasLength(5));
      expect(main.items!.map((i) => i.value), isNot(contains('dune')));
      await click(t, 'main-faction');
      await tapText(t, base.name('ember'));
      final ally = t.widget<DropdownButton<String>>(by('ally-faction'));
      expect(ally.items!.map((i) => i.value), hasLength(10));
      expect(ally.items!.map((i) => i.value), isNot(contains('ember')));
      await click(t, 'ally-faction');
      await tapText(t, base.name('dune'));
      await click(t, 'filter-rarity');
      await tapText(t, '精英');
      expect(by('add-ember.titan'), findsOneWidget);
      expect(by('add-ember.scout'), findsNothing);
      expect(by('add-tide.admiral'), findsNothing);
      expect(find.text('主国与盟国'), findsOneWidget);
      await click(t, 'more-ember.titan');
      expect(t.widget<IconButton>(by('more-ember.titan')).onPressed, isNull);
      expect(
        t.widget<IconButton>(by('deck.add-ember.titan')).onPressed,
        isNull,
      );
      await click(t, 'filter-faction');
      await tapText(t, base.name('tide'));
      expect(by('add-tide.admiral'), findsNothing);
      expect(find.text('盟国不能携带精英牌'), findsOneWidget);
      await click(t, 'filter-faction');
      await tapText(t, '主国与盟国');
      expect(by('add-tide.admiral'), findsNothing);
      await click(t, 'add-ember.titan');
      expect(by('inspect-dialog-ember.titan'), findsOneWidget);
      await back(t);
      await click(t, 'fill-list');
      await click(t, 'save-deck');
      final choice = (await library.load()).single;
      expect(choice.faction, 'ember');
      expect(choice.ally, 'dune');
      expect(choice.alliedCount(base.rules), 12);
      expect(choice.counts['ember.titan'], 1);
      await click(t, 'ally-faction');
      await tapText(t, base.name('reef'));
      expect(find.textContaining('移除 12 张'), findsOneWidget);
      await tapText(t, '取消');
      expect(
        t.widget<DropdownButton<String>>(by('ally-faction')).value,
        'dune',
      );
      expect(find.text('39 / 39'), findsOneWidget);
      await capture(t, 'coalition');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'choosing to play second starts the bot and offers five visible cards',
    (t) async {
      final data = await boot(t);
      final vault = BattleVault(data.store, base);
      await click(t, 'home-start');
      await click(t, 'opening-order');
      await tapText(t, '我方后手');
      await click(t, 'enter-battle');
      expect(by('mulligan-4'), findsOneWidget);
      expect((await vault.pending())!.setup.first.name, 'b');
      await click(t, 'mulligan-go');
      expect(by('reserve'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('deck search, import, save, rename, reopen, delete and share', (
    t,
  ) async {
    final data = await boot(t);
    final saved = DeckLibrary(data.store, base.id, base.rules);
    await click(t, 'home-decks');
    await click(t, 'new-blank');
    await t.enterText(by('find-card'), '闪击');
    await t.pumpAndSettle();
    expect(by('add-ridge.flank'), findsNothing);
    expect(by('add-tide.scout'), findsOneWidget);
    await click(t, 'filter-kind');
    await tapText(t, '步兵');
    await click(t, 'more-tide.scout');
    await click(t, 'fill-list');
    await t.enterText(by('deck-name'), '第一舰队');
    await click(t, 'save-deck');
    final first = (await saved.load()).single;
    await click(t, 'deck-share');
    expect(t.widget<SelectableText>(by('share-code')).data, first.code);
    await tapText(t, '关闭');
    await click(t, 'deck-create');
    await click(t, 'deck-import');
    final ally = Deck.starter(base.rules, 'ridge', '远山');
    await t.enterText(by('import-text'), ally.code);
    await click(t, 'import-ok');
    await click(t, 'save-deck');
    expect((await saved.load()).length, 2);
    await click(t, 'deck-open');
    await click(t, 'deck-open-第一舰队');
    await t.enterText(by('deck-name'), '近海');
    await click(t, 'save-deck');
    expect((await saved.load()).first.name, '近海');
    await click(t, 'delete-deck');
    await tapText(t, '删除');
    expect((await saved.load()).single.code, ally.code);
  });

  testWidgets(
    'open a match, checkpoint, restore, finish, then scrub and share a verified replay',
    (t) async {
      final data = await boot(t);
      final vault = BattleVault(data.store, base);
      await click(t, 'home-start');
      await click(t, 'choice-Difficulty.veteran');
      await click(t, 'choose-a');
      await click(t, 'choose-deck-1');
      await click(t, 'enter-battle');
      await click(t, 'mulligan-go');
      expect((await vault.pending())!.setup.a.faction, 'ridge');
      await click(t, 'battle-menu');
      await tapText(t, '保存并离开');
      expect(by('home-resume'), findsOneWidget);
      await click(t, 'home-resume');
      expect(by('end-turn'), findsOneWidget);
      await click(t, 'battle-menu');
      await tapText(t, '认输');
      await tapText(t, '确认');
      expect(by('final-result'), findsOneWidget);
      await click(t, 'result-report');
      expect(find.text('3 / 3'), findsOneWidget);
      await click(t, 'report-start');
      await click(t, 'report-go');
      expect(by('replay-branch'), findsOneWidget);
      await back(t);
      expect(by('final-result'), findsOneWidget);
      await click(t, 'return-home');
      expect(await vault.hasPending(), isFalse);
      await click(t, 'home-record');
      await click(t, 'open-replay-0');
      await click(t, 'replay-next');
      await click(t, 'replay-switch');
      expect(find.text('1 / 3'), findsOneWidget);
      await capture(t, 'replay');
      await click(t, 'replay-play');
      await t.pump(const Duration(milliseconds: 1350));
      await click(t, 'replay-play');
      await back(t);
      await click(t, 'share-replay-0');
      final code = t.widget<SelectableText>(by('share-code')).data!;
      expect(code, startsWith('LSR1.'));
      await tapText(t, '关闭');
      await click(t, 'open-replay-code');
      await t.enterText(by('import-text'), code);
      await click(t, 'import-ok');
      expect(by('replay-next'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('pick 39 cards, undo one round, accept the draft and save it', (
    t,
  ) async {
    final data = await boot(t);
    await click(t, 'home-decks');
    await click(t, 'new-blank');
    await click(t, 'deck-draft');
    await capture(t, 'draft');
    await click(t, 'offer-0');
    await click(t, 'inspect-pick-0');
    await click(t, 'draft-undo');
    for (var i = 0; i < deckSize; i++) {
      await click(t, 'offer-pick-0');
    }
    await click(t, 'draft-use');
    await click(t, 'save-deck');
    final deck = (await DeckLibrary(
      data.store,
      base.id,
      base.rules,
    ).load()).single;
    expect(deck.inspect(base.rules), isEmpty);
  });
}
