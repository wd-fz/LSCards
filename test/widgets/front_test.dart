import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/state/vault.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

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
      await capture(t, 'home-$w');
      await click(t, 'home-start');
      await capture(t, 'setup-$w');
      await click(t, 'choice-MatchMode.hotseat');
      await back(t);
      await t.ensureVisible(by('home-decks'));
      await click(t, 'home-decks');
      await capture(t, 'deck-$w');
      await click(t, 'add-ridge.flank');
      if (w < 855) await click(t, 'choice-true');
      await capture(t, 'list-$w');
      await t.ensureVisible(by('fill-list'));
      await click(t, 'fill-list');
      expect(find.text('24 / 24'), findsOneWidget);
      await click(t, 'save-deck');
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

  testWidgets('deck search, import, save, rename, reopen, delete and share', (
    t,
  ) async {
    final data = await boot(t);
    final saved = DeckLibrary(data.store, base.id, base.rules);
    await click(t, 'home-decks');
    await t.enterText(by('find-card'), '闪击');
    await t.pumpAndSettle();
    expect(by('add-ridge.flank'), findsNothing);
    expect(by('add-tide.scout'), findsOneWidget);
    await click(t, 'filter-kind');
    await tapText(t, '步兵');
    await click(t, 'add-tide.scout');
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
  testWidgets('pick 24 cards, undo one round, accept the draft and save it', (
    t,
  ) async {
    final data = await boot(t);
    await click(t, 'home-decks');
    await click(t, 'deck-draft');
    await capture(t, 'draft');
    await click(t, 'offer-0');
    await click(t, 'draft-undo');
    for (var i = 0; i < deckSize; i++) {
      await click(t, 'offer-0');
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
