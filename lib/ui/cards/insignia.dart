import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';

/// Stencils cut on a 24 by 24 grid. Keep the outline legible in the hand fan.
class BranchMark extends CustomPainter {
  const BranchMark(this.kind, this.color);
  final CardKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final side = math.min(size.width, size.height);
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 24);
    final ink = Paint()..color = color;
    void block(double x, double y, double w, double h) =>
        canvas.drawRect(Rect.fromLTWH(x, y, w, h), ink);
    void silhouette(List<double> points) {
      final path = Path()..moveTo(points[0], points[1]);
      for (var i = 2; i < points.length; i += 2) {
        path.lineTo(points[i], points[i + 1]);
      }
      canvas.drawPath(path..close(), ink);
    }

    switch (kind) {
      case CardKind.headquarters:
        // dart format off
        silhouette(const [
          2, 21,  2, 9,  5, 9,  5, 12,  8, 12,
          8, 9,  16, 9,  16, 12,  19, 12,  19, 9,
          22, 9,  22, 21,  14, 21,  14, 16,  10, 16,
          10, 21,
        ]);
        // dart format on
        block(11, 2, 1.6, 8);
        // dart format off
        silhouette(const [
          12, 2,  20, 2,  18, 4.5,  20, 7,  12, 7,
        ]);
        // dart format on
      case CardKind.infantry:
        // Helmet, pack, bent legs and a rifle carried at the shoulder.
        canvas.drawCircle(const Offset(13.2, 4), 2.65, ink);
        block(10.5, 3, 6, 1.25);
        // dart format off
        silhouette(const [
          10,6, 14,6, 16,9, 19,7.7, 20,9.4, 15.3,12,
          13.5,10.8, 13,13.6, 16,16.5, 17,21, 19,22,
          19,23, 15,23, 13.5,18, 10.9,16.2, 9,19, 6,21.8,
          6.8,23, 2.7,23, 3.1,21, 6.3,17.5, 8,13.3,
          7,12.4, 5.7,11.8, 7,6.4,
        ]);
        silhouette(const [10,10, 23,5.2, 23.6,6.3, 18,8.6, 17,10, 11,12]);
        // dart format on
      case CardKind.tank:
        // dart format off
        silhouette(const [
          2, 13,  5, 10,  7, 10,  8, 6,  15, 6,
          16, 10,  19, 10,  22, 13,
        ]);
        // dart format on
        block(14, 7, 9, 1.7);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(1.8, 15.3, 20.4, 3.6),
            const Radius.circular(2),
          ),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.9,
        );
      case CardKind.artillery:
        // dart format off
        silhouette(const [
          3, 11,  19, 4,  20, 3,  22, 3,  23, 6,
          20, 7,  19, 6.6,  12, 10,  14, 12,  11, 13,
          10, 11,  5, 14,
        ]);
        // dart format on
        canvas.drawCircle(
          const Offset(7, 17),
          3.5,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.3,
        );
        silhouette(const [11, 13, 14, 13, 22, 20, 17, 20]);
      case CardKind.fighter:
        // dart format off
        silhouette(const [
          12, 1,  13.6, 4,  14, 9,  22.5, 13,  22.5, 15,
          14, 13,  13, 19,  16, 21,  16, 22.5,  12, 21.6,
          8, 22.5,  8, 21,  11, 19,  10, 13,  1.5, 15,
          1.5, 13,  10, 9,  10.4, 4,
        ]);
        // dart format on
      case CardKind.bomber:
        // dart format off
        silhouette(const [
          11, 2,  13, 2,  14, 8,  23, 10,  23, 13,
          14, 12,  13.3, 18,  18, 18,  18, 21,  6, 21,
          6, 18,  10.7, 18,  10, 12,  1, 13,  1, 10,
          10, 8,
        ]);
        // dart format on
        for (final x in [5.0, 16.5]) {
          block(x, 6, 2.5, 8);
        }
      case CardKind.order:
        silhouette(const [9, 2, 15, 2, 14, 15, 10, 15]);
        canvas.drawCircle(const Offset(12, 20), 2.6, ink);
      case CardKind.counter:
        canvas.drawPath(
          Path()
            ..moveTo(5, 7.5)
            ..cubicTo(5, 0, 19, 0, 19, 7.5)
            ..cubicTo(19, 12, 12, 11, 12, 15.5),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.2,
        );
        canvas.drawCircle(const Offset(12, 20), 2.6, ink);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BranchMark oldDelegate) =>
      kind != oldDelegate.kind || color != oldDelegate.color;
}

/// One naval, mountain or land-service seal per country. A mod without
/// a built-in seal uses the same compass as the headquarters.
class NationSeal extends CustomPainter {
  const NationSeal(this.faction, this.ink);
  final String faction;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()..color = ink;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    void turn(double n) {
      canvas.translate(12, 12);
      canvas.rotate(n);
      canvas.translate(-12, -12);
    }

    void star(int arms, double inner) {
      final path = Path();
      for (var i = 0; i < arms * 2; i++) {
        final a = i * math.pi / arms;
        final r = i.isEven ? 10.4 : inner;
        final x = 12 + math.sin(a) * r;
        final y = 12 - math.cos(a) * r;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path..close(), paint);
    }

