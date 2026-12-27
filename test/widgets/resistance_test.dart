import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/ui/cards/battle_card.dart';
import 'package:lscards/ui/cards/field_badge.dart';
import 'package:lscards/ui/deck_builder/keyword_filter.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);

  testWidgets('同一手牌在无同伴时预览自伤，有同伴时预览加防', (t) async {
    final unit = base.rules['tide.scout'].copyWith(
      health: 4,
      resistance: 3,
      traits: [Trait.resistance],
      abilities: [],
    );
    expect(const KeywordFilter(resistance: 3).matches(unit), isTrue);
    expect(const KeywordFilter(resistance: 1).matches(unit), isFalse);
    final ally = Piece.deploy(7, Side.a, unit, 1);
    await mount(
      t,
      Scaffold(
        body: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final field in [
                <Piece>[],
                [ally],
              ])
                SizedBox(
                  width: 250,
                  height: 350,
                  child: BattleCardWidget(
                    pack: base,
                    card: unit,
                    tilt: false,
                    resistance: resistanceEntry(field, Side.a, unit),
                  ),
                ),
            ],
          ),
        ),
      ),
      viewport: const Size(580, 406),
    );
    expect(find.text('自身受伤 3'), findsOneWidget);
    expect(find.text('防御 +3'), findsOneWidget);
    final badges = t.widgetList<FieldStat>(find.byType(FieldStat));
    expect(badges.singleWhere((b) => b.wounded).number, 1);
    expect(badges.singleWhere((b) => b.raised).number, 7);
  });
}
