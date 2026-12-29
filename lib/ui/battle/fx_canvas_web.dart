import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:ui';

import 'package:web/web.dart' as web;

import 'fx_surface.dart';

/// CSS alpha is straight, as are the color components exposed by Flutter.
String css(Color color) {
  final rgba = color.toARGB32();
  return 'rgba(${rgba >> 16 & 255},${rgba >> 8 & 255},${rgba & 255},${color.a})';
}

class _Trace extends FxPath {
  final path = web.Path2D();
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void quadraticBezierTo(double cx, double cy, double x, double y) =>
      path.quadraticCurveTo(cx, cy, x, y);
  @override
  void close() => path.closePath();
}

final class BrowserFx implements FxSurface {
  BrowserFx(this.ctx) {
    ctx.lineCap = 'round';
  }
  final web.CanvasRenderingContext2D ctx;
  @override
  FxPath path() => _Trace();
  @override
  void save() => ctx.save();
  @override
  void restore() => ctx.restore();
  @override
  void translate(double x, double y) => ctx.translate(x, y);
  @override
  void rotate(double radians) => ctx.rotate(radians);
  @override
  void scale(double x, [double? y]) => ctx.scale(x, y ?? x);
  @override
  void clipRect(Rect rect) {
    ctx
      ..beginPath()
      ..rect(rect.left, rect.top, rect.width, rect.height)
      ..clip();
  }

  JSAny _style(FxInk ink) {
    final g = ink.shader;
    if (g == null) return css(ink.color).toJS;
    final a = g.from;
    final b = g.to;
    final gradient = b == null
        ? ctx.createRadialGradient(a.dx, a.dy, 0, a.dx, a.dy, g.radius)
        : ctx.createLinearGradient(a.dx, a.dy, b.dx, b.dy);
    for (final (index, stop) in g.stops.indexed) {
      gradient.addColorStop(stop, css(g.colors[index]));
    }
    return gradient;
  }

  void _draw(FxInk ink, [web.Path2D? shape]) {
    if (ink.strokeWidth > 0) {
      ctx
        ..strokeStyle = _style(ink)
        ..lineWidth = ink.strokeWidth;
      if (shape == null) {
        ctx.stroke();
      } else {
        ctx.stroke(shape);
      }
    } else {
      ctx.fillStyle = _style(ink);
      if (shape == null) {
        ctx.fill();
      } else {
        ctx.fill(shape);
      }
    }
  }

  @override
  void drawLine(Offset a, Offset b, FxInk ink) {
    ctx
      ..beginPath()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    _draw(ink);
  }

  @override
  void drawCircle(Offset center, double r, FxInk ink) {
    if (r <= 0) return;
    ctx
      ..beginPath()
      ..arc(center.dx, center.dy, r, 0, math.pi * 2);
    _draw(ink);
  }

  @override
  void drawRect(Rect rect, FxInk ink) {
    ctx
      ..beginPath()
      ..rect(rect.left, rect.top, rect.width, rect.height);
    _draw(ink);
  }

  @override
  void drawRRect(RRect rect, FxInk ink) {
    ctx
      ..beginPath()
      ..roundRect(
        rect.left,
        rect.top,
        rect.width,
        rect.height,
        rect.tlRadiusX.toJS,
      );
    _draw(ink);
  }

  @override
  void drawOval(Rect rect, FxInk ink) =>
      drawArc(rect, 0, math.pi * 2, false, ink);
  @override
  void drawArc(Rect rect, double start, double sweep, bool wedge, FxInk ink) {
    if (rect.isEmpty) return;
    ctx.beginPath();
    if (wedge) ctx.moveTo(rect.center.dx, rect.center.dy);
    ctx.ellipse(
      rect.center.dx,
      rect.center.dy,
      rect.width / 2,
      rect.height / 2,
      0,
      start,
      start + sweep,
      sweep < 0,
    );
    if (wedge) ctx.closePath();
    _draw(ink);
  }

  @override
  void drawPath(FxPath path, FxInk ink) => _draw(ink, (path as _Trace).path);
}
