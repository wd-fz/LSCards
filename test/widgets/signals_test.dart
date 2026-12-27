import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/intel.dart';
import 'package:lscards/ui/battle/replay.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/stock.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/card_back.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import '../training_solutions.dart';
import 'harness.dart';
import 'playthrough_test.dart' show issue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  Future<PlaySession> open(WidgetTester t, String name, Size vp) async {
    final lessons = await TrainingLesson.load(base, MemoryStore());
    final session = lessons.singleWhere((l) => l.id == name).start();
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      viewport: vp,
    );
    return session;
  }

  for (final vp in [
    const Size(390, 844),
    const Size(1280, 800),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    final w = vp.width.toInt();
    testWidgets('情报记录只展示已公开的牌，点牌能查详情，$w', (t) async {
      final game = await open(t, 'listening', vp);
      await issue(t, const Play(0, slot: 0));
      expect(game.view!.opponent.revealed, hasLength(1));
      final e = game.view!.opponent.revealed.entries.single;
      await click(t, 'intel-away');
      expect(find.byType(IntelSheet), findsOneWidget);
      final inside = find.descendant(
        of: by('intel-sheet'),
        matching: find.byType(BattleCardWidget),
      );
      expect(inside, findsOneWidget);
      expect(t.widget<BattleCardWidget>(inside).card.id, e.value);
      final backs = find.descendant(
        of: by('intel-sheet'),
        matching: find.byType(CardBack),
      );
      expect(backs, findsNWidgets(3));
      await capture(t, 'listening-$w');
      await click(t, 'known-false-${e.key}');
      expect(by('inspect-dialog-${e.value}'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(game.view!.me.credits, 2);
      await issue(t, const Play(0));
      expect(game.solved, isTrue);
      expect(t.takeException(), isNull);
    });
    testWidgets('伏兵只有牌背，点开无身份，拖动攻击后可以被指令指定，$w', (t) async {
      final game = await open(t, 'unveil', vp);
      expect(find.byType(CardBack), findsOneWidget);
      final kind = find.descendant(
        of: by('unit-5'),
        matching: find.byType(BranchBadge),
      );
      expect(kind, findsNothing);
      expect(find.text('灯火暗哨'), findsNothing);
      expect(game.view!.legal.whereType<Play>(), isEmpty);
      await click(t, 'unit-5');
      expect(by('inspect-hidden'), findsOneWidget);
      await t.longPress(by('unit-5'));
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: by('enlarged-card'),
          matching: find.byType(CardBack),
        ),
        findsOneWidget,
      );
      await click(t, 'enlarged-card');
      expect(find.text('灯火暗哨'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(game.view!.revision, 0);
      await capture(t, 'unveil-$w');
      await issue(t, const Attack(3, 5));
      expect(find.byType(CardBack), findsNothing);
      expect(kind, findsOneWidget);
      expect(t.widget<BranchBadge>(kind).kind, CardKind.infantry);
      expect(game.view!.legal.whereType<Play>().single.target, 5);
      await capture(t, 'revealed-$w');
      await click(t, 'unit-5');
      expect(by('inspect-dialog-ridge.lantern'), findsOneWidget);
      expect(t.widget<BattleCardWidget>(by('unit-5')).selected, isTrue);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      for (final move in solutions['unveil']!.skip(1)) {
        await issue(t, move);
      }
      expect(game.solved, isTrue);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('协力警告来自回合快照。无支援的牌会消耗仅剩的 1 防', (t) async {
    final game = await open(t, 'rally', const Size(844, 390));
    expect(find.text('士气 −1'), findsOneWidget);
    await capture(t, 'rally-risk');
    await click(t, 'hand-1');
    expect(find.textContaining('己方总部将受到 1 点士气伤害'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await click(t, 'hand-0');
    expect(find.textContaining('本次协力不会造成士气伤害'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    for (final move in solutions['rally']!) {
      await issue(t, move);
    }
    expect(game.solved, isTrue);
    expect(game.view!.piece(1)!.health, 1);
  });

  testWidgets('夺取敌方前哨后可查看原持有者并立即攻击', (t) async {
    final game = await open(t, 'turncoat', const Size(1280, 800));
    await issue(t, const Play(0, target: 3));
    await capture(t, 'turncoat');
    await click(t, 'unit-3');
    expect(find.textContaining('原持有者'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await issue(t, const Attack(3, 2));
    expect(game.solved, isTrue);
  });

  testWidgets('两次抑制之间仍为 1 防，桌面和详情显示一致', (t) async {
    final game = await open(t, 'wounded', const Size(390, 844));
    final moves = solutions['wounded']!;
    await issue(t, moves.first);
    expect(game.view!.piece(4)!.health, 1);
    await capture(t, 'wounded-board');
    await t.longPress(by('unit-4'));
    await t.pumpAndSettle();
    final dialog = by('enlarged-card');
    final fieldStats = find.descendant(
      of: dialog,
      matching: find.byType(FieldStat),
    );
    final defense = t
        .widgetList<FieldStat>(fieldStats)
        .singleWhere((w) => w.wounded);
    expect(defense.number, 1);
    expect(find.textContaining('基础攻防'), findsNothing);
    expect(find.text('已抑制'), findsWidgets);
    expect(find.text('守护'), findsNothing);
    await capture(t, 'wounded-detail');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await issue(t, moves[1]);
    expect(game.view!.piece(4), isNull);
    expect(game.view!.me.credits, 2);
    await capture(t, 'wounded-cleared');
    for (final move in moves.skip(2)) {
      await issue(t, move);
    }
    expect(game.solved, isTrue);
  });

  testWidgets('第二次抑制的动画逐帧保留伤势，直至伤害实际结算', (t) async {
    final lessons = await TrainingLesson.load(base, MemoryStore());
    final session = lessons.singleWhere((l) => l.id == 'wounded').start();
    addTearDown(session.close);
    const shot = Play(0, target: 4);
    await session.submit(shot);
    final before = session.view!;
    final end = await session.submit(shot);
    final director = AnimationDirector(t);
    final seen = <EventType, int?>{};
    director.addListener(() {
      if (director.event case final e?) {
        final pieces = director.after(before);
        seen[e.type] = pieces.where((u) => u.uid == 4).firstOrNull?.health;
      }
    });
    final done = director.play(
      end.events,
      session.view,
      from: before,
      rules: base.rules,
    );
    await t.pumpAndSettle();
    await done;
    director.dispose();
    expect(seen[EventType.suppress], 1);
    expect(seen[EventType.damage], 0);
    expect(seen.containsKey(EventType.death), isTrue);
    expect(seen[EventType.death], isNull);
  });

  testWidgets('回放切换视角后仍保留伤势，暗牌按当时的视野翻开', (t) async {
    final log = MatchLog.decode(
      File('docs/replays/v1.4.0.txt').readAsStringSync(),
    );
    final replay = ReplayTimeline.verify(base, log);
    await mount(
      t,
      ReplayScreen(pack: base, timeline: replay, startAt: 14),
      viewport: const Size(390, 844),
    );
    Piece unit(int id) => t.widget<BattleCardWidget>(by('unit-$id')).unit!;
    expect(unit(3).health, 1);
    expect(unit(5).cardId, 'tide.wade');
    await click(t, 'replay-switch');
    expect(unit(3).health, 1);
    expect(t.widget(by('unit-5')), isA<CardBack>());
    await click(t, 'unit-5');
    expect(by('inspect-hidden'), findsOneWidget);
    expect(find.text('雾港先遣队'), findsNothing);
    await back(t);
    await click(t, 'unit-3');
    expect(find.textContaining('防御 1'), findsOneWidget);
    expect(find.textContaining('基础攻防   2/4'), findsOneWidget);
    await back(t);
    await t.longPress(by('unit-5'));
    await t.pumpAndSettle();
    expect(
      find.descendant(of: by('enlarged-card'), matching: find.byType(CardBack)),
      findsOneWidget,
    );
    expect(find.text('雾港先遣队'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.longPress(by('unit-3'));
    await t.pumpAndSettle();
    final live = t.widget<BattleCardWidget>(
      find.descendant(
        of: by('enlarged-card'),
        matching: find.byType(BattleCardWidget),
      ),
    );
    expect(live.inspected?.health, 1);
    expect(live.card.health, 4);
    expect(find.textContaining('基础攻防'), findsNothing);
    expect(find.text('已抑制'), findsWidgets);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await click(t, 'replay-next');
    expect(unit(3).health, 1);
    await click(t, 'replay-next');
    expect(by('unit-3'), findsNothing);
    expect(t.widget(by('unit-5')), isA<CardBack>());
    await click(t, 'replay-next');
    await click(t, 'replay-next');
    expect(unit(5).cardId, 'tide.wade');
    await click(t, 'replay-prev');
    expect(t.widget(by('unit-5')), isA<CardBack>());
    await click(t, 'replay-switch');
    expect(unit(5).cardId, 'tide.wade');
  });

  testWidgets('每幅通讯图只属于一张新牌', (t) async {
    final cards = base.rules.cards.values
        .where((c) => base.style(c.id).art == 'signals.webp')
        .toList();
    expect(cards, hasLength(20));
    expect(cards.map((c) => base.style(c.id).index).toSet(), hasLength(20));
    await mount(
      t,
      Scaffold(
        backgroundColor: Tone.ground,
        body: Center(
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final card in cards)
                SizedBox(
                  width: 174,
                  height: 240,
                  child: BattleCardWidget(pack: base, card: card, tilt: false),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(938, 1018),
    );
    await capture(t, 'signal-faces');
    expect(t.takeException(), isNull);
  });
}
