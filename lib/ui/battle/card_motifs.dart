part of 'battle_effects.dart';

// Everything here runs on the existing event clock. Locations come from the
// board for both perspectives, including units removed by this action.
extension _CardMotifs on _Frame {
  Color _color(Motif m) => switch (m) {
    Motif.frost ||
    Motif.lightning ||
    Motif.flood ||
    Motif.torpedo => const Color(0xff85e1ff),
    Motif.repair || Motif.radar || Motif.supply || Motif.reinforce => Tone.mint,
    Motif.smoke || Motif.gale => Tone.paper,
    Motif.bombard ||
    Motif.rockets ||
    Motif.fire ||
    Motif.sunset ||
    Motif.mines ||
    Motif.flak => _ember,
    Motif.intercept => Tone.red,
    Motif.plan || Motif.fortify => Tone.cyan,
    _ => Tone.gold,
  };

  void cast(
    CardEffect art,
    BattleCue cue,
    Size size,
    Offset? source,
    Offset? dest,
    Offset? target,
    List<Offset> affected,
  ) {
    final e = cue.event;
    final counter = e.type == EventType.reveal;
    final spell = counter || e.type == EventType.order;
    final mine = cue.viewer == e.side;
    final point = dest ?? source;
    final color = _color(art.motif);
    if (!spell) {
      if (point == null || e.type == EventType.attack || cue.returning) return;
      if (e.type == EventType.deploy) {
        _arrive(point, cue.card!.kind, mine, color);
      }
      if (art.area) _field(size, color, mine, art);
      if (e.type == EventType.deploy && art.motif != Motif.weapon) {
        _emblem(art, point, color, mine);
      }
      for (final p in affected) {
        if (p != point) _lock(p, color);
      }
      return;
    }
    // The first part cues the order behind the readable face. The strike
    // peaks after it has cleared the centre, without extending the turn.
    final center = size.center(Offset.zero);
    final edge = Offset(center.dx, mine ? size.height : 0);
    final resumed = e.code == 'resume';
    if (!resumed && t < .68) {
      final intro = _Frame(canvas, u, t / .68);
      if (counter) {
        intro._clamp(center, Tone.gold, size.shortestSide * .47);
      } else {
        intro.signal(center, color);
      }
    }
    if ((!resumed && t <= .51) || cue.interrupted) return;
    final fx = resumed ? this : _Frame(canvas, u, _phase(t, .51, 1));
    final points = <Offset>{
      if (counter && source != null) source,
      if (!counter && target != null) target,
      ...affected,
    };
    final focus = points.firstOrNull ?? center;
    if (art.area) {
      fx._field(size, color, mine, art);
    } else if (counter) {
      fx._clamp(focus, Tone.gold, 70 * u);
      if (source != null && target != null) {
        final stop = Offset.lerp(source, target, .38)!;
        fx.line(source, stop, Tone.red, 3, fx.envelope);
        fx.line(stop, target, Tone.gold, 1, fx.envelope * .55);
        fx.shield(stop, hit: true);
      }
    } else if (points.isNotEmpty && art.motif != Motif.sunset) {
      fx._route(edge, focus, color);
    }
    if (counter && art.area) fx._clamp(focus, Tone.gold, 76 * u);
    if (art.motif == Motif.sunset) {
      fx._sunset(size, focus);
      return;
    }
    if (points.isEmpty) {
      fx._emblem(art, center, color, mine);
    } else {
      for (final p in points) {
        fx._lock(p, color);
        fx._emblem(art, p, color, mine);
      }
    }
  }

  void _route(Offset a, Offset b, Color color) {
    final v = _phase(t, 0, .56);
    final tail = Offset.lerp(a, b, math.max(0, v - .4))!;
    final head = Offset.lerp(a, b, v)!;
    final alpha = 1 - _phase(t, .52, .72);
    line(tail, head, color, 11, .19 * alpha);
    line(tail, head, color, 4, .86 * alpha);
    line(tail, head, _ivory, 1.6, alpha);
    haze(head, 24, color, .86 * alpha);
  }

