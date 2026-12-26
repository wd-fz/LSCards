import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/rendering.dart' show CustomPainter;

import '../style.dart';

/// Artwork goes behind this layer, game data in front. The workshop exports
/// the very same frame with a flat key colour in place of the artwork.
class CardFrame extends CustomPainter {
  const CardFrame({
    required this.isUnit,
    required this.tint,
    this.blank = false,
  });

  final bool isUnit, blank;
  final Color tint;

  static const ratio = 5 / 7;
  static const face = Size(200, 280);
  // Export at 5x for a 1000 × 1400 card centred on an opaque grey sheet.
  static const _sheet = Size(220, 308);
  static const templateSize = Size(1100, 1540);
  static const _grey = Color(0xff808080);
  static const _green = Color(0xff00ff00);

  Rect get art => Rect.fromLTWH(4, 4, 192, face.height * (isUnit ? .65 : .55));
  Rect get name => Rect.fromLTWH(4, art.bottom, 192, 23);
  Rect get description =>
      Rect.fromLTRB(9, name.bottom + 2, 191, isUnit ? 249 : 255);

  static const cost = Rect.fromLTWH(5, 5, 34, 34);
  static const action = Rect.fromLTWH(8, 40, 28, 23);
  static const attack = Rect.fromLTWH(5, 248, 29, 29);
  static const defense = Rect.fromLTWH(166, 248, 29, 29);
  static const type = Rect.fromLTWH(88, 254, 24, 24);

  // A single repeatable grain pattern. Keep the illustration opening completely
  // free of texture, including in high-resolution chroma-key exports.
  static final _grain = () {
    final random = math.Random(47);
    final points = Float32List(3600);
    for (var i = 0; i < points.length; i += 2) {
      points[i] = random.nextDouble() * 192 + 4;
      points[i + 1] = random.nextDouble() * 118 + 158;
    }
    return points;
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (blank) {
      canvas.drawRect(Offset.zero & size, Paint()..color = _grey);
      canvas.scale(size.width / _sheet.width, size.height / _sheet.height);
      canvas.translate(
        (_sheet.width - face.width) / 2,
        (_sheet.height - face.height) / 2,
      );
      canvas.drawRect(art, Paint()..color = _green);
    } else {
      canvas.scale(size.width / face.width, size.height / face.height);
    }

    final dark = Color.lerp(Tone.deep, tint, .16)!;
    final rim = Color.lerp(tint, Tone.paper, .27)!;
    final outer = RRect.fromRectAndRadius(
      Offset.zero & face,
      const Radius.circular(5),
    );
    final fill = Paint();
    final stroke = Paint()..style = PaintingStyle.stroke;
    void outline(RRect r, Color color, double width) => canvas.drawRRect(
      r,
      stroke
        ..color = color
        ..strokeWidth = width,
    );
    canvas.drawDRRect(
      outer,
      RRect.fromRectAndRadius(art, Radius.zero),
      fill..color = dark,
    );
    outline(outer.deflate(1.6), tint, 1.6);
    outline(outer.deflate(.4), Tone.deep, .8);

    // Inset nameplate, paper and bottom rail.
    final paper = Rect.fromLTRB(4, name.bottom, 196, 257);
    canvas.drawRect(paper, fill..color = const Color(0xffefe6ce));
    canvas.drawRect(
      paper.deflate(1.5),
      stroke
        ..color = const Color(0x64796742)
        ..strokeWidth = .6,
    );
    final plate = Color.lerp(Tone.deep, tint, .26)!;
    canvas.drawRect(name.deflate(1), fill..color = plate);
    canvas.drawLine(
      name.topLeft + const Offset(1, 1.6),
      name.topRight + const Offset(-1, 1.6),
      stroke
        ..color = const Color(0x33ffffff)
        ..strokeWidth = .7,
    );
    for (final x in [10.0, 190.0]) {
      final pin = Offset(x, name.center.dy);
      canvas.drawCircle(pin, 1.45, fill..color = dark);
      canvas.drawCircle(pin, .95, fill..color = rim);
    }
    canvas.drawRect(
      name.deflate(.7),
      stroke
        ..color = rim
        ..strokeWidth = .9,
    );
    canvas.drawRect(const Rect.fromLTWH(4, 257, 192, 1), fill..color = tint);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(4, name.top, 196, 276));
    canvas.drawRawPoints(
      ui.PointMode.points,
      _grain,
      stroke
        ..color = const Color(0x190d1b1d)
        ..strokeWidth = .38,
    );
    canvas.restore();

    void badge(Rect rect, Color color, Color trim, double radius) {
      final r = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      canvas.drawRRect(r, fill..color = color);
      outline(r, Tone.deep, 1.6);
      outline(r.deflate(1.1), trim, 1.1);
    }

    badge(cost, Tone.gold, const Color(0xffffeabc), 3);
    if (isUnit) {
      badge(action, Tone.deep, Tone.gold, 3);
      badge(attack, const Color(0xffac4226), Tone.paper, 15);
      badge(defense, const Color(0xff17645a), Tone.paper, 15);
    }
    badge(type, Tone.deep, rim, 12);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CardFrame old) =>
      isUnit != old.isUnit || tint != old.tint || blank != old.blank;
}
