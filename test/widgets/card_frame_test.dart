import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/ui/cards/art.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/card_frame.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/cards/field_print.dart';
import 'package:lscards/ui/cards/insignia.dart';
import 'package:lscards/ui/editor/art_templates.dart';
import 'package:material_ui/material_ui.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

Future<ByteData> _pixels(Uint8List png, Size expected) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  try {
    expect(Size(image.width.toDouble(), image.height.toDouble()), expected);
    return (await image.toByteData())!;
  } finally {
    image.dispose();
    codec.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('every printed kind places its data in the matching frame', (
    t,
  ) async {
    final selected = ValueNotifier(CardKind.infantry);
    addTearDown(selected.dispose);
    await mount(
      t,
      Scaffold(
        body: Center(
          child: SizedBox.fromSize(
            size: CardFrame.face,
            child: ValueListenableBuilder(
              valueListenable: selected,
              builder: (_, kind, _) => BattleCardWidget(
                pack: base,
                card: base.rules['tide.scout'].copyWith(
                  kind: kind,
                  cost: 12,
                  operation: 10,
                  attack: 7,
                  health: 8,
                ),
                tilt: false,
              ),
            ),
          ),
        ),
      ),
    );
    expect(BattleCardWidget.ratio, 5 / 7);
    final origin = t.getTopLeft(find.byType(BattleCardWidget));
    for (final kind in CardKind.values) {
      selected.value = kind;
      await t.pump();
      final art = t.getRect(find.byType(CardArt)).shift(-origin);
      final layout = PrintLayout(kind);
      expect(art, layout.art);
      expect(art.top, greaterThan(layout.name.bottom));
      expect(art.bottom, layout.type.center.dy);
      expect(layout.description.top, greaterThan(layout.type.bottom));
      expect(
        t.getCenter(
              find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    w.painter is BranchMark &&
                    (w.painter as BranchMark).kind == kind,
              ),
            ) -
            origin,
        layout.headquarters ? PrintLayout.cost.center : layout.type.center,
      );
      if (layout.headquarters) {
        final shield = find.byType(FieldStat);
        expect(t.widget<FieldStat>(shield).headquarters, isTrue);
        expect(t.getRect(shield).shift(-origin), layout.type);
        expect(find.text('8'), findsOneWidget);
        expect(find.text('7'), findsNothing);
        expect(find.text('10'), findsNothing);
        expect(find.text('12'), findsNothing);
        continue;
      }
      expect(t.getCenter(find.text('12')) - origin, PrintLayout.cost.center);
      for (final (stat, slot) in [
        ('10', PrintLayout.action),
        ('7', PrintLayout.attack),
        ('8', PrintLayout.defense),
      ]) {
        if (kind.isUnit) {
          expect(
            t.getCenter(find.text(stat)) - origin,
            offsetMoreOrLessEquals(slot.center),
          );
        } else {
          expect(find.text(stat), findsNothing);
        }
      }
    }
  });

  for (final id in ['tide.scout', 'tide.salvo', 'river.home']) {
    testWidgets('workshop prompts and clean PNG export for $id', (t) async {
      final draft = CardDraft.load(base, id);
      final unit = draft.card.kind.isUnit;
      final illustration = id == 'river.home';
      final disk = Exchange();
      await mount(
        t,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open'),
              onPressed: () => showArtTemplates(context, base, draft, disk),
              child: const Text('Open'),
            ),
          ),
        ),
        viewport: illustration ? const Size(320, 568) : const Size(840, 760),
      );
      await click(t, 'open');
      String prompt() =>
          t.widget<TextField>(by('template-prompt')).controller!.text;
      expect(prompt(), contains(unit ? '65%' : '55%'));
      expect(prompt(), contains('#00FF00'));
      expect(
        prompt(),
        contains(base.lookup('artTheme.${draft.card.faction}')!),
      );
      expect(prompt().contains('行动费用'), unit);
      expect(prompt(), contains(unit ? '下方紧挨' : '没有攻击力和防御力徽章'));
      expect(prompt(), contains(illustration ? '#FFDA76' : '#71D6D9'));
      expect(find.byType(CardArt), findsNothing);
      await capture(t, 'template-$id');
      if (illustration) {
        await enter(t, 'template-prompt', '自定义卡框');
        await press(t, 'choice-illustration');
        expect(prompt(), startsWith(draft.title));
        expect(prompt(), contains('厚涂质感'));
        expect(prompt(), contains('横版4:3。不要文字、边框和水印。'));
        expect(prompt(), isNot(contains('#00FF00')));
        expect(
          t.getSize(find.byType(CardArt)).aspectRatio,
          closeTo(4 / 3, .001),
        );
        await press(t, 'choice-frame');
        expect(prompt(), '自定义卡框');
        await press(t, 'choice-illustration');
        await capture(t, 'illustration-$id');
      }
      await press(t, 'save-template');
      // The image codec runs outside the test clock. Let each callback
      // complete on the raster thread, then flush its Dart continuation.
      for (var i = 0; disk.files.isEmpty && i < 100; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      expect(disk.files, hasLength(1));
      await t.runAsync(() async {
        final name = '$id-${illustration ? 'illustration' : 'frame'}.png';
        final bytes = disk.files[name]!;
        if (const bool.fromEnvironment('CAPTURE')) {
          File('build/review/$name').writeAsBytesSync(bytes);
        }
        if (illustration) {
          await _pixels(bytes, const Size(1200, 900));
          return;
        }
        final pixels = await _pixels(bytes, const Size(1100, 1540));
        int rgba(int x, int y) => pixels.getUint32(4 * (y * 1100 + x));
        const grey = 0x808080ff, green = 0x00ff00ff;
        expect(rgba(0, 0), grey);
        expect(rgba(1099, 1539), grey);
        // Exclude grey margins and the four design units of inner border.
        final rows = unit ? 910 : 770;
        expect(rgba(550, 89), isNot(green));
        expect(rgba(550, 90 + rows), isNot(green));
        for (var y = 90; y < 90 + rows; y++) {
          for (var x = y < 390 ? 255 : 70; x < 1030; x++) {
            if (rgba(x, y) != green) fail('Non-key pixel at ($x, $y)');
          }
        }
        expect(rgba(160, 180), isNot(green));
        expect(rgba(160, 330), unit ? isNot(green) : green);
        expect(rgba(150, 1380) == 0xac4226ff, unit);
        expect(rgba(950, 1380) == 0x17645aff, unit);
        expect(rgba(550, 1400), isNot(grey));
      });
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
