import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/stock.dart';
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
        credits: 4 - rules['ridge.jam'].cost,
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
  for (final size in const [Size(390, 844), Size(844, 390), Size(1280, 800)]) {
    testWidgets('battle priorities at $size', (t) async {
      final game = table();
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: size,
      );
      for (final id in [
        'action-guide',
        'hq-home',
        'hq-away',
        'credits-home',
        'credits-away',
      ]) {
        expect(by(id), findsOneWidget, reason: id);
      }
      expect(game.view!.opponent.secretCount, 0);
      await capture(t, 'priorities-${size.width.toInt()}');
      expect(t.takeException(), isNull);
    });
  }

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
    final missing = base.change({'assets/art/tide.webp': null});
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

  testWidgets('all built-in printed descriptions fit without ellipsis', (
    t,
  ) async {
    final page = ValueNotifier<List<CardDef>>([]);
    addTearDown(page.dispose);
    await mount(
      t,
      Scaffold(
        body: ValueListenableBuilder(
          valueListenable: page,
          builder: (context, cards, _) => Wrap(
            children: [
              for (final card in cards)
                SizedBox(
                  key: ValueKey('printed-${card.id}'),
                  width: 174,
                  height: 240,
                  child: BattleCardWidget(pack: base, card: card, tilt: false),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(1060, 980),
    );
    final cards = base.rules.cards.values.toList();
    final overflow = <String>[];
    for (var i = 0; i < cards.length; i += 24) {
      page.value = cards.skip(i).take(24).toList();
      await t.pumpAndSettle();
      for (final card in page.value) {
        final description = [
          if (card.kind == CardKind.headquarters) '初始防御 ${card.health}',
          if (base.description(card.id).isNotEmpty) base.description(card.id),
        ].join('\n');
        if (description.isEmpty) continue;
        final text = find.descendant(
          of: by('printed-${card.id}'),
          matching: find.text(description),
        );
        expect(text, findsOneWidget, reason: '${card.id} $description');
        if (t.renderObject<RenderParagraph>(text).didExceedMaxLines) {
          overflow.add('${card.id} $description');
        }
      }
    }
    expect(overflow, isEmpty);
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
      await t.longPress(by('mulligan-0'));
      await t.pumpAndSettle();
      expect(by('card-zoom'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await click(t, 'enlarged-card');
      expect(by('card-zoom'), findsNothing);
      await click(t, 'mulligan-zoom-0');
      expect(by('inspect-dialog-${game.view!.hand.first}'), findsOneWidget);
      expect(game.view!.revision, 0);
      await click(t, 'inspect-toggle-0');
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
      expect(t.widget<TextButton>(by('reserve')).onPressed, isNotNull);
      await click(t, 'reserve');
      expect(game.view!.me.credits, 2);
      expect(game.view!.me.capacity, 1);
    },
  );

  for (final width in [1280, 390]) {
    testWidgets('resumed public log survives a covered handoff at $width', (
      t,
    ) async {
      final vault = BattleVault(MemoryStore(), base);
      final pending = await t.runAsync(() async {
        final original = PlaySession.start(
          base,
          Lineup(
            a: Deck.starter(base.rules, 'tide', 'A'),
            b: Deck.starter(base.rules, 'ridge', 'B'),
            seed: 71,
            mode: MatchMode.hotseat,
          ),
          vault: vault,
        );
        await original.submit(Mulligan());
        original.uncover();
        await original.submit(Mulligan());
        await original.close();
        return vault.pending();
      });
      final game = PlaySession.resume(base, pending!, vault);
      await mount(
        t,
        BattleScreen(session: game, pack: base),
        viewport: Size(width.toDouble(), 800),
      );
      expect(find.text('甲方完成换牌'), findsNothing);
      await click(t, 'accept-seat');
      if (width > 600) {
        expect(find.text('甲方完成换牌'), findsOneWidget);
      }
      // 手机首次点开日志前就换手，也应保留续局前的行动且不重复。
      await click(t, 'end-turn');
      expect(game.covered, isTrue);
      expect(find.text('甲方完成换牌'), findsNothing);
      await click(t, 'accept-seat');
      if (width < 600) {
        await click(t, 'battle-log');
        await t.tap(find.text('抽牌与换牌').last);
        await t.pumpAndSettle();
      }
      for (final line in ['甲方完成换牌', '乙方完成换牌', '甲方开始回合', '乙方开始回合']) {
        expect(find.text(line), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }

  for (final dimensions in [
    const Size(1280, 800),
    const Size(390, 844),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    testWidgets(
      'board, inspect, drag, attack and secret interactions at $dimensions',
      (t) async {
        final game = table();
        await mount(
          t,
          BattleScreen(session: game, pack: base),
          viewport: dimensions,
        );
        await capture(t, 'battle-${dimensions.width.round()}');
        expect(game.view!.pieces.length, 7);
        // 敌手已激活反制。公开余额仍按激活前的费用显示。
        expect(find.text('4/4'), findsOneWidget);
        expect(
          find.text('${4 - base.rules['ridge.jam'].cost}/4'),
          findsNothing,
        );
        double center(int id) => t.getCenter(by('unit-$id')).dx;
        final start = center(1);
        expect(center(6), closeTo(start, .1));
        expect(by('cell-2-1'), findsNothing);
        await click(t, 'hand-0');
        expect(by('inspect-dialog-${game.view!.hand.first}'), findsOneWidget);
        expect(by('dock-reason'), findsOneWidget);
        await capture(t, 'tap-detail-${dimensions.width.round()}');
        expect(game.view!.revision, 0);
        expect(by('cell-2-1'), findsNothing);
        await back(t);
        final deploy = await beginDrag(t, 'hand-0');
        for (var i = 0; i < 4; i++) {
          expect(by('cell-2-$i'), findsOneWidget);
        }
        expect(by('cell-2-4'), findsNothing);
        await releaseOn(t, deploy, 'cell-2-1');
        expect(game.view!.piece(8)!.slot, 1);
        expect(center(8), lessThan(start));
        expect(center(1), greaterThan(start));
        expect((center(8) + center(1)) / 2, closeTo(start, .1));
        await dragTo(t, 'unit-8', 'cell-1-0');
        expect(game.view!.piece(8)!.lane, Lane.front);
        expect(center(1), closeTo(start, .1));
        expect((center(8) + center(6)) / 2, closeTo(start, .1));
        await click(t, 'unit-8');
        expect(find.text('当前词条 · 闪击'), findsOneWidget);
        await back(t);
        final attack = await beginDrag(t, 'unit-8');
        expect(
          by('estimate-2'),
          findsNothing,
          reason: 'guard blocks attacks on HQ',
        );
        expect(by('estimate-3'), findsOneWidget);
        final kind = find.descendant(
          of: by('unit-3'),
          matching: find.byType(BranchBadge),
        );
        expect(
          t.getTopLeft(kind).dy,
          greaterThanOrEqualTo(t.getBottomLeft(by('estimate-3')).dy),
        );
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
          findsNothing,
          reason: '攻击估算不应暴露对方已经激活的反制',
        );
        await capture(t, 'exchange-${dimensions.width.round()}');
        await releaseOn(t, attack, 'unit-3');
        expect(by('estimate-4'), findsNothing);
        expect(game.view!.piece(3), isNull);
        await dragTo(t, 'hand-0', 'unit-4');
        expect(game.view!.piece(4)!.health, 4);
        expect(game.view!.opponent.secretCount, 0);
        expect(t.takeException(), isNull);
      },
    );
  }

  MatchState counterTable() => MatchState(
    phase: Phase.battle,
    turn: 5,
    nextUid: 3,
    rng: 71,
    a: Commander(
      faction: 'tide',
      hand: ['tide.radar', 'tide.guard', 'tide.radar', 'tide.coast'],
      credits: 8,
      capacity: 8,
      revealed: [0, 1],
    ),
    b: Commander(faction: 'ridge', hand: ['ridge.guard']),
    pieces: [
      Piece.deploy(1, Side.a, base.rules['tide.hq'], 0, fresh: false),
      Piece.deploy(2, Side.b, base.rules['ridge.hq'], 0, fresh: false),
    ],
  );
  testWidgets('两张同名反制原位亮费，点按和回车不能撤回，部署其他牌后仍保持锁定', (t) async {
    final game = PlaySession.sandbox(base, counterTable());
    await mount(
      t,
      BattleScreen(session: game, pack: base),
      viewport: const Size(390, 844),
    );
    BattleCardWidget card(int position) => t.widget<BattleCardWidget>(
      find.descendant(
        of: by('hand-$position'),
        matching: find.byType(BattleCardWidget),
      ),
    );
    await dragTo(t, 'hand-2', 'play-field');
    await dragTo(t, 'hand-0', 'play-field');
    expect(game.view!.me.credits, 4);
    expect(
      [for (var i = 0; i < 4; i++) card(i).reserved],
      [true, false, true, false],
    );
    expect(card(0).known, isTrue);
    expect(card(2).known, isFalse);
    expect(card(1).card.id, 'tide.guard');
    expect(card(3).card.id, 'tide.coast');
    await capture(t, 'counter-hand');
    await click(t, 'hand-2');
    expect(by('inspect-dialog-tide.radar'), findsOneWidget);
    expect(game.view!.me.credits, 4);
    expect(game.view!.secrets, hasLength(2));
    await click(t, 'dock-close');
    await t.longPress(by('hand-2'));
    await t.pumpAndSettle();
    expect(by('enlarged-card'), findsOneWidget);
    await click(t, 'enlarged-card');
    expect(by('disarm-1'), findsNothing);
    expect(card(0).reserved, isTrue);
    expect(card(2).reserved, isTrue);
    await dragTo(t, 'hand-1', 'cell-2-0');
    expect(game.view!.piece(3)?.cardId, 'tide.guard');
    expect(card(1).reserved, isTrue);
    expect(game.view!.secrets, ['tide.radar', 'tide.radar']);
    expect(card(2).card.id, 'tide.coast');
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.pumpAndSettle();
    expect(by('inspect-dialog-tide.radar'), findsOneWidget);
    expect(t.widget<Text>(by('dock-reason')).data, '已激活的反制');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(game.view!.secrets, hasLength(2));
    await click(t, 'dock-close');
    expect(card(1).reserved, isTrue);
    expect(card(0).reserved, isTrue);
    expect(t.takeException(), isNull);
  });
  testWidgets('敌方连续激活不关闭大图，不显示反制提示、费用或手牌变化', (t) async {
    final controller = MatchController.sandbox(base, counterTable());
    addTearDown(controller.close);
    final guest = PlaySession.online(base, controller, Side.b);
    await mount(t, BattleScreen(session: guest, pack: base));
    await t.longPress(by('hand-0'));
    await t.pumpAndSettle();
    for (final action in [const Play(0), const Play(1)]) {
      final update = await controller.dispatch(Side.a, action);
      expect(update.accepted, isTrue);
      expect(update.events, isEmpty);
      await t.pumpAndSettle();
      expect(by('enlarged-card'), findsOneWidget);
      expect(guest.view!.opponent.handCount, 4);
      expect(guest.view!.opponent.credits, 8);
      expect(guest.view!.opponent.secretCount, 0);
      expect(guest.view!.opponent.revealed, {0: 'tide.radar', 1: 'tide.guard'});
      expect(find.textContaining('激活反制'), findsNothing);
      expect(by('disarm-0'), findsNothing);
    }
    await click(t, 'enlarged-card');
    await click(t, 'battle-log');
    expect(find.textContaining('反制'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'tapping the illuminated cost inspects a counter without refunding it',
    (t) async {
      final game = PlaySession.sandbox(
        base,
        MatchState(
          phase: Phase.battle,
          active: Side.a,
          turn: 5,
          nextUid: 3,
          rng: 71,
          a: Commander(
            faction: 'tide',
            hand: ['tide.radar'],
            credits: 3,
            capacity: 3,
          ),
          b: Commander(faction: 'ridge'),
          pieces: [
            Piece.deploy(1, Side.a, base.rules['tide.hq'], 0, fresh: false),
            Piece.deploy(2, Side.b, base.rules['ridge.hq'], 0, fresh: false),
          ],
        ),
      );
      await mount(t, BattleScreen(session: game, pack: base));
      await click(t, 'hand-0');
      expect(game.view!.secrets, isEmpty);
      expect(by('inspect-dialog-tide.radar'), findsOneWidget);
      await back(t);
      await dragTo(t, 'hand-0', 'play-field');
      expect(game.view!.secrets, ['tide.radar']);
      expect(game.view!.me.credits, 1);
      expect(by('my-counters'), findsNothing);
      expect(game.view!.me.handCount, 1);
      final held = t.widget<BattleCardWidget>(
        find.descendant(
          of: by('hand-0'),
          matching: find.byType(BattleCardWidget),
        ),
      );
      expect(held.reserved, isTrue);
      expect(held.available, isFalse);
      expect(held.selected, isFalse);
      expect(held.card.id, 'tide.radar');
      await capture(t, 'reserved');
      expect(by('disarm-0'), findsNothing);
      final face = t.getRect(by('hand-0'));
      await t.tapAt(face.topLeft + Offset(face.width * .13, face.height * .12));
      await t.pumpAndSettle();
      expect(by('inspect-dialog-tide.radar'), findsOneWidget);
      expect(game.view!.hand, isEmpty);
      expect(game.view!.me.credits, 1);
      expect(game.view!.secrets, ['tide.radar']);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('pointer path deploys a card, advances and aims at a unit', (
    t,
  ) async {
    final game = table();
    await mount(t, BattleScreen(session: game, pack: base));
    Future<void> drag(String from, String to) async {
      final start = t.getCenter(by(from));
      final gesture = await t.startGesture(start);
      await gesture.moveBy(const Offset(0, -24));
      await t.pump();
      final end = t.getCenter(by(to));
      await gesture.moveTo(Offset.lerp(start, end, .6)!);
      await t.pump();
      await gesture.moveTo(end);
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
    }

    await drag('hand-0', 'cell-2-1');
    expect(game.view!.piece(8)?.slot, 1);
    await drag('unit-8', 'cell-1-0');
    expect(game.view!.piece(8)?.lane, Lane.front);
    await drag('unit-8', 'unit-3');
    expect(game.view!.piece(3), isNull);
    expect(t.takeException(), isNull);
  });
}
