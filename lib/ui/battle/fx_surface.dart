import 'dart:ui' as ui;
import 'dart:ui' hide Gradient;

/// The battle painter uses the same curves, particles and coordinates on
/// Flutter and the independent browser canvas. Each backend only translates
/// these drawing primitives. No second copy of the effects or timeline.
abstract interface class FxSurface {
  FxPath path();
  void save();
  void restore();
  void translate(double x, double y);
  void rotate(double radians);
  void scale(double x, [double? y]);
  void clipRect(Rect rect);
  void drawLine(Offset a, Offset b, FxInk ink);
  void drawCircle(Offset center, double r, FxInk ink);
  void drawRect(Rect rect, FxInk ink);
  void drawRRect(RRect rect, FxInk ink);
  void drawOval(Rect rect, FxInk ink);
  void drawArc(Rect rect, double start, double sweep, bool wedge, FxInk ink);
  void drawPath(FxPath path, FxInk ink);
}

abstract class FxPath {
  void moveTo(double x, double y);
  void lineTo(double x, double y);
  void quadraticBezierTo(double cx, double cy, double x, double y);
  void close();
  void addPolygon(List<Offset> points, bool closed) {
    if (points.isEmpty) return;
    moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      lineTo(points[i].dx, points[i].dy);
    }
    if (closed) close();
  }
}

class FxInk {
  Color color = const Color(0xffffffff);
  double strokeWidth = 0;
  FxGradient? shader;
}

class FxGradient {
  FxGradient.radial(this.from, this.radius, this.colors, this.stops)
    : to = null;
  FxGradient.linear(this.from, this.to, this.colors, this.stops) : radius = 0;
  final Offset from;
  final Offset? to;
  final double radius;
  final List<Color> colors;
  final List<double> stops;
}

final class _NativePath extends FxPath {
  final Path value = Path();
  @override
  void moveTo(double x, double y) => value.moveTo(x, y);
  @override
  void lineTo(double x, double y) => value.lineTo(x, y);
  @override
  void quadraticBezierTo(double cx, double cy, double x, double y) =>
      value.quadraticBezierTo(cx, cy, x, y);
  @override
  void close() => value.close();
  @override
  void addPolygon(List<Offset> points, bool closed) =>
      value.addPolygon(points, closed);
}

final class FlutterFx implements FxSurface {
  FlutterFx(this.canvas);
  final Canvas canvas;
  final _brush = Paint()..strokeCap = StrokeCap.round;

  Paint paint(FxInk ink) {
    final g = ink.shader;
    return _brush
      ..color = ink.color
      ..style = ink.strokeWidth == 0 ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = ink.strokeWidth
      ..shader = g == null
          ? null
          : g.to != null
          ? ui.Gradient.linear(g.from, g.to!, g.colors, g.stops)
          : ui.Gradient.radial(g.from, g.radius, g.colors, g.stops);
  }

  @override
  FxPath path() => _NativePath();
  @override
  void save() => canvas.save();
  @override
  void restore() => canvas.restore();
  @override
  void translate(double x, double y) => canvas.translate(x, y);
  @override
  void rotate(double radians) => canvas.rotate(radians);
  @override
  void scale(double x, [double? y]) => canvas.scale(x, y);
  @override
  void clipRect(Rect rect) => canvas.clipRect(rect);
  @override
  void drawLine(Offset a, Offset b, FxInk ink) =>
      canvas.drawLine(a, b, paint(ink));
  @override
  void drawCircle(Offset center, double r, FxInk ink) =>
      canvas.drawCircle(center, r, paint(ink));
  @override
  void drawRect(Rect rect, FxInk ink) => canvas.drawRect(rect, paint(ink));
  @override
  void drawRRect(RRect rect, FxInk ink) => canvas.drawRRect(rect, paint(ink));
  @override
  void drawOval(Rect rect, FxInk ink) => canvas.drawOval(rect, paint(ink));
  @override
  void drawArc(Rect rect, double start, double sweep, bool wedge, FxInk ink) =>
      canvas.drawArc(rect, start, sweep, wedge, paint(ink));
  @override
  void drawPath(FxPath path, FxInk ink) =>
      canvas.drawPath((path as _NativePath).value, paint(ink));
}