  void _lock(Offset p, Color color) {
    final r = (41 + 17 * math.pow(1 - t, 3)) * u;
    for (var i = 0; i < 4; i++) {
      final start = i * math.pi / 2 + .16 - .8 * (1 - t);
      canvas.drawArc(
        Rect.fromCircle(center: p, radius: r),
        start,
        1.08,
        false,
        ink(color, envelope, 2.6),
      );
      final d = Offset.fromDirection(start + 0.54, u);
      line(p + d * (r / u - 4), p + d * (r / u + 6), _ivory, 1.6, envelope);
    }
  }

  // Angular jaws are specific to revealed counters, even when the card
  // has the same name or effect as a normal order.
  void _clamp(Offset p, Color color, double width) {
    final radius = width * (.55 + .8 * math.pow(1 - t, 3));
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final v = p + Offset(side * (radius + i * 10 * u), 0);
        for (final y in [-1.0, 1.0]) {
          final q = v + Offset(side * width * .23, y * width * .34);
          line(v, q, Tone.deep, 7, envelope);
          line(v, q, i == 0 ? _ivory : color, 3.8, envelope * (1 - i * .24));
        }
      }
    }
  }

  void _arrive(Offset p, CardKind kind, bool mine, Color color) {
    final d = mine ? 1.0 : -1.0;
    switch (kind) {
      case CardKind.tank:
        for (final x in [-34.0, 34.0]) {
          for (var i = 0; i < 9; i++) {
            final mark = p + Offset(x, (i * 10 + 20 - 26 * t) * d) * u;
            line(
              mark - Offset(7 * u, 0),
              mark + Offset(7 * u, 0),
              color,
              4,
              envelope * (1 - i / 10),
            );
          }
        }
      case CardKind.artillery:
        _lock(p, color);
        ring(p, 54 - 30 * t, color, 1.6, envelope);
      case CardKind.fighter || CardKind.bomber:
        _plane(
          p + Offset(0, (.6 - t) * 182 * u * d),
          mine,
          kind == CardKind.bomber,
          .78,
        );
      case CardKind.infantry:
        for (final side in [-1.0, 1.0]) {
          final q = p + Offset(side * (44 + 32 * (1 - t)), 0) * u;
          line(
            q - Offset(0, 29 * u),
            q + Offset(0, 29 * u),
            color,
            3,
            envelope,
          );
          for (final y in [-1.0, 1.0]) {
            final v = q + Offset(0, 29 * u * y);
            line(v, v - Offset(12 * u * side, 0), color, 3, envelope);
          }
        }
      default:
        break;
    }
  }

  void _plane(Offset p, bool mine, bool bomber, double scale) {
    final back = mine ? 1.0 : -1.0;
    final w = (bomber ? 41 : 32) * u * scale;
    for (final x in [-w, w]) {
      final trail = p + Offset(x, 0);
      line(
        trail,
        trail + Offset(0, back * 104 * u),
        Tone.paper,
        2,
        .6 * envelope,
      );
    }
    canvas.save();
    canvas.translate(p.dx, p.dy);
    if (!mine) canvas.rotate(math.pi);
    canvas.scale(scale * u);
    _airframe(bomber, false, envelope);
    canvas.restore();
  }

  // Directional, table-wide layer. Impacts are separate and never painted on
  // arbitrary units simply because they stand in the path of the sweep.
  void _field(Size size, Color color, bool mine, CardEffect art) {
    final w = size.width, h = size.height;
    final y = mine ? h * (1 - t) : h * t;
    final dy = h * .38;
    canvas.drawRect(
      Offset.zero & size,
      ink(color)
        ..shader = FxGradient.linear(
          Offset(0, y - dy),
          Offset(0, y + dy),
          [
            color.withValues(alpha: 0),
            color.withValues(alpha: .27 * envelope),
            color.withValues(alpha: 0),
          ],
          const [0, .5, 1],
        ),
    );
    for (var i = 0; i < 3; i++) {
      final sweep = canvas.path();
      for (var j = 0; j <= 48; j++) {
        final x = w * j / 48;
        final wave = art.motif == Motif.flood
            ? math.sin(16 * x / w + 9 * t + i) * 14
            : 0;
        final top =
            y +
            (12 * i + wave) * u +
            math.sin(math.pi * j / 48) * h * .065 * (mine ? -1 : 1);
        if (j == 0) {
          sweep.moveTo(x, top);
        } else {
          sweep.lineTo(x, top);
        }
      }
      canvas.drawPath(sweep, ink(color, .25 * envelope, 7));
      canvas.drawPath(
        sweep,
        ink(i == 0 ? _ivory : color, (1 - i * .23) * envelope, 1.65),
      );
    }
    final shelling = const {
      Motif.flak,
      Motif.fire,
      Motif.bombard,
      Motif.rockets,
      Motif.mines,
      Motif.sortie,
    }.contains(art.motif);
    for (var i = 0; i < 22; i++) {
      final age = (t + i * .347) % 1;
      final alpha = math.sin(math.pi * age) * envelope;
      final x = w * ((i * 37 + art.seed) % 101) / 101;
      if (shelling) {
        final a = Offset(x, art.motif == Motif.flak ? h : 0);
        final b = Offset(
          x + w * .09 * ((i % 3) - 1),
          h * (.1 + .8 * ((i * 47) % 23) / 23),
        );
        final v = _phase(age, 0, .7);
        streak(
          Offset.lerp(a, b, math.max(0, v - .21))!,
          Offset.lerp(a, b, v)!,
          1.8,
          alpha,
        );
        if (age > .7) flash(b, 9 + 6 * alpha, alpha);
      } else {
        final p = Offset(x, h * (mine ? 1 - age : age));
        final ray = Offset(0, (mine ? 1 : -1) * u * 24);
        line(p, p + ray, color, 1.5, alpha);
        ring(p, 2.2, _ivory, 0, alpha);
      }
    }
    if (art.motif == Motif.sortie) {
      for (final v in [-1.0, 0.0, 1.0]) {
        _plane(
          Offset(w * (.5 + .21 * v), y + v.abs() * 44 * u * (mine ? 1 : -1)),
          mine,
          v == 0,
          .88,
        );
      }
    }
  }

  void _sunset(Size size, Offset target) {
    final v = _phase(t, .05, .61);
    final p = Offset(target.dx, -46 * u + (target.dy + 46 * u) * v * v);
    final k = _phase(t, .56, 1);
    final r = 22 + v * 11;
    haze(p, 155, _ember, .84 * envelope);
    for (var i = 0; i < 9; i++) {
      final ray = p + Offset((i - 4) * 5 * u, 0);
      line(
        ray,
        ray - Offset(0, (40 + (i * 31 % 74)) * u),
        _ember,
        4,
        .55 * (1 - v),
      );
    }
    ring(p, r, _ember, 0, envelope);
    ring(p, r * .82, _ivory, 0, envelope);
    ring(p, r * 1.17, Tone.gold, 1.8, envelope);
    if (k > 0) {
      final rect = Rect.fromCenter(
        center: target,
        width: size.width * 2.1 * k,
        height: size.height * k,
      );
      canvas.drawOval(rect, ink(_ivory, 1 - k, 3));
      canvas.drawOval(rect, ink(_ember, .27 * (1 - k)));
      burst(target, k, 2.3, debris: true);
    }
  }
}

