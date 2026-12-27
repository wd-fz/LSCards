import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/battle_card.dart';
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
