import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/ui/battle/hand.dart';
import 'package:lscards/ui/battle/selection.dart';
import 'package:lscards/ui/words.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final pack = KPack.create(
    id: 'test',
    rules: RuleBook(
      factions: const [Faction('home', 'hq')],
      cards: [
        CardDef(
          id: 'hq',
          faction: 'home',
          kind: CardKind.headquarters,
          health: 20,
        ),
        for (final id in ['first', 'second'])
          CardDef(
            id: id,
            faction: 'home',
            kind: CardKind.infantry,
            health: 1,
            cost: 1,
          ),
      ],
    ),
    locales: const {
      'zh_CN': {'kind.infantry': '步兵', 'rarity.standard': '普通'},
    },
  );
  PlayerView handView(List<String> cards) => PlayerView.project(
    MatchState(
      a: Commander(faction: 'home', hand: cards, credits: 1),
      b: Commander(faction: 'home'),
      phase: Phase.battle,
      rng: 11,
      pieces: const [],
    ),
    Side.a,
    [for (var i = 0; i < cards.length; i++) Play(i, slot: 0)],
    rules: pack.rules,
  );
  final view = handView(['first', 'second']);
  late BattleInput input;
  late List<String?> previews;
  Future<TestGesture> showHand(
    WidgetTester t, {
    AnimationDirector? director,
  }) async {
    previews = [];
    input = BattleInput((_) {});
    addTearDown(input.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Words(
          pack: pack,
          base: pack,
          child: Scaffold(
            body: Center(
              child: SizedBox(
                height: 190,
                width: 540,
                child: HandFan(
                  director: director,
                  pack: pack,
                  view: view,
                  input: input,
                  onFocus: (i) =>
                      previews.add(i == null ? null : view.handCard(i)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final pointer = await t.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    addTearDown(pointer.removePointer);
    return pointer;
  }

  Offset center(WidgetTester t, int i) =>
      t.getCenter(find.byKey(ValueKey('hand-$i')));

  testWidgets('a queued draw cannot move the hand or open a hover preview', (
    t,
  ) async {
    final director = AnimationDirector(t);
    addTearDown(director.dispose);
    final before = handView(['first']);
    const events = [GameEvent(EventType.draw, side: Side.a)];
    director.reserveDraws(before, view, events);
    final mouse = await showHand(t, director: director);
    final middle = t.getCenter(find.byType(HandFan)).dx;
    expect(center(t, 0).dx, closeTo(middle, .01));
    await mouse.moveTo(center(t, 1) + const Offset(20, 0));
    await t.pump(const Duration(milliseconds: 110));
    expect(previews, isEmpty);
    final draw = director.play(events, view, from: before);
    await t.pump();
    await t.pump(const Duration(milliseconds: 490));
    expect(center(t, 0).dx, closeTo(middle, .01));
    await t.pumpAndSettle();
    await draw;
    expect(center(t, 0).dx, lessThan(middle));
    await mouse.moveTo(Offset.zero);
    await mouse.moveTo(center(t, 1));
    await t.pump(const Duration(milliseconds: 110));
    expect(previews.last, 'second');
    await mouse.moveTo(Offset.zero);
    await t.pumpAndSettle();
  });

  testWidgets(
    'a sweep skips fleeting previews on web, then focuses the resting card',
    (t) async {
      final mouse = await showHand(t);
      await mouse.moveTo(center(t, 0));
      await t.pump(const Duration(milliseconds: 20));
      await mouse.moveTo(center(t, 1));
      await t.pump(const Duration(milliseconds: 20));
      await mouse.moveTo(center(t, 1) + const Offset(16, 0));
      await t.pump(const Duration(milliseconds: 48));
      if (kIsWeb) expect(previews, isEmpty);
      await mouse.moveTo(center(t, 1) + const Offset(17, 1));
      await t.pump(const Duration(milliseconds: 28));
      expect(previews.last, 'second');
      if (kIsWeb) expect(previews, ['second']);
      await mouse.moveTo(Offset.zero);
      await t.pumpAndSettle();
      expect(previews.last, isNull);
    },
  );

  testWidgets('pressing a card shows details and cancels pending focus', (
    t,
  ) async {
    final mouse = await showHand(t);
    final position = center(t, 0);
    await mouse.moveTo(position);
    await mouse.down(position);
    await t.pump(const Duration(milliseconds: 96));
    await mouse.up();
    await t.pump();
    expect(input.selection, isNull);
    expect(input.reading?.hand, 0);
    expect(input.enlarged, isNull);
    if (kIsWeb) expect(previews, isEmpty);
  });

  testWidgets('discard a pending preview when leaving the hand or the screen', (
    t,
  ) async {
    final mouse = await showHand(t);
    await mouse.moveTo(center(t, 0));
    await mouse.moveTo(Offset.zero);
    await t.pump(const Duration(milliseconds: 110));
    await mouse.moveTo(center(t, 1));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(milliseconds: 90));
    if (kIsWeb) expect(previews, isEmpty);
    expect(t.takeException(), isNull);
  });
}
