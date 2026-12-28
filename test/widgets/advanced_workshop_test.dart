import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/advanced.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/editor/abilities.dart';
import 'package:lscards/ui/editor/preview.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('手机工坊自编部署选择，编辑后保存，名称和分支都保留', (t) async {
    await boot(t, viewport: const Size(390, 844));
    await editCopy(t);
    await press(t, 'new-card');
    await enter(t, 'edit-title', '机动中队');
    await press(t, 'choice-effects');
    await press(t, 'advanced-open');
    await capture(t, 'advanced-menu');
    await press(t, 'pattern-choice');
    await press(t, 'branch-2');
    await enter(t, 'branch-skill', '突进');
    await press(t, 'apply-block');
    await press(t, 'effect-2-0');
    await enter(t, 'effect-value', '4');
    await press(t, 'apply-block');
    await press(t, 'choice-preview');
    final draft = t.widget<CardPreview>(find.byType(CardPreview)).draft;
    expect(draft.card.options['plan.2']!.skill, '突进');
    await press(t, 'save-card');
    final card = currentPack(t).rules[draft.card.id];
    expect(card.options, hasLength(3));
    expect(card.options['plan.2']!.effects.single.amount, 4);
    expect(currentPack(t).description(card.id), contains('突进'));
    expect(t.takeException(), isNull);
  });

  testWidgets('通信兵显示关联牌，可展开为三个独立选项', (t) async {
    final pack = KPack.decode(File('mods/japan.kpack').readAsBytesSync());
    var draft = CardDraft.load(pack, 'japan.liaison');
    await mount(
      t,
      Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (c, update) => Abilities(
              draft: draft,
              pack: pack,
              onChanged: (d) => update(() => draft = d),
            ),
          ),
        ),
      ),
      viewport: const Size(390, 844),
    );
    expect(find.textContaining('关联牌'), findsOneWidget);
    expect(find.textContaining('首个触发能力'), findsNothing);
    await press(t, 'special-expand');
    expect(draft.card.maneuver, isNull);
    expect(draft.card.options, hasLength(3));
    await press(t, 'effect-1-0');
    expect(find.text('参谋地图'), findsWidgets);
    await press(t, 'apply-block');
    expect(draft.card.options['plan.1']!.effects.single.token, 'japan.map');
    expect(t.takeException(), isNull);
  });

  for (final vp in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets('自定义选项取消不扣费，确认一次只执行一项 $vp', (t) async {
      final d = CardDraft.newUnit(base, '机动中队');
      final options = AdvancedRules.tactics(Branch.choice);
      options.last = options.last.copyWith(skill: '突进');
      final pack = d
          .copyWith(card: d.card.copyWith(abilities: options))
          .apply(base, '');
      final s = PlaySession.sandbox(
        pack,
        MatchState(
          a: Commander(
            faction: 'tide',
            credits: 5,
            capacity: 5,
            hand: [d.card.id],
          ),
          b: Commander(faction: 'ridge'),
          turn: 4,
          phase: Phase.battle,
          rng: 34,
          nextUid: 3,
          pieces: [
            Piece.deploy(1, Side.a, pack.rules['tide.hq'], 0),
            Piece.deploy(2, Side.b, pack.rules['ridge.hq'], 0),
          ],
        ),
      );
      await mount(
        t,
        BattleScreen(session: s, pack: pack),
        viewport: vp,
      );
      await dragTo(t, 'hand-0', 'cell-2-1');
      expect(by('advanced-choice'), findsOneWidget);
      expect(find.text('突进'), findsOneWidget);
      await capture(t, 'advanced-battle-${vp.width.toInt()}');
      await back(t);
      expect(s.view!.me.credits, 5);
      expect(s.view!.revision, 0);
      await dragTo(t, 'hand-0', 'cell-2-1');
      await press(t, 'advanced-plan.2');
      expect(s.view!.me.credits, 3);
      expect(s.view!.revision, 1);
      expect(s.view!.piece(3)!.attack, 5);
      expect(s.view!.piece(3)!.has(Trait.guard), isFalse);
      expect(t.takeException(), isNull);
    });
  }
}
