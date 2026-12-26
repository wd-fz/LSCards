import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../style.dart';
import '../words.dart';

/// A card back takes no card, nation or cost. It cannot accidentally render
/// the secret identity into the accessibility tree or hover preview.
class CardBack extends StatelessWidget {
  const CardBack({super.key, this.unit = false});
  final bool unit;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr(unit ? 'battle.masked' : 'battle.hiddenHand'),
    excludeSemantics: true,
    child: ClipRRect(
      borderRadius: corners,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff284b4d), Color(0xff142c30), Color(0xff122024)],
          ),
        ),
        child: CustomPaint(
          painter: const _BackPlate(),
          child: unit
              ? LayoutBuilder(
                  builder: (context, c) {
                    if (c.maxHeight < 56 || c.maxWidth < 47) {
                      return const SizedBox.expand();
                    }
                    return Align(
                      alignment: const Alignment(0, .76),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          color: Tone.ground,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          child: Text(
                            context.tr('trait.covert'),
                            style: heading(12, color: Tone.gold, spacing: 1.8),
                          ),
                        ),
                      ),
                    );
                  },
                )
              : const SizedBox.expand(),
        ),
      ),
    ),
  );
}

class _BackPlate extends CustomPainter {
  const _BackPlate();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, k = math.min(w, h);
    final length = math.max(3.0, k * .066);
    final pen = Paint()
      ..color = const Color(0x2550c5c3)
      ..strokeWidth = .7
      ..style = PaintingStyle.stroke;
    for (double x = -h; x < w; x += length) {
      canvas.drawLine(Offset(x, 0), Offset(x + h, h), pen);
      canvas.drawLine(Offset(x, h), Offset(x + h, 0), pen);
    }
    pen.color = const Color(0xffcda86c);
    final edge = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(edge.deflate(1.25), const Radius.circular(4)),
      pen..strokeWidth = 1.3,
    );
    canvas.drawRect(edge.deflate(k * .068), pen..strokeWidth = .65);
    final center = edge.center;
    final r = k * .28;
    canvas.drawCircle(center, r, Paint()..color = Tone.ground);
    canvas.drawCircle(center, r, pen..strokeWidth = 1.1);
    canvas.drawCircle(center, r * .84, pen..strokeWidth = .7);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    for (var i = 0; i < 24; i++) {
      canvas.drawLine(
        Offset(0, r * .84),
        Offset(0, i % 6 == 0 ? r * 1.22 : r * .99),
        pen..strokeWidth = i % 6 == 0 ? 1.5 : .6,
      );
      canvas.rotate(math.pi / 12);
    }
    canvas.rotate(math.pi / 6);
    final needle = Path()
      ..moveTo(0, -r * .71)
      ..lineTo(r * .23, 0)
      ..lineTo(0, r * .71)
      ..lineTo(-r * .23, 0)
      ..close();
    canvas.drawPath(needle, pen..strokeWidth = 1.15);
    canvas.drawPath(
      Path()
        ..moveTo(0, -r * .71)
        ..lineTo(r * .23, 0)
        ..lineTo(-r * .23, 0)
        ..close(),
      Paint()..color = Tone.gold,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackPlate oldDelegate) => false;
}
