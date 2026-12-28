import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/state/animation_director.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/state/card_effect.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/battle/battle_effects.dart';
import 'package:lscards/ui/battle/board.dart';
import 'package:lscards/ui/battle/screen.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => prepareUi(expanded: true));

  test('每种主题在局部、全场、反制、攻击和总部摧毁帧均可绘制', () {
    for (final m in Motif.values) {
      for (final phase in [.1, .57, .73, .84, .99]) {
        final recording = ui.PictureRecorder();
        final canvas = Canvas(recording);
        for (final kind in [
          EventType.order,
          EventType.reveal,
          EventType.attack,
          EventType.victory,
        ]) {
          for (final area in [true, false]) {
            BattleEffects(
              cue: BattleCue(
                GameEvent(kind, side: Side.b),
                headquarters: kind == EventType.victory,
                kind: CardKind.infantry,
                viewer: Side.a,
              ),
              style: CardEffect(m, 151, area: area),
              clock: AlwaysStoppedAnimation(phase),
              origin: const Rect.fromLTWH(36, 12, 57, 47),
              target: const Rect.fromLTWH(180, 120, 57, 47),
              affected: const [Offset(210, 140), Offset(270, 140)],
              destination: null,
              front: const Rect.fromLTWH(0, 60, 320, 60),
              height: 47,
            ).paint(canvas, const Size(320, 180));
          }
        }
        recording.endRecording().dispose();
      }
    }
  });

  test('反制加防后继续原指令，互不串用落点，只有两个公开卡面', () {
    final s = MatchState(
      phase: Phase.battle,
      turn: 6,
      rng: 99,
      nextUid: 4,
      a: Commander(
        faction: 'japan',
        hand: ['japan.moon'],
        credits: 4,
        capacity: 4,
      ),
      b: Commander(
        faction: 'river',
        credits: 4,
        capacity: 4,
        secrets: ['river.beam'],
        deck: ['river.barter'],
      ),
      pieces: [
        Piece.deploy(1, Side.a, base.rules['japan.hq'], 0),
        Piece.deploy(2, Side.b, base.rules['river.hq'], 0),
        Piece.deploy(3, Side.b, base.rules['japan.haGo'], 1),
      ],
    );
    final t = GameEngine(base.rules).apply(s, Side.a, const Play(0, target: 3));
    expect(t.accepted, isTrue);
    final frames = AnimationDirector.presentation(
      t.events.map((e) => GameEvent.fromJson(e.toJson())).toList(),
    );
    expect(frames.where(showCardEvent).map((e) => e.cardId), [
      'japan.moon',
      'river.beam',
    ]);
    final cues = [
      for (final (i, e) in frames.indexed)
        if (e.type == EventType.reveal || e.type == EventType.order)
          BattleCue.visible(
            e,
            s.pieces,
            base.rules,
            Side.a,
            following: frames.skip(i + 1),
          ),
    ];
    expect(cues, hasLength(3));
    expect(cues[0].interrupted, isTrue);
    expect(cues[1].affected, {2});
    expect(cues[2].affected, {3});
    expect(cues[2].card!.id, 'japan.moon');
  });

  testWidgets('日本预组卡面与总部使用各自插画', (t) async {
    const ids = [
      'japan.hq',
      'japan.liaison',
      'japan.chiHa',
      'japan.howitzer',
      'japan.raiden',
      'japan.dive',
      'japan.map',
      'japan.dawn',
      'japan.smoke',
      'japan.naval',
      'japan.radio',
      'japan.intercept',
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
              for (final id in ids)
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
    for (final id in ids) {
      expect(find.text(base.name(id)), findsOneWidget);
    }
    expect(t.takeException(), isNull);
    await capture(t, 'japan-cards');
  });

  for (final viewport in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets('$viewport 反制、大刀、火箭、防空、落日依次在真实目标上播放', (t) async {
      final store = MemoryStore();
      await store.put('sound', 'off');
      Piece piece(int i, Side s, String id, int slot) =>
          Piece.deploy(i, s, base.rules[id], slot, fresh: false);
      const a = Side.a, b = Side.b;
      final session = PlaySession.sandbox(
        base,
        MatchState(
          phase: Phase.battle,
          turn: 13,
          rng: 94,
          nextUid: 10,
          a: Commander(
            faction: 'china',
            capacity: 9,
            credits: 9,
            hand: ['china.azure', 'china.sunset', 'china.sabre'],
            deck: ['china.pat'],
          ),
          b: Commander(
            faction: 'japan',
            capacity: 8,
            credits: 6,
            hand: ['japan.liaison', 'japan.map', 'japan.ammo'],
            secrets: ['japan.concealed'],
            deck: ['japan.tunnel', 'japan.rail'],
          ),
          pieces: [
            piece(1, a, 'china.hq', 1),
            piece(2, b, 'japan.hq', 2),
            piece(3, b, 'japan.dive', 0),
            piece(4, b, 'japan.ki27', 1),
            piece(5, b, 'japan.chiHa', 3),
            piece(6, b, 'japan.raiden', 4),
            piece(7, a, 'china.sabre', 0).copyWith(lane: Lane.front),
            piece(8, a, 'china.katyusha', 0),
            piece(9, a, 'china.tigers', 2),
          ],
        ),
      );
      await mount(
        t,
        BattleScreen(session: session, pack: base),
        data: await GameResources.load(base, store),
        viewport: viewport,
      );
      final d = t.widget<BattleBoard>(find.byType(BattleBoard)).director;
      final seen = <Motif>{};
      final captured = <Motif>{};
      final clip = const bool.fromEnvironment('MOVIE') && viewport.width == 960;
      var frame = 0;
      Future<void> play(String key, String target) async {
        final revision = session.view!.revision;
        await dragTo(t, key, target, settle: false);
        await t.pump();
        expect(session.view!.revision, revision + 1, reason: '$key → $target');
        for (var step = 0; d.locked && step < 220; step++) {
          final effects = t
              .widgetList<CustomPaint>(
                find.descendant(
                  of: find.byType(BattleBoard),
                  matching: find.byType(CustomPaint),
                ),
              )
              .map((p) => p.painter)
              .whereType<BattleEffects>()
              .firstOrNull;
          final art = effects?.style;
          if (art != null &&
              (d.event?.type == EventType.attack ||
                  d.event?.type == EventType.reveal ||
                  d.event?.type == EventType.order)) {
            seen.add(art.motif);
            if (art.motif == Motif.flak) {
              expect(art.area, isTrue);
              expect(effects!.cue.affected, {3, 4, 6, 9});
            }
            if (art.motif == Motif.sunset) {
              expect(art.area, isFalse);
              expect(effects!.cue.affected, {2});
            }
            final strike = d.event!.type == EventType.attack;
            if (d.progress >= (strike ? .50 : .78) && captured.add(art.motif)) {
              await capture(
                t,
                'effect-${viewport.width.round()}-${art.motif.name}',
              );
            }
          }
          if (clip) {
            await capture(t, 'sequence/${frame++}');
          }
          await t.pump(Duration(milliseconds: clip ? 40 : 72));
        }
        await t.pumpAndSettle();
        expect(d.locked, isFalse);
        expect(t.takeException(), isNull);
      }

      await play('unit-7', 'unit-5');
      await play('unit-8', 'unit-5');
      await play('hand-0', 'play-field');
      await play('hand-0', 'unit-2');
      expect(session.view!.piece(2)!.health, 3);
      expect(
        seen,
        containsAll([
          Motif.bombard,
          Motif.blade,
          Motif.rockets,
          Motif.flak,
          Motif.sunset,
        ]),
      );
    });
  }
}
