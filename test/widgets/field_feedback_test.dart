import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/battle/selection.dart';
import 'package:lscards/ui/battle/status.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/cards/stock.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';
import 'playthrough_test.dart' show issue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  BattleCardWidget enlarged(WidgetTester t) {
    expect(find.byType(Dialog), findsNothing);
    return t.widget<BattleCardWidget>(
      find.descendant(
        of: by('enlarged-card'),
        matching: find.byType(BattleCardWidget),
      ),
    );
  }

  Future<PlaySession> open(
    WidgetTester t,
    String id, {
    bool phone = false,
  }) async {
    final lessons = await TrainingLesson.load(base, MemoryStore());
    final session = lessons.singleWhere((lesson) => lesson.id == id).start();
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      viewport: phone ? const Size(390, 844) : const Size(1280, 800),
    );
    return session;
  }

  testWidgets('总部仅有防御盾，查看、朗读、战报和拖动预估都不显示攻击或反击', (t) async {
    final game = await open(t, 'reach');
    final view = game.view!;
    final hq = by('unit-2');
    final context = t.element(hq);
    final label = describeSource(context, base, view, const Selection.unit(2));
    expect(label, contains('防御 3'));
    expect(label, isNot(contains('攻 0')));
    final log = describeEvents(context, base, view, null, [
      const GameEvent(EventType.buff, target: 2, value: 0, defense: 2),
    ]);
    expect(log.single, endsWith('防御 +2'));
    void checkShield(Finder face) {
      final shield = t.widget<FieldStat>(
        find.descendant(of: face, matching: find.byType(FieldStat)),
      );
      expect(shield.headquarters && shield.wounded && shield.lowered, isTrue);
      expect(shield.number, 3);
    }

    checkShield(hq);
    await click(t, 'unit-2');
    expect(t.widget<Text>(by('live-stats')).data, '防御 3');
    expect(find.textContaining('基础攻防'), findsNothing);
    await capture(t, 'hq-inspection');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.longPress(hq);
    await t.pumpAndSettle();
    checkShield(by('enlarged-card'));
    await click(t, 'enlarged-card');
    final drag = await beginDrag(t, 'unit-3');
    final tag = by('estimate-2');
    expect(find.descendant(of: tag, matching: find.text('-3')), findsOneWidget);
    expect(
      find.descendant(of: tag, matching: find.byType(Text)),
      findsOneWidget,
    );
    await drag.cancel();
    await t.pumpAndSettle();
  });

  testWidgets('小牌和大牌对照印刷值着色，伤痕随防御损失和修复变化', (t) async {
    final tank = Piece.deploy(
      3,
      Side.a,
      base.rules['ridge.basalt'],
      0,
      fresh: false,
    );
    final hit = tank.copyWith(health: tank.health - 3);
    final reinforced = tank.boost(1, 3);
    final hq = Piece.deploy(1, Side.a, base.rules['ridge.hq'], 1);
    final states = [
      ('修复至满防', hit.gainDefense(3)),
      ('受到 3 点伤害', hit),
      ('加防后受伤', reinforced.copyWith(health: tank.health + 1)),
      ('攻防降低', tank.boost(-2, -1)),
      ('总部受损', hq.copyWith(health: 12)),
    ];
    final pieces = states.map((s) => s.$2).toList();
    Widget face(int i, bool tile) => SizedBox(
      width: tile ? 144 : 200,
      height: tile ? 120 : 280,
      child: BattleCardWidget(
        key: ValueKey('face-$i-$tile'),
        pack: base,
        card: base.rules[pieces[i].cardId],
        unit: tile ? pieces[i] : null,
        inspected: tile ? null : pieces[i],
        tilt: false,
      ),
    );
    await mount(
      t,
      Scaffold(
        body: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 0; i < pieces.length; i++)
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(states[i].$1, style: heading(18)),
                  const SizedBox(height: 14),
                  face(i, true),
                  const SizedBox(height: 20),
                  face(i, false),
                ],
              ),
          ],
        ),
      ),
      viewport: const Size(1120, 512),
    );
    for (final tile in [true, false]) {
      List<FieldStat> stats(int i) => t
          .widgetList<FieldStat>(
            find.descendant(
              of: by('face-$i-$tile'),
              matching: find.byType(FieldStat),
            ),
          )
          .where((s) => !s.cost)
          .toList();
      expect(stats(0).last.wounded, isFalse);
      expect(stats(1).last.lowered && stats(1).last.wounded, isTrue);
      expect(stats(2).last.raised && stats(2).last.wounded, isTrue);
      expect(stats(3).first.lowered, isTrue);
      expect(stats(3).last.lowered && !stats(3).last.wounded, isTrue);
      expect(stats(4).single.headquarters, isTrue);
      for (final (i, p) in pieces.indexed) {
        final badge = find
            .descendant(
              of: by('face-$i-$tile'),
              matching: find.byType(FieldStat),
            )
            .last;
        final text = t.widget<Text>(
          find.descendant(of: badge, matching: find.byType(Text)),
        );
        expect(text.data, '${p.health}');
        expect(
          text.style!.color,
          statInk(p.health, base.rules[p.cardId].health),
        );
      }
    }
    expect(statInk(6, 6), Stock.ivory);
    expect(statInk(7, 6).g, greaterThan(statInk(7, 6).r));
    expect(statInk(3, 6).r, greaterThan(statInk(3, 6).g));
    await capture(t, 'damage-states');
  });

  testWidgets('两条战线实时更新山地预览，同名援兵分别显示当前攻防', (t) async {
    final game = await open(t, 'reinforce');
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    Future<void> hover(String key) async {
      await mouse.moveTo(t.getCenter(by(key)));
      await t.pump(const Duration(milliseconds: 200));
      await t.pumpAndSettle();
    }

    await hover('hand-1');
    expect(find.textContaining('山地 +2/+2 · 预计入场 5/6'), findsOneWidget);
    await mouse.moveTo(const Offset(1, 1));
    await t.pumpAndSettle();
    await issue(t, const Play(0));
    await hover('hand-0');
    expect(find.textContaining('山地 +4/+4 · 预计入场 7/8'), findsOneWidget);
    await capture(t, 'reinforce-preview');
    await mouse.moveTo(const Offset(1, 1));
    await t.pumpAndSettle();
    await issue(t, const Play(0, slot: 0));
    for (final (id, stats) in [(5, '4/3'), (6, '5/4'), (7, '7/8')]) {
      await hover('unit-$id');
      expect(t.widget<Text>(by('live-stats')).data, contains(stats));
      expect(find.textContaining('预计入场'), findsNothing);
    }
    expect(game.view!.me.credits, 5);
    await capture(t, 'reinforce-deployed');
    await click(t, 'battle-log');
    for (final amount in [2, 3, 4]) {
      expect(find.textContaining('山地 +$amount/+$amount'), findsWidgets);
    }
    await capture(t, 'reinforce-log');
  });

  testWidgets('手机长按查看入场预测，落地后显示实际攻防', (t) async {
    await open(t, 'reinforce', phone: true);
    await issue(t, const Play(0));
    await t.longPress(by('hand-0'));
    await t.pumpAndSettle();
    expect(enlarged(t).mountain, 4);
    expect(
      find.descendant(of: by('enlarged-card'), matching: find.text('+4/+4')),
      findsOneWidget,
    );
    await capture(t, 'reinforce-phone');
    await t.tapAt(const Offset(12, 12));
    await t.pumpAndSettle();
    await issue(t, const Play(0, slot: 0));
    await t.longPress(by('unit-7'));
    await t.pumpAndSettle();
    expect(enlarged(t).inspected!.attack, 7);
    expect(enlarged(t).inspected!.health, 8);
    expect(find.textContaining('预计入场'), findsNothing);
    await capture(t, 'reinforce-phone-stats');
  });

  for (final phone in [false, true]) {
    testWidgets('钳击选择搭档前不扣费，也可以单独部署 phone=$phone', (t) async {
      final game = await open(t, 'pair', phone: phone);
      await dragTo(t, 'hand-0', 'cell-2-1');
      expect(game.view!.me.credits, 7);
      expect(game.view!.revision, 0);
      expect(find.text('单独部署'), findsOneWidget);
      await capture(t, 'link-select-$phone');
      if (phone) {
        await click(t, 'confirm-solo');
        expect(game.view!.piece(3)!.attack, 5);
        expect(game.view!.piece(5)!.links, isEmpty);
      } else {
        await click(t, 'unit-3');
        expect(game.view!.piece(3)!.attack, 7);
        expect(game.view!.piece(5)!.attack, 3);
        await capture(t, 'link-result');
        await t.longPress(by('unit-3'));
        await t.pumpAndSettle();
        expect(enlarged(t).inspected!.links, isNotEmpty);
      }
      expect(game.view!.revision, 1);
      expect(game.view!.me.credits, 4);
    });
  }

  testWidgets('免疫标记、长按状态和遭遇反制的战斗记录', (t) async {
    final game = await open(t, 'protect', phone: true);
    await issue(t, const Play(0, target: 3));
    expect(game.view!.piece(3)!.immune, isTrue);
    expect(find.byIcon(Icons.shield), findsWidgets);
    await t.longPress(by('unit-3'));
    await t.pumpAndSettle();
    expect(find.textContaining('当前词条'), findsNothing);
    expect(enlarged(t).inspected!.immune, isTrue);
    await t.tapAt(const Offset(12, 12));
    await t.pumpAndSettle();
    await issue(t, const Attack(3, 2));
    expect(game.solved, isTrue);
    expect(game.view!.piece(3)!.health, 4);
  });

  testWidgets('跳费与临时补给在手机指挥点栏和战报中分别显示', (t) async {
    final game = await open(t, 'dock', phone: true);
    expect(find.text('3/3'), findsWidgets);
    await issue(t, const Play(0));
    expect(find.text('5/3'), findsOneWidget);
    expect(game.view!.me.capacity, 3);
    await capture(t, 'supply-overflow');
    await issue(t, const Play(0));
    expect(find.text('3/4'), findsOneWidget);
    expect(game.view!.hand, ['tide.tern']);
    await capture(t, 'supply-filled');
    await click(t, 'battle-log');
    expect(find.textContaining('指挥点槽 +1'), findsOneWidget);
    expect(find.textContaining('补给 · 指挥点 +1'), findsOneWidget);
    await capture(t, 'supply-journal');
  });

  testWidgets('作战记录合并出牌费用，保留补给入账', (t) async {
    final game = await open(t, 'supply', phone: true);
    await issue(t, const Play(0, slot: 1));
    expect(game.view!.me.credits, 2);
    await issue(t, const Play(0));
    expect(game.view!.me.credits, 4);
    await click(t, 'battle-log');
    for (final text in ['（5 费）', '（2 费）', '补给 · 指挥点 +4']) {
      expect(find.textContaining(text), findsOneWidget);
    }
    await capture(t, 'supply-log');
  });

  testWidgets('满防单位获得的额外防御出现在详情和日志里', (t) async {
    final game = await open(t, 'aid', phone: true);
    await issue(t, const Play(0, target: 3));
    expect(game.view!.piece(3)!.health, 6);
    await t.longPress(by('unit-3'));
    await t.pumpAndSettle();
    expect(enlarged(t).inspected!.attack, 3);
    expect(enlarged(t).inspected!.health, 6);
    await t.tapAt(const Offset(12, 12));
    await t.pumpAndSettle();
    await click(t, 'battle-log');
    expect(find.textContaining('防御 +3'), findsOneWidget);
  });
}
