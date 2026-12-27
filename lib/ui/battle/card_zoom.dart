import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import 'selection.dart';

/// A card on the table, without a route, scrim, text panel or dialog controls.
class CardZoom extends StatelessWidget {
  const CardZoom({
    super.key,
    required this.input,
    required this.pack,
    required this.view,
  });
  final BattleInput input;
  final KPack pack;
  final PlayerView view;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: input,
    builder: (context, _) {
      final zoom = input.enlarged;
      if (zoom == null) return const SizedBox.shrink();
      final unit = zoom.unit;
      final hidden = zoom.id == Piece.hiddenId || unit?.masked == true;
      final card = hidden ? null : pack.rules[zoom.id];
      return GestureDetector(
        key: const ValueKey('card-zoom'),
        behavior: HitTestBehavior.opaque,
        onTap: input.back,
        child: LayoutBuilder(
          builder: (_, box) {
            final w = math.min(
              444.0,
              math.min(
                box.maxWidth * .89,
                box.maxHeight * .92 * BattleCardWidget.ratio,
              ),
            );
            return Center(
              child: SizedBox(
                key: const ValueKey('enlarged-card'),
                width: w,
                height: w / BattleCardWidget.ratio,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        blurRadius: 32,
                        spreadRadius: 5,
                        color: Colors.black87,
                      ),
                    ],
                  ),
                  child: IgnorePointer(
                    child: card == null
                        ? const CardBack()
                        : BattleCardWidget(
                            pack: pack,
                            card: card,
                            inspected: unit,
                            tilt: false,
                            reserved: zoom.reserved,
                            resistance: unit == null
                                ? resistanceEntry(view.pieces, view.side, card)
                                : null,
                            mountain: unit == null
                                ? mountainBonus(
                                    pack.rules,
                                    view.pieces,
                                    view.side,
                                    card,
                                  )
                                : 0,
                            morale: unit != null || view.homeImmune
                                ? 0
                                : view.moraleCost(card),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
