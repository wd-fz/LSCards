import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:lscards/ui/battle/handoff.dart';
import 'package:lscards/ui/battle/intel.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/card_back.dart';

import 'harness.dart';
import 'playthrough_test.dart' show issue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('同机交接和续局不泄露手牌。明牌标记在两个座位一致', (t) async {
    final rules = base.rules;
    final deck = Deck(
      '译电',
      'tide',
      List.filled(4, 'dune.cipher'),
      ally: 'dune',
    ).fill(rules);
    final rival = Deck.starter(rules, 'ridge', '岩岭');
    final engine = GameEngine(rules);
    final seed = Iterable<int>.generate(256, (n) => n + 1).firstWhere(
      (n) => engine
          .start(deck.loadout, rival.loadout, seed: n)
          .a
          .hand
          .contains('dune.cipher'),
    );
    final vault = BattleVault(MemoryStore(), base);
    final game = PlaySession.start(
      base,
      Lineup(a: deck, b: rival, seed: seed, mode: MatchMode.hotseat),
      vault: vault,
    );
    await game.submit(Mulligan([]));
    game.uncover();
    await game.submit(Mulligan([]));
    game.uncover();
    await mount(t, BattleScreen(session: game, pack: base));
    await issue(t, Play(game.view!.hand.indexOf('dune.cipher')));
    final known = game.view!.opponent.revealed;
    expect(known, hasLength(2));
    await click(t, 'intel-away');
    expect(find.byType(IntelSheet), findsOneWidget);
    final faces = find.descendant(
      of: by('intel-sheet'),
      matching: find.byType(BattleCardWidget),
    );
    expect(
      t.widgetList<BattleCardWidget>(faces).map((w) => w.card.id),
      orderedEquals([
        for (var i = 0; i < 5; i++)
          if (known.containsKey(i)) known[i],
      ]),
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await issue(t, const EndTurn());
    expect(game.view, isNull);
    expect(find.byType(Handoff), findsOneWidget);
    expect(find.byType(BattleCardWidget), findsNothing);
    expect(find.byType(IntelSheet), findsNothing);
    await click(t, 'accept-seat');
    expect(game.view!.side, Side.b);
    expect(game.view!.me.revealed, known);
    void checkHand(PlayerView view) {
      for (final i in view.hand.asMap().keys) {
        final card = t.widget<BattleCardWidget>(
          find.descendant(
            of: by('hand-$i'),
            matching: find.byType(BattleCardWidget),
          ),
        );
        expect(card.card.id, view.hand[i]);
        expect(card.known, known.containsKey(i));
        if (card.known) expect(known[i], card.card.id);
      }
    }

    checkHand(game.view!);
    await click(t, 'intel-home');
    expect(t.widgetList<BattleCardWidget>(faces).length, 2);
    expect(
      find.descendant(of: by('intel-sheet'), matching: find.byType(CardBack)),
      findsNWidgets(6),
    );
    await capture(t, 'owner-intel');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final resumed = PlaySession.resume(base, (await vault.pending())!, vault);
    addTearDown(resumed.close);
    expect(resumed.view, isNull);
    expect(resumed.restoredEvents, isEmpty);
    resumed.uncover();
    expect(resumed.view!.me.revealed, known);
    expect(resumed.view!.hand, game.view!.hand);
    expect(t.takeException(), isNull);
  });
}
