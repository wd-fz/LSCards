import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/art.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

PlaySession newGame({bool two = false, int seed = 12345}) => PlaySession.start(
  base,
  Lineup(
    a: Deck.starter(base.rules, 'tide', 'A'),
    b: Deck.starter(base.rules, 'ridge', 'B'),
    seed: seed,
    mode: two ? MatchMode.hotseat : MatchMode.practice,
  ),
);

PlaySession table() {
  final rules = base.rules;
  Piece p(int id, Side owner, String key, int slot) =>
      Piece.deploy(id, owner, rules[key], slot, fresh: false);
  return PlaySession.sandbox(
    base,
    MatchState(
      phase: Phase.battle,
      active: Side.a,
      turn: 9,
      nextUid: 8,
      rng: 11,
      a: Commander(
        faction: 'tide',
        hand: [
          'tide.eel',
          'tide.salvo',
          'tide.coast',
          'tide.guard',
          'tide.tern',
        ],
        deck: ['tide.medic'],
        credits: 9,
        capacity: 9,
      ),
      b: Commander(
        faction: 'ridge',
        hand: ['ridge.guard', 'ridge.jam'],
        deck: ['ridge.sniper'],
        credits: 4,
        capacity: 4,
        secrets: ['ridge.jam'],
      ),
      pieces: [
        p(1, Side.a, 'tide.hq', 2),
        p(2, Side.b, 'ridge.hq', 2),
        p(3, Side.b, 'ridge.guard', 1),
        p(4, Side.b, 'ridge.howitzer', 4),
        p(5, Side.a, 'tide.fog', 3),
        p(6, Side.a, 'tide.scout', 2).copyWith(lane: Lane.front),
        p(7, Side.a, 'tide.night', 0),
      ],
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('real shader programs, atlas bounds and missing assets', (
    t,
  ) async {
    expect([
      Shaders.poster,
      Shaders.foil,
      Shaders.dissolve,
    ], everyElement(isNotNull));
    final rect = artWindow(
      const Size(1536, 1024),
      const Size(210, 310),
      const Appearance(columns: 4, rows: 4, index: 6, x: 1, y: -1, zoom: 1.5),
    );
    expect(rect.left, greaterThanOrEqualTo(768));
    expect(rect.right, lessThan(1152));
    expect(rect.top, greaterThan(256));
    final missing = base.change({'assets/art/tide.png': null});
    await mount(
      t,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 170,
            height: 240,
            child: BattleCardWidget(
              pack: missing,
              card: missing.rules['tide.hq'],
            ),
          ),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is MilitarySymbol,
      ),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('animation serializes, locks input and can skip mid-attack', (
    t,
  ) async {
    final director = AnimationDirector(t);
    final cues = <EventType>[];
    final done = director.play(
      [
        const GameEvent(EventType.attack),
        const GameEvent(EventType.damage),
        const GameEvent(EventType.death),
      ],
      null,
      onCue: (e) => cues.add(e.type),
    );
    expect(director.locked, isTrue);
    expect(cues, [EventType.attack]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    expect(cues, [EventType.attack, EventType.damage]);
    director.skip();
    await t.pump();
    await done;
    expect(director.locked, isFalse);
    expect(director.event, isNull);
    director.dispose();
  });

  testWidgets(
    'hotseat mulligans remove the private hand and lock until confirmed',
    (t) async {
      final game = newGame(two: true);
      await mount(t, BattleScreen(session: game, pack: base));
      await capture(t, 'mulligan');
      await click(t, 'mulligan-0');
      await click(t, 'mulligan-go');
      expect(find.byType(BattleCardWidget), findsNothing);
      expect(game.view, isNull);
      await capture(t, 'handoff');
      await click(t, 'accept-seat');
      expect(by('mulligan-4'), findsOneWidget);
      await click(t, 'mulligan-go');
      await click(t, 'accept-seat');
      expect(game.active, Side.a);
      await click(t, 'end-turn');
      expect(game.view, isNull);
      await click(t, 'accept-seat');
      expect(game.active, Side.b);
      await click(t, 'reserve');
      expect(game.view!.me.credits, 2);
    },
  );

  for (final dimensions in [
    const Size(1280, 800),
    const Size(390, 844),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    testWidgets(
      'board, tap move, attack and secret interactions at $dimensions',
      (t) async {
        final game = table();
        await mount(
          t,
          BattleScreen(session: game, pack: base),
          viewport: dimensions,
        );
        await capture(t, 'battle-${dimensions.width.round()}');
        expect(game.view!.pieces.length, 7);
        await click(t, 'hand-0');
        await click(t, 'cell-2-1');
        expect(game.view!.piece(8)!.slot, 1);
        await click(t, 'unit-8');
        await click(t, 'cell-1-0');
        expect(game.view!.piece(8)!.lane, Lane.front);
        await click(t, 'unit-8');
        expect(
          by('estimate-2'),
          findsNothing,
          reason: 'guard blocks attacks on HQ',
        );
        expect(by('estimate-3'), findsOneWidget);
        expect(
          find.descendant(of: by('estimate-3'), matching: find.text('-3')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: by('estimate-3'), matching: find.text('-2')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: by('estimate-3'),
            matching: find.byIcon(Icons.help_outline),
          ),
          findsOneWidget,
        );
        await capture(t, 'exchange-${dimensions.width.round()}');
        await click(t, 'unit-3');
        expect(by('estimate-4'), findsNothing);
        expect(game.view!.piece(3), isNull);
        await click(t, 'hand-0');
        await click(t, 'unit-4');
        expect(game.view!.piece(4)!.health, 4);
        expect(game.view!.opponent.secretCount, 0);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('pointer path deploys a card, advances and aims at a unit', (
    t,
  ) async {
    final game = table();
    await mount(t, BattleScreen(session: game, pack: base));
    Future<void> drag(String from, String to) async {
      final start = t.getCenter(by(from)), end = t.getCenter(by(to));
      final gesture = await t.startGesture(start);
      await gesture.moveBy(const Offset(0, -24));
      await t.pump();
      await gesture.moveTo(Offset.lerp(start, end, .6)!);
      await t.pump();
      await gesture.moveTo(end);
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
    }

    await drag('hand-0', 'cell-2-1');
    expect(game.view!.piece(8)?.slot, 1);
    await drag('unit-8', 'cell-1-1');
    expect(game.view!.piece(8)?.lane, Lane.front);
    await drag('unit-8', 'unit-3');
    expect(game.view!.piece(3), isNull);
    expect(t.takeException(), isNull);
  });
}