    switch (faction) {
      case 'tide':
        canvas.drawCircle(const Offset(12, 5), 2.8, line);
        canvas.drawPath(
          Path()
            ..moveTo(12, 8)
            ..lineTo(12, 21)
            ..moveTo(6, 10)
            ..lineTo(18, 10)
            ..moveTo(3.5, 14.5)
            ..quadraticBezierTo(4, 19, 12, 21)
            ..quadraticBezierTo(20, 19, 20.5, 14.5),
          line,
        );
        canvas.drawPath(
          Path()
            ..moveTo(1, 16)
            ..lineTo(2, 11)
            ..lineTo(7, 15)
            ..close()
            ..moveTo(23, 16)
            ..lineTo(22, 11)
            ..lineTo(17, 15)
            ..close(),
          paint,
        );
      case 'japan':
        // Sun above two breaking waves.
        canvas.drawCircle(const Offset(12, 8), 5, paint);
        for (final y in [14.0, 18.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(2, y)
              ..quadraticBezierTo(7, y - 3, 12, y)
              ..quadraticBezierTo(17, y + 3, 22, y)
              ..lineTo(22, y + 2.5)
              ..quadraticBezierTo(17, y + 5.5, 12, y + 2.5)
              ..quadraticBezierTo(7, y - .5, 2, y + 2.5)
              ..close(),
            paint,
          );
        }
      case 'china':
        // Five plum petals surround the same centre on cards and headquarters.
        for (var i = 0; i < 5; i++) {
          canvas.drawOval(const Rect.fromLTWH(8.7, 1.2, 6.6, 7.5), paint);
          turn(2 * math.pi / 5);
        }
        canvas.drawCircle(const Offset(12, 12), 2.15, paint);
      case 'ridge':
        canvas.drawPath(
          Path()
            ..moveTo(0, 20)
            ..lineTo(7, 7)
            ..lineTo(10, 12)
            ..lineTo(15, 3)
            ..lineTo(24, 20)
            ..lineTo(14, 20)
            ..lineTo(17, 13)
            ..lineTo(14, 14)
            ..lineTo(14, 9)
            ..lineTo(8, 20)
            ..close(),
          paint,
        );
      case 'river':
        for (final y in [6.0, 11.0, 16.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(2, y)
              ..quadraticBezierTo(7, y - 4, 12, y)
              ..quadraticBezierTo(17, y + 4, 22, y),
            line..strokeWidth = 2.4,
          );
        }
      case 'ember':
        star(5, 4.9);
      case 'pine':
        canvas.drawPath(
          Path()
            ..moveTo(12, 1)
            ..lineTo(19, 10)
            ..lineTo(16, 10)
            ..lineTo(22, 18)
            ..lineTo(14, 18)
            ..lineTo(14, 22)
            ..lineTo(10, 22)
            ..lineTo(10, 18)
            ..lineTo(2, 18)
            ..lineTo(8, 10)
            ..lineTo(5, 10)
            ..close(),
          paint,
        );
      case 'reef':
        canvas.drawPath(
          Path()
            ..moveTo(3, 16)
            ..lineTo(13, 2)
            ..lineTo(13, 16)
            ..close()
            ..moveTo(15, 7)
            ..lineTo(21, 16)
            ..lineTo(15, 16)
            ..close()
            ..moveTo(1, 18)
            ..lineTo(23, 18)
            ..lineTo(18, 22)
            ..lineTo(6, 22)
            ..close(),
          paint,
        );
      case 'dune':
        canvas.drawCircle(const Offset(12, 12), 5.5, paint);
        for (var i = 0; i < 8; i++) {
          canvas.drawLine(const Offset(12, 1), const Offset(12, 4.5), line);
          turn(math.pi / 4);
        }
      case 'frost':
        for (var i = 0; i < 6; i++) {
          canvas.drawPath(
            Path()
              ..moveTo(12, 1)
              ..lineTo(12, 12)
              ..moveTo(9, 4)
              ..lineTo(12, 7)
              ..lineTo(15, 4),
            line,
          );
          turn(math.pi / 3);
        }
      case 'forge':
        canvas.drawPath(
          Path()
            ..moveTo(1, 5)
            ..lineTo(23, 5)
            ..lineTo(17, 12)
            ..lineTo(14, 12)
            ..lineTo(14, 16)
            ..lineTo(19, 18)
            ..lineTo(19, 20)
            ..lineTo(5, 20)
            ..lineTo(5, 18)
            ..lineTo(10, 16)
            ..lineTo(10, 12)
            ..lineTo(5, 12)
            ..close(),
          paint,
        );
      case 'dusk':
        canvas.drawPath(
          Path()
            ..moveTo(15, 2)
            ..cubicTo(-2, 9, 15, 26, 22, 12)
            ..cubicTo(19, 27, -1, 23, 3, 9)
            ..quadraticBezierTo(6, 1, 15, 2)
            ..close(),
          paint,
        );
        canvas.drawCircle(const Offset(16.5, 8), 2.3, paint);
      default:
        final code = faction.codeUnits.fold<int>(
          0,
          (v, c) => (v * 31 + c) & 0xffff,
        );
        turn((code % 8) * math.pi / 16);
        canvas.drawCircle(const Offset(12, 12), 7.5, line..strokeWidth = 1.4);
        star(3 + (code ~/ 8) % 6, 2.6 + (code % 4) * .6);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(NationSeal oldDelegate) =>
      faction != oldDelegate.faction || ink != oldDelegate.ink;
}