extension _CardMarks on _Frame {
  void _emblem(CardEffect art, Offset p, Color color, bool mine) {
    final seed = art.seed;
    final dir = mine ? 1.0 : -1.0;
    final phase = seed % 16 * math.pi / 8;
    haze(p, 75, color, .34 * envelope);
    switch (art.motif) {
      case Motif.blade:
        _slice(p);
      case Motif.lightning:
        _arc(p - Offset(28, 75) * u, p, seed);
      case Motif.weapon:
        break;
      case Motif.smoke:
        cloud(p, color);
      case Motif.fortify:
        shield(p);
      case Motif.repair:
        lift(p, healing: true, negative: false);
        for (final d in [Offset(0, 14 * u), Offset(14 * u, 0)]) {
          line(p - d, p + d, _ivory, 9, envelope);
          line(p - d, p + d, color, 5, envelope);
        }
      case Motif.supply:
        final c = p + Offset(0, (t - .68) * 98 * u);
        final canopy = Rect.fromCircle(
          center: c - Offset(0, 22 * u),
          radius: 25 * u,
        );
        canvas.drawArc(
          canopy,
          math.pi,
          math.pi,
          true,
          ink(Tone.paper, .92 * envelope),
        );
        for (final x in [-25.0, 0.0, 25.0]) {
          line(
            c + Offset(x, -22) * u,
            c + Offset(x * .32, 5) * u,
            Tone.paper,
            1.5,
            envelope,
          );
        }
        final box = Rect.fromCenter(
          center: c + Offset(0, 12 * u),
          width: 28 * u,
          height: 19 * u,
        );
        canvas.drawRect(box, ink(Tone.brass, envelope));
        canvas.drawRect(box, ink(_ivory, envelope, 2));
        for (final x in [-7.0, 7.0]) {
          line(
            c + Offset(x, 3) * u,
            c + Offset(x, 21) * u,
            Tone.deep,
            3,
            envelope,
          );
        }
      case Motif.flak || Motif.bombard || Motif.rockets || Motif.machineGun:
        final n = art.motif == Motif.flak ? 5 : 3;
        for (var i = 0; i < n; i++) {
          final a =
              p +
              Offset(
                    (i - (n - 1) / 2) * 42,
                    (art.motif == Motif.flak ? 111.0 : -111.0),
                  ) *
                  u;
          final b =
              p + Offset.fromDirection(phase + i * 2.4, (i == 0 ? 0 : 21) * u);
          final v = _phase(t, .055 * i, .54 + .064 * i);
          if (v < 1) {
            streak(
              Offset.lerp(a, b, math.max(0, v - .35))!,
              Offset.lerp(a, b, v)!,
              2.6,
              envelope,
            );
          } else {
            burst(b, _phase(t, .54 + .064 * i, 1), i == 0 ? .95 : .52);
          }
        }
      case Motif.mines:
        for (var i = 0; i < 8; i++) {
          final v = Offset.fromDirection(i * math.pi / 4 + phase, u);
          line(p + v * 12, p + v * (21 + 5 * t), Tone.gold, 3, envelope);
        }
        ring(p, 14, _smoke, 0, envelope);
        ring(p, 13, color, 2, envelope);
        ring(p, 5, Tone.red, 0, envelope);
        burst(p, _phase(t, .42, 1), 1.12, debris: true);
      case Motif.sortie:
        if (!art.area) {
          _plane(p + Offset(0, dir * (.58 - t) * 190 * u), mine, false, 1);
        }
      case Motif.searchlight:
        final a = p + Offset(64 * (t - .5), 105) * u;
        final cone = canvas.path()
          ..addPolygon([a, p - Offset(25 * u, 0), p + Offset(25 * u, 0)], true);
        canvas.drawPath(cone, ink(_ivory, .44 * envelope));
        ring(p, 25, _ivory, 0, .53 * envelope);
        ring(p, 26, Tone.gold, 2, envelope);
      case Motif.radar || Motif.marksman || Motif.plan:
        final plan = art.motif == Motif.plan;
        for (final r in [17.0, 33.0, 52.0]) {
          ring(p, r, color, 1.5, .82 * envelope);
        }
        for (var i = -2; i <= 2; i++) {
          if (!plan && i != 0) continue;
          for (final d in [Offset(0, 53 * u), Offset(53 * u, 0)]) {
            final q = p + Offset(-d.dy, d.dx) * i.toDouble() / 3;
            line(q - d, q + d, color, 1, .74 * envelope);
          }
        }
        if (art.motif == Motif.radar) {
          final angle = t * math.pi * 2 + phase;
          for (var i = 0; i < 8; i++) {
            canvas.drawArc(
              Rect.fromCircle(center: p, radius: 52 * u),
              angle - .16 * i,
              .17,
              true,
              ink(color, .06 * (8 - i) * envelope),
            );
          }
          line(p, p + Offset.fromDirection(angle, 52 * u), _ivory, 2, envelope);
        } else if (plan) {
          final points = [
            for (var i = -1; i <= 1; i++)
              p + Offset(i * 36.0, i == 0 ? 17 : -18) * u,
          ];
          for (final q in points) {
            ring(q, 3, _ivory, 0, envelope);
          }
          canvas.drawPath(
            canvas.path()..addPolygon(points, false),
            ink(_ivory, envelope, 2.5),
          );
        }
      case Motif.intercept:
        for (var i = 0; i < 27; i++) {
          final q = p + Offset((i - 13) * 4.0, 0) * u;
          final h = Offset(
            0,
            u * (3 + 24 * math.sin(i * 1.7 + t * 9 + phase).abs()) * envelope,
          );
          line(q - h, q + h, Tone.cyan, 2, envelope);
        }
        final d = Offset(31, -31) * u * _phase(t, .2, .55);
        line(p - d, p + d, Tone.deep, 9, envelope);
        line(p - d, p + d, Tone.red, 5, envelope);
        ring(p, 45, Tone.red, 2.6, envelope);
      case Motif.fire || Motif.sunset:
        for (var i = 0; i < 14; i++) {
          final v = (t + i * .34) % 1;
          final q =
              p +
              Offset(math.sin(i * 5 + phase) * 31 * (1 - v), 31 - 92 * v) * u;
          final f = envelope * math.sin(math.pi * v);
          haze(q, 23, _ember, .85 * f);
          ring(q, 6 * (1 - v), _ivory, 0, f);
        }
      case Motif.frost:
        for (var i = 0; i < 6; i++) {
          final d = Offset.fromDirection(
            i * math.pi / 3 + phase,
            u * (.64 + .5 * t),
          );
          final n = Offset(-d.dy, d.dx);
          line(p, p + d * 44, color, 3, envelope);
          for (final s in [-1.0, 1.0]) {
            line(p + d * 21, p + d * 32 + n * (s * 10), _ivory, 2, envelope);
          }
        }
      case Motif.flood || Motif.torpedo || Motif.gale:
        for (var i = 0; i < 4; i++) {
          canvas.drawArc(
            Rect.fromCenter(
              center: p,
              width: (68 + i * 12) * u,
              height: (32 + i * 12) * u,
            ),
            phase + t * 6 + i * 1.7,
            2.7,
            false,
            ink(color, envelope, 3.5 - i * .65),
          );
        }
      case Motif.rally || Motif.advance || Motif.reinforce:
        for (var i = 0; i < 3; i++) {
          final q = p + Offset(0, (i * 16 - 52 * t + 13) * u * dir);
          for (final side in [-1.0, 1.0]) {
            line(
              q,
              q + Offset(side * 25, dir * 13) * u,
              Tone.deep,
              8,
              envelope * .72,
            );
            line(
              q,
              q + Offset(side * 25, dir * 13) * u,
              i == 0 ? _ivory : color,
              4.5,
              envelope,
            );
          }
        }
    }
  }

