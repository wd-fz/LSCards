import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../words.dart';
import 'insignia.dart';

abstract final class Stock {
  static const ink = Color(0xff26231e);
  static const black = Color(0xff191814);
  static const paper = Color(0xffe0d1b6);
  static const ivory = Color(0xffffefd0);
  static const trim = Color(0xffd6bf98);
  static const amber = Color(0xffffbd4f);
  static const leather = Color(0xff211e19);

  static BoxDecoration plaque({
    Color color = ink,
    double radius = 4,
    double line = 1.3,
  }) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: trim, width: line),
    boxShadow: const [
      BoxShadow(color: Color(0x750f0c09), offset: Offset(0, 1)),
    ],
  );
}

/// Render one sheet for all the cards. Replaying thousands of translucent
/// points per card stalls software WebGL during a turn transition.
class CardStock extends CustomPainter {
  const CardStock();
  static Float32List _grain(int seed) {
    final rng = math.Random(seed);
    final dots = Float32List(6800);
    for (var i = 0; i < dots.length; i += 2) {
      final edge = rng.nextDouble();
      final inset = edge * edge * 13;
      dots[i] = i % 10 == 0
          ? (i % 20 == 0 ? inset : 200 - inset)
          : rng.nextDouble() * 200;
      dots[i + 1] = i % 10 == 2 ? 280 - inset : rng.nextDouble() * 280;
    }
    return dots;
  }

  static const _scale = 3.0;
  static const _sheet = Rect.fromLTWH(0, 0, 200 * _scale, 280 * _scale);
  static final ui.Image _paper = () {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_scale);
    const bounds = Rect.fromLTWH(0, 0, 200, 280);
    final p = Paint();
    canvas.drawRect(
      bounds,
      p
        ..shader = const RadialGradient(
          center: Alignment(.06, .44),
          radius: .91,
          colors: [
            Color(0xfff1e5ca),
            Stock.paper,
            Color(0xffc7b18e),
            Color(0xff907854),
          ],
          stops: [0, .53, .88, 1],
        ).createShader(bounds),
    );
    p
      ..shader = null
      ..strokeWidth = .8;
    canvas.drawRawPoints(
      ui.PointMode.points,
      _grain(7),
      p..color = const Color(0x21422b13),
    );
    canvas.drawRawPoints(
      ui.PointMode.points,
      _grain(39),
      p..color = const Color(0x58fff1d0),
    );
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(_sheet.width.toInt(), _sheet.height.toInt());
    } finally {
      picture.dispose();
    }
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final rim = RRect.fromRectAndRadius(bounds, const Radius.circular(5));
    canvas.save();
    canvas.clipRRect(rim);
    canvas.drawImageRect(
      _paper,
      _sheet,
      bounds,
      Paint()..filterQuality = FilterQuality.low,
    );
    canvas.restore();
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRRect(rim.deflate(.5), p..color = const Color(0xff705e48));
    canvas.drawRRect(rim.deflate(1.5), p..color = const Color(0x99fff5dd));
  }

  @override
  bool shouldRepaint(CardStock oldDelegate) => false;
}

/// Both card sizes show the same silhouette in the same place between stats.
class BranchBadge extends StatelessWidget {
  const BranchBadge(this.kind, {super.key, this.compact = false});
  final CardKind kind;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final label = context.tr('kind.${kind.name}');
    return Tooltip(
      message: label,
      // Hover can explain the branch, but a long press always inspects the card.
      triggerMode: TooltipTriggerMode.manual,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        child: DecoratedBox(
          decoration: compact
              ? Stock.plaque(radius: 3, line: .9)
              : Stock.plaque(radius: 5),
          child: Padding(
            padding: compact
                ? const EdgeInsets.all(.5)
                : const EdgeInsets.symmetric(horizontal: 2, vertical: 1.5),
            child: CustomPaint(painter: BranchMark(kind, Stock.ivory)),
          ),
        ),
      ),
    );
  }
}

/// A row of four steel or three bronze tabs, two silver stars or one winged
/// gold star. The number of marks matches the deck limit for the rarity.
class RankMark extends CustomPainter {
  const RankMark(this.rarity);
  final Rarity rarity;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 64, size.height / 22);
    final p = Paint()..strokeJoin = StrokeJoin.round;
    void metal(Path path, Color top, Color bottom, {double stroke = .85}) {
      p
        ..shader = null
        ..style = PaintingStyle.fill
        ..color = const Color(0x704b3822);
      canvas.drawPath(path.shift(const Offset(.3, 1.2)), p);
      p.color = Colors.white;
      p.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [top, Color.lerp(top, bottom, .40)!, bottom],
      ).createShader(path.getBounds());
      canvas.drawPath(path, p);
      p
        ..shader = null
        ..color = const Color(0xff51402d)
        ..strokeWidth = stroke
        ..style = PaintingStyle.stroke;
      canvas.drawPath(path, p);
    }

    Path star(double x, double r) {
      final path = Path();
      for (var i = 0; i < 10; i++) {
        final theta = i * math.pi / 5;
        final rad = i.isEven ? r : r * .46;
        final dx = x + math.sin(theta) * rad, dy = -math.cos(theta) * rad;
        if (i == 0) {
          path.moveTo(dx, dy);
        } else {
          path.lineTo(dx, dy);
        }
      }
      return path..close();
    }

    switch (rarity) {
      case Rarity.standard || Rarity.limited:
        final bronze = rarity == Rarity.limited;
        for (var i = 0; i < rarity.copies; i++) {
          final x = (i - (rarity.copies - 1) / 2) * (bronze ? 15 : 13);
          final w = bronze ? 5.2 : 4.2;
          final y = bronze ? 6.8 : 5.8;
          metal(
            Path()
              ..moveTo(x - w + 2, -y)
              ..lineTo(x + w + 2, -y)
              ..lineTo(x + w - 2, y)
              ..lineTo(x - w - 2, y)
              ..close(),
            bronze ? const Color(0xffd49655) : const Color(0xff9a9182),
            bronze ? const Color(0xff6f381a) : const Color(0xff463e36),
          );
        }
      case Rarity.special:
        for (final x in [-11.0, 11.0]) {
          metal(
            Path()..addRect(
              Rect.fromCenter(center: Offset(x, 0), width: 17, height: 17),
            ),
            const Color(0xff898278),
            const Color(0xff38332e),
          );
          metal(
            star(x, 7.4),
            const Color(0xffffffff),
            const Color(0xffc6bdad),
            stroke: .45,
          );
        }
      case Rarity.elite:
        const gold = Color(0xffffdd75), shade = Color(0xff965311);
        for (var i = 0; i < 3; i++) {
          final x = 30 - i * 4.0, y = -7 + i * 5.0;
          metal(
            Path()
              ..moveTo(-x, y)
              ..lineTo(x, y)
              ..lineTo(x - 3.5, y + 4)
              ..lineTo(-x + 3.5, y + 4)
              ..close(),
            gold,
            shade,
          );
        }
        metal(star(0, 12), gold, shade, stroke: 1.15);
        metal(
          star(0, 8.6),
          const Color(0xfffff3a3),
          const Color(0xffd28b24),
          stroke: .5,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RankMark oldDelegate) => oldDelegate.rarity != rarity;
}
