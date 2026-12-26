import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/cards/insignia.dart';
import 'package:lscards/ui/style.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  setUpAll(prepareUi);

  if (const bool.fromEnvironment('CAPTURE')) {
    for (final id in [
      'ridge.guard',
      'ridge.repair',
      'ridge.howitzer',
      'ridge.redoubt',
      'river.twins',
    ]) {
      testWidgets('capture print for $id', (t) async {
        await mount(
          t,
          Scaffold(
            backgroundColor: Tone.ground,
            body: Center(
              child: SizedBox(
                width: 420,
                height: 420 / BattleCardWidget.ratio,
                child: BattleCardWidget(
                  card: base.rules[id],
                  pack: base,
                  tilt: false,
                ),
              ),
            ),
          ),
          viewport: const Size(452, 618),
        );
        await capture(t, 'card-${id.split('.').last}');
      });
    }
  }

  testWidgets(
    'every branch has its own stencil and appropriate printed values',
    (t) async {
      const ids = [
        'river.twins',
        'ridge.howitzer',
        'tide.fog',
        'reef.dart',
        'pine.silver',
        'tide.salvo',
        'dune.pit',
        'tide.hq',
      ];
      final cards = ids.map((id) => base.rules[id]).toList();
      expect(cards.map((c) => c.kind), unorderedEquals(CardKind.values));
      final view = Scaffold(
        backgroundColor: Tone.ground,
        body: Center(
          child: Wrap(
            spacing: 18,
            runSpacing: 18,
            children: [
              for (final card in cards)
                SizedBox(
                  width: 261,
                  height: 360,
                  child: BattleCardWidget(
                    key: ValueKey(card.id),
                    card: card,
                    pack: base,
                    tilt: false,
                  ),
                ),
            ],
          ),
        ),
      );
      await mount(t, view, viewport: const Size(1134, 774));
      for (final card in cards) {
        Finder within(Finder finder) =>
            find.descendant(of: by(card.id), matching: finder);
        expect(within(find.text(base.name(card.id))), findsOneWidget);
        expect(within(find.text(base.name(card.faction))), findsOneWidget);
        final mark = within(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is BranchMark,
          ),
        );
        expect(
          (t.widget<CustomPaint>(mark).painter as BranchMark).kind,
          card.kind,
        );
        expect(
          within(find.byType(FieldStat)),
          findsNWidgets(card.kind.isUnit ? 3 : 1),
        );
        expect(
          within(find.byType(OperationBadge)),
          card.kind.isUnit ? findsOneWidget : findsNothing,
        );
      }
      expect(t.takeException(), isNull);
      await capture(t, 'field-prints');
    },
  );
}
