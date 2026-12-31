import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';

/// History has a printed stamp. While aiming, keep the illustration clear
/// and place an outlined delta immediately above the affected stat.
class DamageStamp extends StatelessWidget {
  const DamageStamp({super.key, required this.hit, this.resolved = false});
  final ProjectedHit hit;
  final bool resolved;

  @override
  Widget build(BuildContext context) {
    final loss = hit.loss;
    final unknown = loss == null;
    final blocked = loss == 0;
    final label = unknown
        ? context.tr('battle.unknownImpact')
        : blocked
        ? context.tr('battle.blocked')
        : resolved
        ? '${context.tr('battle.defense')} −$loss'
        : context.tr('ui.expectedHit', loss);
    return Semantics(
      label: [
        label,
        if (hit.lethal && !resolved) context.tr('ui.lethalHit'),
        if (hit.uncertain && !unknown) context.tr('battle.unknown'),
      ].join('，'),
      excludeSemantics: true,
      child: !resolved
          ? FittedBox(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hit.lethal) ...[
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xff891d13),
                        boxShadow: [
                          BoxShadow(color: Colors.black87, blurRadius: 5),
                        ],
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(4),
                        child: CustomPaint(
                          size: Size(22, 24),
                          painter: _Skull(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                  ],
                  if (blocked)
                    const Icon(
                      Icons.shield,
                      size: 30,
                      color: Stock.ivory,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 6),
                        Shadow(color: Color(0xff264d62), offset: Offset(1, 2)),
                      ],
                    )
                  else if (loss != null)
                    DeltaNumber(-loss),
                  if (unknown || hit.uncertain) const DeltaNumber(null),
                ],
              ),
            )
          : FittedBox(
              child: SizedBox(
                width: hit.lethal || hit.uncertain && !unknown ? 82 : 63,
                height: 49,
                child: CustomPaint(
                  painter: _Burst(
                    unknown
                        ? Stock.ink
                        : blocked
                        ? const Color(0xff35494e)
                        : const Color(0xffa1291f),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                    child: FittedBox(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hit.lethal) ...[
                            const CustomPaint(
                              size: Size(22, 24),
                              painter: _Skull(),
                            ),
                            const SizedBox(width: 3),
                          ],
                          if (blocked)
                            const Icon(
                              Icons.shield,
                              size: 25,
                              color: Stock.ivory,
                            )
                          else if (!unknown)
                            Text(
                              '-$loss',
                              style: figures(
                                32,
                                color: Stock.ivory,
                                spacing: 0,
                              ),
                            ),
                          if (hit.uncertain)
                            Text(
                              '?',
                              style: figures(
                                unknown ? 32 : 23,
                                color: Stock.amber,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class DeltaNumber extends StatelessWidget {
  const DeltaNumber(this.delta, {super.key});
  final int? delta;

  @override
  Widget build(BuildContext context) {
    final n = delta;
    final text = n == null
        ? '?'
        : n > 0
        ? '+$n'
        : '−${-n}';
    final color = n == null
        ? Stock.amber
        : n > 0
        ? const Color(0xffb4ff73)
        : const Color(0xffff8061);
    final style = figures(38, spacing: 0, color: color).copyWith(height: 1.05);
    return Stack(
      children: [
        ExcludeSemantics(
          child: Text(
            text,
            textScaler: TextScaler.noScaling,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 5
                ..strokeJoin = StrokeJoin.round
                ..color = const Color(0xff201710),
              shadows: const [Shadow(offset: Offset(1, 2), blurRadius: 6)],
            ),
          ),
        ),
        Text(text, textScaler: TextScaler.noScaling, style: style),
      ],
    );
  }
}

class _Burst extends CustomPainter {
  const _Burst(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final path = Path();
    for (var i = 0; i < 30; i++) {
      final a = i * math.pi / 15;
      final r = i.isOdd ? .392 : (i % 4 == 0 ? .5 : .46);
      final x = center.dx + size.width * r * math.cos(a);
      final y = center.dy + size.height * r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    final paint = Paint()
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      path,
      paint
        ..color = const Color(0xd31c100a)
        ..strokeWidth = 4,
    );
    canvas.drawPath(
      path,
      paint
        ..color = Stock.trim
        ..strokeWidth = 2,
    );
    canvas.drawPath(
      path,
      paint
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_Burst oldDelegate) => color != oldDelegate.color;
}

class _Skull extends CustomPainter {
  const _Skull();
  @override
  void paint(Canvas canvas, Size size) {
    final cut = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(const Rect.fromLTWH(0, 0, 22, 19))
      ..addOval(const Rect.fromLTWH(3, 7, 6, 6))
      ..addOval(const Rect.fromLTWH(13, 7, 6, 6))
      ..moveTo(11, 12)
      ..lineTo(9, 16)
      ..lineTo(13, 16)
      ..close();
    final ink = Paint()..color = Stock.ivory;
    canvas.drawPath(cut, ink);
    for (final x in [5.5, 9.5, 13.5]) {
      canvas.drawRect(Rect.fromLTWH(x, 17, 3, 5), ink);
    }
  }

  @override
  bool shouldRepaint(_Skull oldDelegate) => false;
}
