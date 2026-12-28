import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lscards/state/session.dart';
import 'package:lscards/ui/battle/screen.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => prepareUi(expanded: true));

  testWidgets('PK36 CN 的复制在竖屏放大时显示减值、回手条件和抵抗预览', (t) async {
    final copy = base.rules.variant(
      base.rules['china.pk36'],
      attack: 0,
      health: 2,
    );
    final session = PlaySession.sandbox(
      base,
      MatchState(
        a: Commander(
          faction: 'china',
          credits: 8,
          capacity: 8,
          hand: [copy.id],
        ),
        b: Commander(faction: 'japan'),
        phase: Phase.battle,
        turn: 21,
        rng: 71,
        nextUid: 3,
        pieces: [
          Piece.deploy(1, Side.a, base.rules['china.hq'], 0),
          Piece.deploy(2, Side.b, base.rules['japan.hq'], 0),
        ],
      ),
    );
    await mount(
      t,
      BattleScreen(session: session, pack: base),
      viewport: const Size(390, 844),
    );
    await t.longPress(by('hand-0'));
    await t.pumpAndSettle();
    final zoom = by('enlarged-card');
    final text = find.descendant(
      of: zoom,
      matching: find.textContaining('-2/-2 后防御大于 0', findRichText: true),
    );
    expect(text, findsOneWidget);
    final stats = t.widgetList<FieldStat>(
      find.descendant(of: zoom, matching: find.byType(FieldStat)),
    );
    expect(stats.where((stat) => !stat.cost).map((stat) => stat.number), [
      0,
      1,
    ]);
    expect(
      find.descendant(of: zoom, matching: find.text('自身受伤 1')),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
    await capture(t, 'pk36-copy');
  });

  testWidgets('手稿中的名称与南京总部在标准卡面上显示', (t) async {
    final cards = [
      'china.hq',
      'china.northeast',
      'china.militia',
      'china.sunan',
      'china.pak',
      'china.tigers',
      'china.katyusha',
      'china.b29',
      'china.mines',
      'china.hundred',
      'china.zhou',
      'china.united',
    ];
    await mount(
      t,
      Scaffold(
        backgroundColor: Tone.ground,
        body: Center(
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final id in cards)
                SizedBox(
                  width: 240,
                  height: 336,
                  child: BattleCardWidget(
                    pack: base,
                    card: base.rules[id],
                    tilt: false,
                  ),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(1040, 1072),
    );
    expect(find.text('南京'), findsOneWidget);
    expect(find.text('飞虎队'), findsOneWidget);
    expect(find.text('东北抗联'), findsOneWidget);
    expect(t.takeException(), isNull);
    await capture(t, 'china-lineup');
  });

  for (final vp in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets('${vp.width} 部署大刀连手选后才消费指挥点', (t) async {
      final session = PlaySession.sandbox(
        base,
        MatchState(
          a: Commander(
            faction: 'china',
            credits: 5,
            capacity: 5,
            hand: ['china.sabre'],
          ),
          b: Commander(faction: 'japan'),
          phase: Phase.battle,
          turn: 9,
          rng: 71,
          nextUid: 3,
          pieces: [
            Piece.deploy(1, Side.a, base.rules['china.hq'], 0),
            Piece.deploy(2, Side.b, base.rules['japan.hq'], 0),
          ],
        ),
      );
      await mount(
        t,
        BattleScreen(session: session, pack: base),
        viewport: vp,
      );
      await dragTo(t, 'hand-0', 'cell-2-1');
      for (final choice in SabreChoice.values) {
        expect(by('sabre-${choice.name}'), findsOneWidget);
      }
      await capture(t, 'sabre-${vp.width.toInt()}');
      await click(t, 'convert-cancel');
      expect(session.view!.revision, 0);
      expect(session.view!.me.credits, 5);
      expect(session.view!.hand, ['china.sabre']);
      await dragTo(t, 'hand-0', 'cell-2-1');
      await click(t, 'sabre-attack');
      expect(session.view!.revision, 1);
      expect(session.view!.me.credits, 0);
      expect(session.view!.piece(3)!.attack, 5);
    });

    testWidgets('${vp.width} 研发可取消，选择后仅提交一次', (t) async {
      final state = MatchState(
        a: Commander(
          faction: 'china',
          credits: 8,
          capacity: 8,
          hand: ['china.awaken'],
        ),
        b: Commander(faction: 'ridge'),
        phase: Phase.battle,
        turn: 9,
        rng: 135,
        pieces: [
          Piece.deploy(1, Side.a, base.rules['china.hq'], 0),
          Piece.deploy(2, Side.b, base.rules['ridge.hq'], 0),
        ],
      );
      final session = PlaySession.sandbox(base, state);
      await mount(
        t,
        BattleScreen(session: session, pack: base),
        viewport: vp,
      );
      await dragTo(t, 'hand-0', 'play-field');
      expect(by('convert-choice-china.zhou'), findsOneWidget);
      if (const bool.fromEnvironment('CAPTURE')) {
        final context = t.element(find.byType(Dialog));
        await t.runAsync(() async {
          for (final name in ['longWar', 'zhou', 'united']) {
            await precacheImage(
              MemoryImage(base.artwork('china.$name')!),
              context,
            );
          }
        });
        await t.pumpAndSettle();
      }
      await capture(t, 'china-develop-${vp.width.toInt()}');
      await click(t, 'convert-cancel');
      expect(session.view!.revision, 0);
      expect(session.view!.me.credits, 8);
      await dragTo(t, 'hand-0', 'play-field');
      await click(t, 'convert-choice-china.zhou');
      expect(session.view!.revision, 1);
      expect(session.view!.me.credits, 7);
      expect(session.view!.hand, ['china.zhou']);
    });
  }
}
