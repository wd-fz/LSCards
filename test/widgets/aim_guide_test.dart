import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/hand.dart';
import 'package:lscards/ui/battle/selection.dart';
import 'package:lscards/ui/words.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final pack = KPack.create(
    id: 'table',
    rules: RuleBook(
      factions: const [Faction('sea', 'hq')],
      cards: [
        CardDef(
          id: 'hq',
          faction: 'sea',
          kind: CardKind.headquarters,
          health: 20,
        ),
        CardDef(
          id: 'scout',
          faction: 'sea',
          kind: CardKind.tank,
          attack: 3,
          health: 2,
        ),
        for (final spell in [true, false])
          CardDef(
            id: spell ? 'fire' : 'ambush',
            faction: 'sea',
            kind: spell ? CardKind.order : CardKind.tank,
            attack: spell ? 0 : 1,
            health: spell ? 0 : 1,
            abilities: [
              Ability(Trigger.deploy, [
                const Effect(
                  EffectType.damage,
                  selector: Selector(Target.manual, side: Allegiance.enemy),
                ),
              ]),
            ],
          ),
      ],
    ),
    locales: const {
      'zh_CN': {'kind.tank': '坦克', 'kind.order': '指令', 'rarity.standard': '普通'},
    },
  );
  const legal = [
    Play(0, slot: 0),
    Play(0, slot: 1),
    Play(0, slot: 2),
    Play(1, target: 4),
    Play(2, slot: 1, target: 4),
    Advance(3, 0),
    Attack(3, 4),
  ];
  final view = PlayerView.project(
    MatchState(
      a: Commander(
        faction: 'sea',
        hand: ['scout', 'fire', 'ambush'],
        credits: 3,
      ),
      b: Commander(faction: 'sea'),
      phase: Phase.battle,
      rng: 42,
      pieces: [
        for (final side in Side.values) ...[
          Piece.deploy(1 + side.index, side, pack.rules['hq'], 0),
          Piece.deploy(
            3 + side.index,
            side,
            pack.rules['scout'],
            1,
            fresh: false,
          ),
        ],
      ],
    ),
    Side.a,
    legal,
    rules: pack.rules,
  );

  late BattleInput input;
  final guides = <Sight?>[];
  final actions = <GameAction>[];

  Future<void> show(WidgetTester t) async {
    guides.clear();
    actions.clear();
    final director = AnimationDirector(t);
    input = BattleInput(actions.add, guide: guides.add);
    addTearDown(director.dispose);
    addTearDown(input.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Words(
          pack: pack,
          base: pack,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(30, 10, 65, 12),
              child: Column(
                children: [
                  Expanded(
                    child: BattleBoard(
                      pack: pack,
                      view: view,
                      input: input,
                      director: director,
                    ),
                  ),
                  SizedBox(
                    height: 144,
                    child: ListenableBuilder(
                      listenable: input,
                      builder: (_, _) =>
                          HandFan(pack: pack, view: view, input: input),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder by(String key) => find.byKey(ValueKey(key));
  Offset center(WidgetTester t, String key) => t.getCenter(by(key));

  testWidgets('a tap only inspects, and a one-move drop uses the correct gap', (
    t,
  ) async {
    await show(t);
    await t.tap(by('hand-0'));
    await t.pumpAndSettle();
    expect(input.reading?.hand, 0);
    expect(input.enlarged, isNull);
    expect(actions, isEmpty);
    expect(guides, isEmpty);
    final from = center(t, 'hand-0');
    final area = t.getRect(by('play-field'));
    final to = area.bottomLeft + const Offset(10, -42);
    final touch = await t.startGesture(from);
    await touch.moveTo(to);
    // The fan transform and the child's localToGlobal round independently.
    final guide = guides.single!;
    expect(guide.from, offsetMoreOrLessEquals(from));
    expect(guide.to, offsetMoreOrLessEquals(to));
    expect(actions, isEmpty);
    await touch.up();
    await t.pumpAndSettle();
    expect(actions, [legal.first]);
    expect(guides.last, isNull);
    expect(input.selection, isNull);
  });

  testWidgets(
    'the browser guide updates without notifying the canvas on every move',
    (t) async {
      await show(t);
      var paints = 0;
      input.sight.addListener(() => paints++);
      final mouse = await t.startGesture(
        center(t, 'hand-1'),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(0, -25));
      await t.pumpAndSettle();
      final initial = paints;
      final dest = center(t, 'unit-4');
      for (var i = 12; i >= 0; i--) {
        await mouse.moveTo(dest + Offset(i * 1.0, 0));
      }
      expect(paints, initial);
      expect(guides.length, greaterThanOrEqualTo(13));
      expect(guides.last!.clearance, greaterThan(0));
      expect(guides.last!.stamps.single.contains(dest), isTrue);
      expect(
        identical(guides.last!.stamps, guides[guides.length - 2]!.stamps),
        isTrue,
      );
      expect(guides.last!.to, offsetMoreOrLessEquals(dest));
      await t.pump();
      expect(find.byKey(const ValueKey('projected-hit-4')), findsOneWidget);
      expect(input.hot.value, (row: 0, slot: 1));
      await mouse.up();
      await t.pumpAndSettle();
      expect(actions, [legal[3]]);
      expect(input.hot.value, isNull);
      expect(guides.where((s) => s == null), hasLength(1));
    },
  );

  testWidgets(
    'an illegal target, a release outside the board and a cancelled touch cost nothing',
    (t) async {
      await show(t);
      for (final target in ['unit-2', 'outside', 'cancel']) {
        final touch = await t.startGesture(center(t, 'hand-1'));
        await touch.moveTo(center(t, target == 'unit-2' ? 'unit-2' : 'unit-4'));
        await t.pump();
        if (target == 'outside') await touch.moveTo(const Offset(1, 1));
        if (target == 'cancel') {
          await touch.cancel();
        } else {
          await touch.up();
        }
        await t.pumpAndSettle();
        expect(input.dragging, isFalse);
        expect(input.selection, isNull);
        expect(input.hot.value, isNull);
        expect(guides.last, isNull);
      }
      expect(guides.where((s) => s == null), hasLength(3));
      expect(actions, isEmpty);
      expect(input.reading, isNull);
      expect(input.enlarged, isNull);
    },
  );

  testWidgets(
    'a resized board rechecks the release against its new rectangles',
    (t) async {
      await show(t);
      final point = center(t, 'unit-4');
      final touch = await t.startGesture(center(t, 'hand-1'));
      await touch.moveTo(point);
      await t.pump();
      expect(input.hot.value, (row: 0, slot: 1));
      final size = t.view.physicalSize;
      addTearDown(t.view.resetPhysicalSize);
      t.view.physicalSize = Size(size.width * 1.5, size.height);
      await t.pumpAndSettle();
      expect(t.getRect(by('unit-4')).contains(point), isFalse);
      await touch.up();
      await t.pumpAndSettle();
      expect(actions, isEmpty);
      expect(input.dragging, isFalse);
      expect(guides.last, isNull);
    },
  );

  testWidgets(
    'stopping a gesture for a changed turn ignores its future release',
    (t) async {
      await show(t);
      final touch = await t.startGesture(center(t, 'hand-1'));
      await touch.moveTo(center(t, 'unit-4'));
      await t.pump();
      expect(guides.last, isNotNull);
      input.stop();
      input.choose(null);
      await touch.moveBy(const Offset(0, 1));
      await touch.up();
      await t.pumpAndSettle();
      expect(actions, isEmpty);
      expect(guides.last, isNull);
      expect(guides.where((s) => s == null), hasLength(1));
    },
  );

  testWidgets('only the first touch controls the unit and commits once', (
    t,
  ) async {
    await show(t);
    final one = await t.startGesture(center(t, 'unit-3'), pointer: 31);
    await one.moveBy(const Offset(0, -25));
    await t.pump();
    final two = await t.startGesture(center(t, 'hand-1'), pointer: 32);
    await two.moveTo(center(t, 'unit-4'));
    await two.up();
    expect(actions, isEmpty);
    expect(input.dragging, isTrue);
    await one.moveTo(center(t, 'cell-1-0'));
    await one.up();
    await t.pumpAndSettle();
    expect(actions, [legal[5]]);
    await t.dragFrom(
      center(t, 'unit-3'),
      center(t, 'unit-4') - center(t, 'unit-3'),
    );
    await t.pumpAndSettle();
    expect(actions, [legal[5], legal[6]]);
    expect(input.reading, isNull);
    expect(input.enlarged, isNull);
  });

  testWidgets(
    'a deployment still waits for a legal target after the guide clears',
    (t) async {
      await show(t);
      final touch = await t.startGesture(center(t, 'hand-2'));
      await touch.moveBy(const Offset(0, -33));
      await t.pump();
      await touch.moveTo(center(t, 'cell-2-1'));
      await touch.up();
      await t.pumpAndSettle();
      expect(guides.last, isNull);
      expect(input.selection?.slot, 1);
      expect(actions, isEmpty);
      await t.tap(by('unit-4'));
      await t.pumpAndSettle();
      expect(actions, [legal[4]]);
      expect(input.reading, isNull);
      expect(input.enlarged, isNull);
      expect(input.selection, isNull);
    },
  );
}
