import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import '../words.dart';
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
      final commander = card?.kind == CardKind.headquarters && unit != null
          ? (unit.owner == view.side ? view.me : view.opponent)
          : null;
      final words = RuleText(context.tr, pack.name);
      final marks = <String>[
        if (card != null)
          for (final binding
              in (unit?.keywordLevels ?? card.keywordLevels).entries)
            if (pack.rules.keywords[binding.key] case final k?
                when k.description.isNotEmpty)
              '${k.label(binding.value)} · ${k.explain(binding.value)}',
        if (!hidden && unit != null) ...[
          for (final e
              in commander?.marks.entries ?? const <MapEntry<String, int>>[])
            '${e.key}  ${e.value}',
          for (final e in unit.marks.entries)
            if (e.key.startsWith('mod:')) '${e.key.substring(4)}  ${e.value}',
          for (final e in [
            ...unit.marks.entries,
            ...?commander?.pending.entries,
          ])
            if (pack.rules.schedules[e.key] case final pair?)
              '${pack.name(pair.$1.id)} × ${e.value} · ${words.ability(pair.$2)}',
        ],
      ];
      return GestureDetector(
        key: const ValueKey('card-zoom'),
        behavior: HitTestBehavior.opaque,
        onTap: input.back,
        child: LayoutBuilder(
          builder: (_, box) {
            final footer = marks.isEmpty
                ? 0.0
                : math.min(box.maxHeight * .28, 96.0);
            final w = math.min(
              444.0,
              math.min(
                box.maxWidth * .89,
                (box.maxHeight - footer) * .92 * BattleCardWidget.ratio,
              ),
            );
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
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
                                    ? resistanceEntry(
                                        view.pieces,
                                        view.side,
                                        card,
                                        rules: pack.rules,
                                      )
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
                  if (marks.isNotEmpty)
                    SizedBox(
                      width: w,
                      height: footer,
                      child: Material(
                        color: Colors.black87,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            marks.join('\n'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}
