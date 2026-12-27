import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../state/animation_director.dart';
import '../style.dart';
import '../words.dart';

/// A paint-only layer over the settled formation. It owns no gesture targets
/// and never replaces the cards or their drag sources.
class ConversionEffects extends StatelessWidget {
  const ConversionEffects({
    super.key,
    required this.clock,
    required this.pulse,
    required this.viewer,
    required this.positions,
  });

  final Animation<double> clock;
  final ConversionPulse pulse;
  final Side viewer;
  final Map<int, Rect> positions;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (pulse.units.isNotEmpty)
            CustomPaint(
              key: const ValueKey('conversion-sweep'),
              painter: _Sweep(clock, [
                for (final id in pulse.units) ?positions[id],
              ]),
            ),
          for (final side in Side.values)
            if (pulse.zones.keys.any((k) => k.$1 == side))
              Align(
                alignment: side == viewer
                    ? Alignment.bottomLeft
                    : Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        for (final entry in pulse.zones.entries)
                          if (entry.key.$1 == side)
                            _ZoneBadge(
                              clock: clock,
                              mine: side == viewer,
                              zone: entry.key.$2,
                              count: entry.value,
                            ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    ),
  );
}

class _ZoneBadge extends StatelessWidget {
  const _ZoneBadge({
    required this.clock,
    required this.mine,
    required this.zone,
    required this.count,
  });
  final Animation<double> clock;
  final bool mine;
  final String zone;
  final int count;

  @override
  Widget build(BuildContext context) {
    final accent = mine ? Tone.mint : Tone.red;
    final who = context.tr(mine ? 'you' : 'enemy');
    final pile = context.tr('battle.$zone');
    final label = context.tr('effect.convert');
    return AnimatedBuilder(
      animation: clock,
      child: Container(
        key: ValueKey('conversion-$zone'),
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xf009171a),
          border: Border.all(color: accent),
          borderRadius: corners,
        ),
        child: Row(
          children: [
            Icon(
              zone == 'deck' ? Icons.layers : Icons.style,
              color: accent,
              size: 18,
            ),
            const SizedBox(width: 5),
            Text('$who$pile', style: heading(13, color: accent)),
            const SizedBox(width: 5),
            const Icon(Icons.swap_horiz, size: 17, color: Tone.gold),
            Text('$label ×$count', style: heading(13, color: Tone.paper)),
          ],
        ),
      ),
      builder: (_, child) {
        final t = clock.value;
        final enter = Curves.easeOut.transform((t * 6).clamp(0, 1));
        final fade = ((1 - t) * 4).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(-14 * (1 - enter), (mine ? -8 : 8) * (1 - fade)),
          child: Opacity(opacity: enter * fade, child: child),
        );
      },
    );
  }
}

class _Sweep extends CustomPainter {
  _Sweep(this.clock, this.rects) : super(repaint: clock);

  final Animation<double> clock;
  final List<Rect> rects;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    if (t <= 0 || t >= 1) return;
    final alpha = math.min(1.0, math.min(8 * t, 3 * (1 - t)));
    final accent = Color.lerp(Tone.gold, Tone.mint, t)!;
    final paint = Paint();
    for (final rect in rects) {
      final edge = rect.shortestSide;
      if (edge < 2) continue;
      final frame = RRect.fromRectAndRadius(rect, Radius.circular(edge * .075));
      final x = rect.left + (rect.width + edge) * t - edge / 2;
      final origin = Offset(x, rect.center.dy);
      final band = Offset(edge * .42, edge * .14);
      canvas.save();
      canvas.clipRRect(frame);
      paint
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.linear(
          origin - band,
          origin + band,
          [
            Colors.transparent,
            Tone.mint.withValues(alpha: .47 * alpha),
            Tone.paper.withValues(alpha: .90 * alpha),
            Tone.gold.withValues(alpha: .55 * alpha),
            Colors.transparent,
          ],
          const [0, .39, .49, .54, 1],
        );
      canvas.drawRect(rect, paint);
      canvas.restore();
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = accent.withValues(alpha: alpha);
      canvas.drawRRect(frame.inflate(1), paint);

      // Paired corners snap into place while brass flecks peel off the edges.
      final gap = edge * .14 * (1 - t) * (1 - t);
      for (final sign in [-1.0, 1.0]) {
        final corner = sign < 0 ? rect.topLeft : rect.bottomRight;
        final tip = corner + Offset(sign * gap, sign * gap);
        final arm = -sign * edge * .22;
        paint
          ..strokeWidth = 3
          ..color = Tone.paper.withValues(alpha: alpha);
        canvas.drawLine(tip, tip + Offset(arm, 0), paint);
        canvas.drawLine(tip, tip + Offset(0, arm), paint);
        for (var i = 0; i < 4; i++) {
          final point =
              rect.center +
              Offset(
                sign * rect.width * (.44 + t * (.10 + .045 * i)),
                sign * rect.height * (.36 - i * .22 - t * .19),
              );
          paint
            ..strokeWidth = 1.8
            ..color = (i.isEven ? Tone.gold : Tone.mint).withValues(
              alpha: alpha,
            );
          canvas.drawLine(point, point + const Offset(3, -5) * alpha, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Sweep oldDelegate) =>
      oldDelegate.clock != clock || oldDelegate.rects != rects;
}
