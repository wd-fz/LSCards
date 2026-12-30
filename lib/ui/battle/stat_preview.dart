import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../cards/card_back.dart';
import '../cards/field_badge.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';
import 'damage_stamp.dart';

/// The overlay follows the visible unit, not the slot an action may move it
/// into. It never modifies the live card or the input target beneath it.
class StatPreview extends StatelessWidget {
  const StatPreview({
    super.key,
    required this.piece,
    required this.headquarters,
    this.hit,
    this.stats,
  });
  final Piece piece;
  final bool headquarters;
  final ProjectedHit? hit;
  final ProjectedStats? stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final slots = FieldSockets(w, h);
      final damage = hit;
      final defense = stats?.defense ?? -(damage?.loss ?? 0);
      final attack = headquarters ? 0 : stats?.attack ?? 0;
      final defenseSlot = headquarters ? slots.hq : slots.defense;
      final lethal = damage?.lethal == true;
      final unknown = stats?.uncertain == true;
      final tint = lethal || defense < 0 || attack < 0
          ? const Color(0xfffc593a)
          : defense > 0 || attack > 0
          ? const Color(0xffa0e961)
          : damage?.loss == 0
          ? Tone.cyan
          : Stock.amber;
      Widget value(Rect rect, String key, int current, int change) =>
          Positioned.fromRect(
            rect: rect,
            child: FieldStat.preview(
              current + change,
              key: ValueKey('projected-$key-${piece.uid}'),
              base: current,
              headquarters: headquarters,
            ),
          );
      Widget delta(
        Rect slot,
        Widget content, {
        bool both = false,
        bool wide = false,
      }) {
        final size = math.min(38.0, math.min(h * .32, w * .37));
        final width = math.min(
          size * (wide ? 2.05 : 1.52),
          w * (both ? .47 : .89),
        );
        final x = (slot.center.dx - width / 2).clamp(
          w * .035,
          w * .965 - width,
        );
        return Positioned(
          left: x.toDouble(),
          top: slot.top - size - 1,
          width: width,
          height: size,
          child: FittedBox(child: content),
        );
      }

      return TweenAnimationBuilder<double>(
        tween: Tween(begin: .82, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 155),
        curve: Curves.easeOutBack,
        builder: (_, t, child) => Transform.scale(scale: t, child: child),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [tint.withValues(alpha: .28), Colors.transparent],
                    stops: const [0, .64],
                  ),
                  borderRadius: corners,
                  border: Border.all(color: tint, width: lethal ? 2.2 : 1.3),
                ),
              ),
            ),
            if (attack != 0) ...[
              value(slots.attack, 'attack', piece.attack, attack),
              delta(slots.attack, DeltaNumber(attack), both: true),
            ],
            if (defense != 0)
              value(defenseSlot, 'defense', piece.health, defense),
            if (damage != null)
              delta(
                defenseSlot,
                SizedBox(
                  width: lethal || damage.uncertain && damage.loss != null
                      ? 76
                      : 49,
                  height: 38,
                  child: DamageStamp(
                    key: ValueKey('projected-hit-${piece.uid}'),
                    hit: damage,
                  ),
                ),
                both: attack != 0,
                wide: lethal || damage.uncertain,
              )
            else if (defense != 0 || unknown)
              delta(
                defenseSlot,
                DeltaNumber(defense == 0 ? null : defense),
                both: attack != 0,
              ),
          ],
        ),
      );
    },
  );
}

String drawSummary(BuildContext context, ProjectedDraw draw) => [
  if (draw.cards > 0 || draw.uncertain)
    context.tr(
      'ui.previewDraw',
      draw.cards == 0 ? '?' : '${draw.cards}${draw.uncertain ? "+?" : ""}',
    ),
  if (draw.overflow > 0) context.tr('ui.previewOverflow', draw.overflow),
  if (draw.fatigue > 0) context.tr('ui.previewFatigue', draw.fatigue),
].join(' · ');

class DrawHint extends StatelessWidget {
  const DrawHint(this.draw, {super.key});
  final ProjectedDraw draw;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: DecoratedBox(
      decoration: Stock.plaque(radius: 4, line: 1),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, 2, 8, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 19,
              height: 19,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 2,
                    width: 11,
                    height: 15,
                    child: CardBack(),
                  ),
                  Positioned(
                    right: 2,
                    top: 1,
                    width: 12,
                    height: 17,
                    child: CardBack(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Text(
              drawSummary(context, draw),
              style: heading(14, color: Stock.amber, spacing: 0),
            ),
          ],
        ),
      ),
    ),
  );
}
