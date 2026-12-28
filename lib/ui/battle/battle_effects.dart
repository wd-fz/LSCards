import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../state/battle_cue.dart';
import '../../state/card_effect.dart';
import '../style.dart';

part 'card_motifs.dart';
part 'headquarters_fall.dart';

const _ivory = Color(0xfffff5c4);
const _ember = Color(0xffff8029);
const _smoke = Color(0xff352d29);

double _phase(double t, double start, double end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0);

/// The painter and card transforms share the same clock and lane geometry.
/// No particles, tickers or random state survive a skip or replay seek.
class BattleEffects extends CustomPainter {
  BattleEffects({
    required this.cue,
    this.style,
    this.affected = const [],
    required this.clock,
    required this.origin,
    required this.destination,
    required this.target,
    required this.front,
    required this.height,
  }) : super(repaint: clock);

  final BattleCue cue;
  final CardEffect? style;
  final List<Offset> affected;
  final Animation<double> clock;
  final Rect? origin, destination, target;
  final Rect front;
  final double height;

  Offset recoil(double t) {
    if (origin == null || target == null || cue.air) return Offset.zero;
    final delta = target!.center - origin!.center;
    final direction = delta / math.max(delta.distance, 1);
    final impulse = math.sin(math.pi * _phase(t, .09, .6));
    final distance = switch (cue.kind) {
      CardKind.artillery || CardKind.tank => -impulse * .1,
      _ => math.sin(math.pi * t) * .145,
    };
    return direction * (distance * height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    if (size.isEmpty) return;
    if (cue.finale && target != null) {
      final camera = _camera(size, target!.center, t);
      Offset project(Offset p) => p * camera.scale + camera.offset;
      final hq = Rect.fromCenter(
        center: project(target!.center),
        width: target!.width * camera.scale,
        height: target!.height * camera.scale,
      );
      final unit = height.clamp(32, 152) * camera.scale / 100;
      _Frame(canvas, unit, t).fall(
        size,
        hq,
        origin == null ? null : project(origin!.center),
        cue,
        style,
      );
      return;
    }
    if (t <= 0 || t >= 1) return;
    final frame = _Frame(canvas, height.clamp(46, 152) / 100, t);
    final e = cue.event;
    final start = origin?.center, end = target?.center;
    final dest = destination?.center;
    final color = e.side == null
        ? Tone.gold
        : e.side == cue.viewer
        ? Tone.mint
        : Tone.red;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    switch (e.type) {
      case EventType.attack || EventType.retaliate:
        if (start != null && end != null) {
          final a = start + recoil(t);
          if (style == null || !frame.namedWeapon(style!, a, end, cue.kind)) {
            frame.fire(cue, a, end, size);
          }
        }
      case EventType.damage:
        if (end != null) {
          if (cue.blocked) {
            frame.shield(end, hit: true);
          } else {
            frame.burst(
              end,
              t,
              cue.headquarters ? 1.34 : .85 + .06 * (e.value ?? 1).clamp(0, 5),
            );
          }
        }
      case EventType.death:
        if (start != null) frame.burst(start, t, 1.22, debris: true);
      case EventType.advance || EventType.retreat || EventType.control:
        if (start != null && dest != null) frame.move(start, dest, color);
      case EventType.capture:
        frame.sweep(front, color);
      case EventType.deploy:
        if (destination != null) frame.land(destination!, color);
      case EventType.recall || EventType.unmask:
        final p = e.type == EventType.recall ? end : start;
        if (p != null) {
          frame.ring(
            p,
            (e.type == EventType.recall ? 1 - t : t) * 64,
            Tone.gold,
            3,
            frame.envelope,
          );
        }
      case EventType.immunity:
        if (end != null) frame.shield(end, broken: e.value == 0);
      case EventType.promote ||
          EventType.heal ||
          EventType.buff ||
          EventType.link:
        if (end != null) {
          if (e.type == EventType.link && start != null) {
            frame.connect(start, end, cue.negative);
          }
          frame.lift(
            end,
            healing: e.type == EventType.heal,
            negative: cue.negative,
          );
        }
      case EventType.suppress || EventType.pin:
        if (end != null) {
          frame.mark(
            end,
            suppress: e.type == EventType.suppress,
            release: e.value == 0,
          );
        }
      case EventType.trait:
        if (end != null) {
          if (e.code == Trait.guard.name || e.code == Trait.armor.name) {
            frame.shield(end);
          } else if (e.code == Trait.smoke.name) {
            frame.cloud(end, Tone.paper);
          } else {
            frame.lift(end, healing: false, negative: false);
          }
        }
      case EventType.order || EventType.reveal:
        if (style == null) frame.signal(size.center(Offset.zero), color);
      case EventType.intel ||
          EventType.capacity ||
          EventType.credits ||
          EventType.cancel ||
          EventType.morale:
        frame.signal(
          size.center(Offset.zero),
          e.type == EventType.cancel ||
                  e.type == EventType.capacity && cue.negative
              ? Tone.red
              : Tone.gold,
        );
      default:
        break;
    }
    if (style case final effect?) {
      frame.cast(effect, cue, size, start, dest, end, affected);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BattleEffects old) =>
      old.cue != cue ||
      old.style != style ||
      old.affected != affected ||
      old.clock != clock ||
      old.origin != origin ||
      old.destination != destination ||
      old.target != target ||
      old.front != front ||
      old.height != height;
}

class _Frame {
  _Frame(this.canvas, this.u, this.t);
  final Canvas canvas;
  final double u, t;
  final _brush = Paint();
  double get envelope => math.sin(math.pi * t);

  Paint ink(Color color, [double alpha = 1, double width = 0]) {
    return _brush
      ..shader = null
      ..color = color.withValues(alpha: alpha.clamp(0, 1))
      ..style = width == 0 ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width * u;
  }

  void line(Offset a, Offset b, Color c, double w, [double alpha = 1]) =>
      canvas.drawLine(a, b, ink(c, alpha, w));

  void ring(Offset p, double r, Color c, double w, double alpha) =>
      canvas.drawCircle(p, r * u, ink(c, alpha, w));

  void haze(Offset p, double r, Color c, double a) {
    if (r <= 0 || a <= 0) return;
    final radius = r * u;
    final fill = ink(c)
      ..shader = ui.Gradient.radial(
        p,
        radius,
        [
          c.withValues(alpha: a),
          c.withValues(alpha: a * .56),
          c.withValues(alpha: 0),
        ],
        const [0, .48, 1],
      );
    canvas.drawCircle(p, radius, fill);
  }

  void flash(Offset p, double radius, double power) {
    if (power <= 0) return;
    haze(p, radius * 1.9, _ember, .76 * power);
    final star = Path();
    for (var i = 0; i < 16; i++) {
      final v =
          p +
          Offset.fromDirection(
            i * math.pi / 8 + .17,
            radius *
                u *
                (i.isOdd
                    ? .25
                    : i % 4 == 0
                    ? 1.2
                    : .69),
          );
      if (i == 0) {
        star.moveTo(v.dx, v.dy);
      } else {
        star.lineTo(v.dx, v.dy);
      }
    }
    canvas.drawPath(star..close(), ink(_ivory, power));
    ring(p, radius * .19, Colors.white, 0, power);
  }

  void burst(
    Offset p,
    double age,
    double strength, {
    bool debris = false,
    double? orientation,
  }) {
    if (age <= 0 || age >= 1) return;
    final k = 1 - age;
    final spread = 1 - k * k;
    final radius = strength * spread;
    final seed = orientation ?? (p.dx * 3 + p.dy).remainder(13);
    ring(p, 65 * radius, Tone.gold, 2.6, k * k);
    ring(p, 52 * radius, _ivory, 1, k);
    for (var i = 0; i < 8; i++) {
      final dir = seed + i * 2.4;
      final center =
          p +
          Offset.fromDirection(dir, (20 + i % 3 * 8) * radius * u) -
          Offset(0, age * age * 25 * u);
      haze(
        center,
        (16 + age * 19) * strength,
        i.isOdd ? _smoke : const Color(0xff92836d),
        .77 * k,
      );
    }
    haze(p, 47 * strength, _ember, .84 * k);
    for (var i = 0; i < (debris ? 23 : 14); i++) {
      final ray = Offset.fromDirection(
        seed + i * 2.4,
        (38 + (i * 19) % 54) * u * strength,
      );
      final tip =
          p + ray * spread + Offset(0, age * age * u * (debris ? 52 : 23));
      if (debris && i % 3 == 0) {
        canvas.save();
        canvas.translate(tip.dx, tip.dy);
        canvas.rotate(i + age * 6);
        canvas.drawRect(
          Rect.fromLTRB(-4 * u, -2 * u, 4 * u, 2 * u),
          ink(_smoke, k),
        );
        line(Offset(-4 * u, -2 * u), Offset(4 * u, -2 * u), _ember, 1, k);
        canvas.restore();
      } else {
        line(
          tip - ray * (.24 * k),
          tip,
          i % 3 == 0 ? _ivory : _ember,
          1.2 + i % 3,
          k,
        );
      }
    }
    flash(p, strength * (17 + 24 * spread), 1 - _phase(age, .12, .58));
  }

  void streak(Offset tail, Offset head, double w, double alpha) {
    line(tail, head, _ember, w * 3, .28 * alpha);
    line(tail, head, Tone.gold, w * 1.55, .87 * alpha);
    line(Offset.lerp(tail, head, .35)!, head, _ivory, w, alpha);
    ring(head, w * 1.12, Colors.white, 0, alpha);
  }

  void fire(BattleCue cue, Offset a, Offset b, Size size) {
    final delta = b - a;
    if (delta.distance < 1) return;
    final dir = delta / delta.distance;
    final normal = Offset(-dir.dy, dir.dx);
    if (cue.air) {
      fly(a, b, dir, normal, cue.kind == CardKind.bomber);
      return;
    }
    final muzzle = a + dir * math.min(27 * u, delta.distance * .17);
    if (cue.kind == CardKind.artillery) {
      // Bend toward the inside of the play area even along a vertical lane.
      final mid = (muzzle + b) / 2;
      final bend = (size.center(Offset.zero) - mid);
      final sign = bend.dx * normal.dx + bend.dy * normal.dy >= 0 ? 1.0 : -1.0;
      final apex =
          mid + normal * (sign * math.min(142 * u, delta.distance * .59));
      Offset arc(double v) => Offset.lerp(
        Offset.lerp(muzzle, apex, v)!,
        Offset.lerp(apex, b, v)!,
        v,
      )!;
      final v = _phase(t, .13, .82);
      final head = arc(v);
      final fade = 1 - _phase(t, .78, .99);
      final smoke = Path()..moveTo(muzzle.dx, muzzle.dy);
      for (var i = 1; i <= 24; i++) {
        final q = arc(v * i / 24);
        smoke.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(smoke, ink(Tone.deep, .58 * fade, 4));
      canvas.drawPath(smoke, ink(_ivory, .7 * fade, 1.5));
      for (var i = 0; i < 21; i++) {
        final x = i / 21;
        if (x > v) break;
        final age = v - x;
        final center = arc(x) - Offset(0, age * 12 * u);
        ring(center, 2.5 + age * 7, Tone.paper, 0, .6 * (1 - age) * fade);
      }
      line(arc(math.max(0, v - .14)), head, _ember, 8, .45 * fade);
      streak(arc(math.max(0, v - .09)), head, 3.5, fade);
      ring(head, 5, Tone.deep, 0, fade);
      ring(head, 5, Tone.gold, 1.6, fade);
      flash(muzzle, 25, math.sin(math.pi * _phase(t, .05, .38)));
      final radius = 13 + 27 * (1 - v);
      ring(b, radius, Tone.red, 1.5, envelope);
      for (var i = 0; i < 4; i++) {
        final ray = Offset.fromDirection(i * math.pi / 2, u);
        line(
          b + ray * (radius - 5),
          b + ray * (radius + 6),
          _ivory,
          1.5,
          envelope,
        );
      }
      burst(b, _phase(t, .78, 1), .85);
    } else if (cue.kind == CardKind.tank) {
      final v = _phase(t, .16, .64);
      final head = Offset.lerp(muzzle, b, v)!;
      flash(muzzle, 31, math.sin(math.pi * _phase(t, .06, .42)));
      haze(muzzle - Offset(0, t * 24 * u), 29, Tone.paper, .36 * envelope);
      if (v > 0) {
        line(muzzle, head, Tone.gold, 2, .46 * envelope);
        streak(
          Offset.lerp(muzzle, b, math.max(0, v - .45))!,
          head,
          5,
          1 - _phase(t, .62, .8),
        );
        haze(head, 24, Tone.gold, .72 * envelope);
      }
      burst(b, _phase(t, .61, 1), .96);
    } else {
      for (var i = 0; i < 3; i++) {
        final age = _phase(t, .055 + .19 * i, .60 + .19 * i);
        if (age == 0 || age == 1) continue;
        final start = muzzle + normal * ((i - 1) * 4 * u);
        final end = b + normal * ((1 - i) * 10 * u);
        final v = _phase(age, 0, .76);
        flash(start, 14, 1 - _phase(age, .05, .6));
        streak(
          Offset.lerp(start, end, math.max(0, v - .31))!,
          Offset.lerp(start, end, v)!,
          2,
          1 - _phase(age, .7, .92),
        );
        flash(end, 13, math.sin(math.pi * _phase(age, .65, 1)));
      }
    }
  }

  void fly(Offset a, Offset b, Offset dir, Offset normal, bool bomber) {
    final speed = (b - a).distance;
    final position =
        a +
        dir * ((speed + 125 * u) * t - 32 * u) +
        normal * (math.sin(math.pi * t) * 22 * u);
    final opacity = math.min(_phase(t, 0, .17), 1 - _phase(t, .75, 1));
    for (final side in [-1, 1]) {
      final wing = position + normal * (side * (bomber ? 43 : 32) * u);
      line(wing - dir * 81 * u, wing, Tone.paper, 2, .41 * opacity);
      line(wing - dir * 58 * u, wing, Tone.paper, 4, .19 * opacity);
      final point = b + normal * (side * 12 * u);
      if (bomber) {
        final drop = _phase(t, side < 0 ? .27 : .38, side < 0 ? .77 : .89);
        if (drop > 0 && drop < 1) {
          final release =
              a + dir * (speed * .28) + normal * ((side * 17 + 19) * u);
          final bomb = Offset.lerp(release, point, drop * drop)!;
          haze(bomb, 12, Tone.gold, .6);
          line(bomb - dir * 15 * u, bomb, _smoke, 6);
          line(bomb - dir * 16 * u, bomb - dir * 11 * u, Tone.gold, 5);
          ring(bomb, 2, _ivory, 0, .95);
        }
      } else {
        for (var i = 0; i < 3; i++) {
          final v = _phase(t, .16 + i * .124, .46 + i * .124);
          if (v == 0 || v == 1) continue;
          final gun = position + normal * side.toDouble() * u * 14;
          streak(
            Offset.lerp(gun, point, math.max(0, v - .36))!,
            Offset.lerp(gun, point, v)!,
            1.6,
            1,
          );
          flash(gun, 9, 1 - v);
          flash(point, 11, v);
        }
      }
      burst(
        point,
        _phase(t, (bomber ? .73 : .5) + (side > 0 ? .12 : 0), 1),
        bomber ? .85 : .56,
      );
    }
    final bank = math.sin(t * math.pi * 2) * .18;
    // Top-down silhouettes, with propeller discs and a displaced ground shadow.
    for (final shadow in [true, false]) {
      final center = shadow ? position + Offset(10, 16) * u : position;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(dir.direction + math.pi / 2 + bank);
      canvas.scale(u * (bomber ? 1.1 : .94) * (1 - bank.abs()), u);
      _airframe(bomber, shadow, opacity);
      canvas.restore();
    }
  }

  void _airframe(bool bomber, bool shadow, double opacity) {
    final body = shadow ? Colors.black : const Color(0xff768d88);
    final a = opacity * (shadow ? .43 : 1);
    final span = bomber ? 49.0 : 38.0;
    final length = bomber ? 40.0 : 34.0;
    for (final side in [1.0, -1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      final shape = Path()
        ..moveTo(0, -length)
        ..quadraticBezierTo(6, -length, 6, -13)
        ..lineTo(span - 4, -8)
        ..lineTo(span, -5)
        ..lineTo(span, bomber ? 6 : 2)
        ..lineTo(5, 9)
        ..lineTo(3, length - 12)
        ..lineTo(15, length - 8)
        ..lineTo(15, length - 2)
        ..lineTo(2, length - 1)
        ..lineTo(0, length)
        ..close();
      canvas.drawPath(shape, ink(body, a));
      if (!shadow) {
        canvas.drawPath(shape, ink(Tone.paper, a, 1));
        canvas.drawPath(
          Path()
            ..moveTo(span - 11, -8)
            ..lineTo(span - 6, -8)
            ..lineTo(span - 6, 4)
            ..lineTo(span - 11, 5)
            ..close(),
          ink(Tone.gold, a),
        );
        canvas.drawLine(
          Offset(6, 3),
          Offset(span - 12, 0),
          ink(Tone.deep, a, 1),
        );
        if (bomber) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(14, -20, 8, 33),
              const Radius.circular(4),
            ),
            ink(Tone.panel, a),
          );
          canvas.drawOval(
            Rect.fromCenter(
              center: const Offset(18, -20),
              width: 18 + 8 * math.sin(t * 82),
              height: 4,
            ),
            ink(_ivory, .68 * a),
          );
        }
      }
      canvas.restore();
    }
    if (shadow) return;
    canvas.drawOval(Rect.fromLTWH(-4, -length + 9, 8, 18), ink(Tone.deep, a));
    canvas.drawOval(Rect.fromLTWH(-2, -length + 11, 3, 9), ink(Tone.cyan, a));
    canvas.drawLine(
      const Offset(0, 7),
      Offset(0, length - 2),
      ink(Tone.panel, a, 2),
    );
    if (!bomber) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, -length),
          width: 23 + 8 * math.sin(t * 82),
          height: 4,
        ),
        ink(_ivory, .67 * a),
      );
    }
  }

  void shield(Offset p, {bool hit = false, bool broken = false}) {
    final r = (37 + 14 * t) * u;
    final color = broken ? Tone.red : Tone.cyan;
    final hex = Path()
      ..addPolygon([
        for (var i = 0; i < 6; i++)
          p + Offset.fromDirection(i * math.pi / 3 - math.pi / 2, r),
      ], true);
    canvas.drawPath(hex, ink(color, .22 * envelope));
    canvas.drawPath(hex, ink(color, envelope, 2.6));
    haze(p, 49, color, .4 * envelope);
    ring(p, r / u * .72, _ivory, 1, envelope);
    if (hit || broken) {
      for (var i = 0; i < 9; i++) {
        final d = Offset.fromDirection(i * 2.4, u * (26 + t * 47));
        line(p + d * .77, p + d, _ivory, 1.5, envelope);
      }
      flash(p, 21, 1 - _phase(t, .08, .5));
      if (hit) {
        streak(
          p + Offset(50, -45) * u * t,
          p + Offset(96, -86) * u * t,
          2,
          envelope,
        );
      }
    }
  }

  void mark(Offset p, {required bool suppress, required bool release}) {
    final v = release ? 1 - t : t;
    final r = 25 + 31 * (1 - v) * (1 - v);
    final c = suppress ? Tone.red : Tone.gold;
    ring(p, r, c, 2, envelope);
    for (var i = 0; i < 4; i++) {
      final vec = Offset.fromDirection(
        i * math.pi / 2 + (suppress ? math.pi / 4 : 0),
        u,
      );
      line(p + vec * (r - 7), p + vec * (r + 12), c, 3, envelope);
    }
    if (suppress) {
      final delta = Offset(-28, 30) * u;
      line(
        p - delta,
        p + delta * (2 * _phase(t, 0, .5) - 1),
        Tone.deep,
        9,
        envelope,
      );
      line(
        p - delta,
        p + delta * (2 * _phase(t, 0, .5) - 1),
        Tone.red,
        4,
        envelope,
      );
    }
  }

  void lift(Offset p, {required bool healing, required bool negative}) {
    final color = negative ? Tone.red : Tone.mint;
    final sign = negative ? 1.0 : -1.0;
    final sweep = p + Offset(0, sign * (t - .5) * 80 * u);
    haze(sweep, 57, color, .44 * envelope);
    line(
      sweep - Offset(40 * u, 0),
      sweep + Offset(40 * u, 0),
      color,
      1.5,
      envelope,
    );
    for (var i = 0; i < 6; i++) {
      final age = (t + i * .343) % 1;
      final alpha = math.sin(math.pi * age) * envelope;
      final v =
          p +
          Offset(
                (i.isEven ? -1 : 1) * (22 + i % 3 * 13.0),
                sign * (age * 80 - 30),
              ) *
              u;
      if (healing) {
        line(v - Offset(5 * u, 0), v + Offset(5 * u, 0), color, 2.5, alpha);
        line(v - Offset(0, 5 * u), v + Offset(0, 5 * u), color, 2.5, alpha);
      } else {
        line(v - Offset(7, sign * 6) * u, v, color, 3, alpha);
        line(v + Offset(7, -sign * 6) * u, v, color, 3, alpha);
      }
    }
  }

  void connect(Offset a, Offset b, bool negative) {
    final color = negative ? Tone.red : Tone.cyan;
    line(a, b, color, 2, .85 * envelope);
    for (var i = 0; i < 3; i++) {
      final p = Offset.lerp(a, b, (t + i / 3) % 1)!;
      haze(p, 13, color, envelope);
      ring(p, 3, _ivory, 0, envelope);
    }
  }

  void land(Rect rect, Color color) {
    final v = _phase(t, .24, 1);
    ring(rect.center, 68 * v, Tone.gold, 2.5, math.sin(v * math.pi));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.inflate((1 - t) * 19 * u),
        const Radius.circular(6),
      ),
      ink(color, envelope, 2),
    );
    for (var i = 0; i < 8; i++) {
      final p =
          rect.bottomCenter +
          Offset((i - 3.5) * 16 * u * v, -(1 + i % 3) * v * 6 * u);
      haze(p, 18 * v, Tone.gold, .48 * math.sin(v * math.pi));
    }
  }

  void move(Offset a, Offset b, Color color) {
    final delta = b - a;
    if (delta.distance < 1) return;
    final d = delta / delta.distance;
    final normal = Offset(-d.dy, d.dx);
    for (final side in [-1.0, 1.0]) {
      final s = normal * (19 * u * side);
      line(a + s, b + s, color, 2, .44 * envelope);
    }
    for (var i = 1; i < 5; i++) {
      final p = a + delta * ((i + t) * .18);
      for (final side in [-1.0, 1.0]) {
        line(p, p - d * 7 * u + normal * (side * 9 * u), color, 2.6, envelope);
      }
    }
  }

  void sweep(Rect front, Color color) {
    final area = Rect.fromCenter(
      center: front.center,
      width: front.width * (1 - (1 - t) * (1 - t)),
      height: front.height - 2,
    );
    canvas.drawRect(area, ink(color, .13 * envelope));
    line(area.topLeft, area.topRight, color, 2.4, envelope);
    line(area.bottomLeft, area.bottomRight, color, 2.4, envelope);
    for (final p in [area.centerLeft, area.centerRight]) {
      haze(p, 44, color, .62 * envelope);
      line(
        Offset(p.dx, area.top),
        Offset(p.dx, area.bottom),
        color,
        2,
        envelope,
      );
    }
  }

  void signal(Offset center, Color color) {
    for (final side in [-1.0, 1.0]) {
      final d = Offset(side * u, 0);
      for (final row in [-1.0, 1.0]) {
        final start = center + Offset(0, row * 6 * u);
        line(start + d * 45, start + d * (82 + 95 * t), color, 1.25, envelope);
      }
      flash(center + d * (98 + 95 * t), 8, envelope);
    }
  }
}