  void cloud(Offset p, Color color) {
    for (var i = 0; i < 10; i++) {
      final q =
          p +
          Offset(
                math.sin(i * 5.4) * (22 + 39 * t),
                math.cos(i * 3.8) * 17 - 29 * t,
              ) *
              u;
      haze(q, 23 + t * 20, i.isOdd ? Tone.stroke : color, .72 * envelope);
    }
  }

  void _slice(Offset p) {
    for (final side in [-1.0, 1.0]) {
      final v = side < 0 ? _phase(t, 0, .74) : _phase(t, .24, 1);
      final a = math.sin(math.pi * v);
      if (a <= 0) continue;
      final shape = canvas.path();
      Offset at(double f, double width) =>
          p +
          Offset(
                side * (f - .5) * 146,
                (f - .5) * 125 - 21 * math.sin(math.pi * f) + width,
              ) *
              u;
      final start = math.max(0.0, v * 1.7 - .8);
      final end = math.min(1.0, v * 1.7);
      final mid = (start + end) * .5;
      shape.addPolygon([
        for (var i = 0; i <= 14; i++) at(start + (end - start) * i / 14, 0),
        for (var i = 14; i >= 0; i--)
          at(start + (end - start) * i / 14, 12 * math.sin(i * math.pi / 14)),
      ], true);
      haze(at(mid, 0), 46, _ember, .57 * a);
      canvas.drawPath(shape, ink(_ember, .74 * a, 5));
      canvas.drawPath(shape, ink(_ivory, a));
      flash(at(end, 0), 13, a);
    }
  }

  void _arc(Offset a, Offset b, int seed) {
    final normal = Offset.fromDirection((b - a).direction + math.pi / 2, u);
    final bolt = canvas.path()..moveTo(a.dx, a.dy);
    for (var i = 1; i <= 13; i++) {
      final s = math.sin(i * 143 + seed + (t * 7).floorToDouble() * 28);
      final p = Offset.lerp(a, b, i / 13)! + normal * (i == 13 ? 0 : s * 13);
      bolt.lineTo(p.dx, p.dy);
      if (i % 3 == 1 && i < 13) {
        line(p, p + normal * s * 23, Tone.cyan, 1.4, envelope);
      }
    }
    canvas.drawPath(bolt, ink(Tone.cyan, .22 * envelope, 12));
    canvas.drawPath(bolt, ink(Tone.cyan, envelope, 4));
    canvas.drawPath(bolt, ink(Colors.white, envelope, 1.6));
  }

  /// A true result replaces the standard weapon. Other themes layer onto
  /// the original shell, infantry, aircraft or bomb animation.
  bool namedWeapon(CardEffect art, Offset a, Offset b, CardKind? kind) {
    final d = Offset.fromDirection((b - a).direction, u);
    final n = Offset(-d.dy, d.dx);
    final color = _color(art.motif);
    switch (art.motif) {
      case Motif.blade:
        _route(a, b, color);
        _Frame(canvas, u, _phase(t, .16, 1))._slice(b);
        return true;
      case Motif.rockets || Motif.machineGun:
        final rockets = art.motif == Motif.rockets;
        final count = rockets ? 5 : 7;
        for (var i = 0; i < count; i++) {
          final v = _phase(t, .064 * i, .57 + .064 * i);
          if (v == 0) continue;
          final from = a + n * (i - (count - 1) / 2) * (rockets ? 6 : 1.5);
          final to = b + n * (math.sin(art.seed + i * 8) * (rockets ? 26 : 14));
          Offset at(double r) =>
              Offset.lerp(from, to, r)! +
              n * (rockets ? math.sin(r * math.pi) * (i - 2) * 15 : 0);
          if (rockets) {
            final trail = canvas.path()
              ..addPolygon([
                for (var j = 0; j <= 12; j++) at(v * j / 12),
              ], false);
            canvas.drawPath(
              trail,
              ink(Tone.paper, (1 - v * .8) * envelope, 2.6),
            );
          }
          if (v < 1) {
            streak(at(math.max(0, v - .24)), at(v), rockets ? 3 : 1.7, 1);
            flash(at(v), rockets ? 7 : 3, envelope);
          } else {
            burst(to, _phase(t, .57 + .064 * i, 1), rockets ? .63 : .3);
          }
        }
        return true;
      case Motif.lightning:
        _arc(a, b, art.seed);
      case Motif.marksman:
        _lock(b, Tone.red);
        final v = _phase(t, .48, .69);
        line(a, b, Tone.red, 1.2, envelope);
        streak(
          Offset.lerp(a, b, math.max(0, v - .6))!,
          Offset.lerp(a, b, v)!,
          3,
          1 - _phase(t, .68, .84),
        );
        burst(b, _phase(t, .65, 1), .8);
        return kind == CardKind.infantry;
      case Motif.torpedo || Motif.gale:
        for (final side in [-1.0, 1.0]) {
          final q = Offset.lerp(a, b, t)!;
          line(a + n * side * 5, q + n * side * 29, color, 2, envelope);
        }
      case Motif.smoke:
        cloud(a, color);
      case Motif.frost || Motif.fire || Motif.flak:
        _Frame(canvas, u, _phase(t, .28, 1))._emblem(art, b, color, true);
      default:
        // Keep the original ballistics visible through a name-seeded muzzle
        // accent. For specialists the reticle or signal stays at its source.
        if (const {
          Motif.radar,
          Motif.searchlight,
          Motif.fortify,
          Motif.intercept,
          Motif.advance,
          Motif.repair,
        }.contains(art.motif)) {
          _Frame(canvas, u * .69, t)._emblem(art, a, color, (b - a).dy < 0);
        } else {
          for (var i = 0; i < 4; i++) {
            final r = Offset.fromDirection(art.seed % 17 + i * math.pi / 2, u);
            line(
              a + r * (26 + t * 12),
              a + r * (33 + t * 18),
              color,
              2,
              envelope,
            );
          }
        }
    }
    return false;
  }
}
