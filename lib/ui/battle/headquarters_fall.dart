part of 'battle_effects.dart';

// All layers sample the same director clock. There are no delayed effects
// left behind when a player skips, seeks, or goes straight to a rematch.
const _impact = BattleCue.collapseAt;

double headquartersBurn(double t) =>
    Curves.easeOut.transform(_phase(t, _impact, .66));

/// Visible through the burn and on the last, paused frame of a replay.
class HeadquartersRuin extends CustomPainter {
  const HeadquartersRuin();

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.shortestSide / 100;
    final f = _Frame(canvas, u, 1);
    final p = size.center(Offset.zero);
    f.haze(p, 62, Colors.black, .98);
    for (var i = 0; i < 24; i++) {
      final angle = i * 2.4;
      final edge = Offset.fromDirection(angle, (23 + i % 7 * 3) * u);
      final tip = p + edge;
      final side = Offset.fromDirection(angle + 1.57, (3 + i % 6) * u);
      f.line(tip - side, tip + side, const Color(0xff1b1816), 8);
      f.line(tip - side, tip, i % 4 == 0 ? _ember : _smoke, 1.6);
      if (i % 4 == 0) f.haze(tip, 10, _ember, .38);
    }
  }

  @override
  bool shouldRepaint(HeadquartersRuin oldDelegate) => false;
}

// The mat stays behind the moving formation. A corner HQ can now come all
// the way to centre without clipping the strike at the edge of its lane.
({Offset offset, double scale}) _camera(Size size, Offset focus, double t) {
  final approach = Curves.easeOutCubic.transform(_phase(t, 0, _impact));
  final age = _phase(t, _impact, 1);
  final scale = 1 + .76 * approach - .27 * age;
  final centre = Offset.lerp(
    focus,
    size.center(Offset.zero),
    approach - .1 * age,
  )!;
  final kick = 9 * math.sin(age * 52) * math.pow(1 - age, 5);
  return (
    scale: scale,
    offset: centre - focus * scale + Offset(kick, -.7 * kick),
  );
}

Widget headquartersCamera({
  required Widget mat,
  required Widget formation,
  required Widget effects,
  required Size size,
  required Offset focus,
  required double t,
}) {
  final camera = _camera(size, focus, t);
  return ClipRect(
    key: const ValueKey('hq-fall'),
    child: Stack(
      fit: StackFit.expand,
      children: [
        mat,
        Transform.translate(
          offset: camera.offset,
          child: Transform.scale(
            alignment: Alignment.topLeft,
            scale: camera.scale,
            child: formation,
          ),
        ),
        effects,
      ],
    ),
  );
}

extension _HeadquartersFall on _Frame {
  void fall(
    Size size,
    Rect hq,
    Offset? source,
    BattleCue cue,
    CardEffect? art,
  ) {
    final p = hq.center;
    final mine = cue.viewer == cue.event.side;
    final seed = art?.seed ?? 0;
    final accent = art == null ? _ember : _color(art.motif);
    final focus = _phase(t, 0, .21);
    final age = _phase(t, _impact, 1);
    final dir = (source ?? Offset(p.dx, mine ? size.height : 0)) - p;
    final axis = Offset.fromDirection(dir.direction, u);

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      ink(Colors.black)
        ..shader = ui.Gradient.radial(
          p,
          154 * u,
          [
            Colors.transparent,
            Colors.black.withValues(alpha: .32 * focus),
            const Color(0xff07090c).withValues(alpha: .85 * focus),
          ],
          const [0, .48, 1],
        ),
    );
    if (age < .4) _fracture(hq, seed, accent);
    if (t < .55 && art != null) {
      final attack = _Frame(canvas, u, _phase(t, 0, .55));
      if (art.area) attack._field(size, accent, mine, art);
      attack._breach(p, axis, cue.kind, art, accent, mine);
      if (art.motif == Motif.sunset) attack._sunset(size, p);
    }
    if (age > 0) _collapse(p, seed, age, accent, cue.kind, axis);
    canvas.restore();
  }

  // A close-up of the impact, not another attack from the unit. The weapon
  // determines the strike pattern and the title supplies its signature.
  void _breach(
    Offset p,
    Offset axis,
    CardKind? kind,
    CardEffect art,
    Color color,
    bool mine,
  ) {
    final across = Offset(-axis.dy, axis.dx);
    final sign = mine ? 1.0 : -1.0;
    final blade = art.motif == Motif.blade;
    final rockets = art.motif == Motif.rockets;
    final lead = p + axis * 154;
    void tracer(Offset a, Offset b, double delay, double width) {
      final v = _phase(t, delay, delay + .26);
      if (v > 0 && v < 1) {
        streak(
          Offset.lerp(a, b, math.max(0, v - .48))!,
          Offset.lerp(a, b, v)!,
          width,
          envelope,
        );
      }
      flash(
        b,
        width * 6.5,
        math.sin(math.pi * _phase(t, delay + .25, delay + .42)),
      );
    }

    switch (kind) {
      case CardKind.infantry:
        if (!blade) {
          for (var i = 0; i < 5; i++) {
            final side = i.isEven ? -1.0 : 1.0;
            tracer(
              lead + across * (58 * side),
              p + across * (side * (24 - 5 * i)) + axis * (12 - i * 5),
              .06 + i * .084,
              2.1,
            );
          }
        }
      case CardKind.tank:
        // A single hot penetrator exits through the far side of the HQ.
        final v = _phase(t, .27, .75);
        final edge = p - axis * 72;
        if (v > 0 && v < 1) {
          final tip = Offset.lerp(lead, edge, v)!;
          streak(
            Offset.lerp(lead, edge, math.max(0, v - .67))!,
            tip,
            6.5,
            envelope,
          );
          haze(tip, 38, _ember, envelope);
        }
        for (final s in [-1.0, 1.0]) {
          line(
            lead + across * s * 14,
            p + across * s * 6,
            Tone.gold,
            1.5,
            envelope * .7,
          );
        }
      case CardKind.artillery:
        _lock(p, Tone.red);
        if (rockets) {
          namedWeapon(art, lead, p, kind);
        } else {
          for (var i = -1; i <= 1; i++) {
            final point = p + across * i.toDouble() * 24;
            tracer(
              point + Offset(i * 37.0, -145) * u,
              point,
              .14 + .12 * (i + 1),
              3.8,
            );
          }
        }
      case CardKind.fighter || CardKind.bomber:
        final bomber = kind == CardKind.bomber;
        final path = Offset(76, 170 * sign) * u;
        final plane = p + path * (.62 - t);
        for (final s in [-1.0, 1.0]) {
          if (bomber) {
            final drop = _phase(t, s < 0 ? .18 : .28, s < 0 ? .56 : .66);
            if (drop > 0 && drop < 1) {
              final tip = p + Offset(23 * s, 97 * sign * (1 - drop * drop)) * u;
              line(tip, tip + Offset(0, 17 * sign) * u, _smoke, 8);
              line(tip, tip + Offset(0, 6 * sign) * u, _ivory, 5);
              haze(tip, 18, Tone.gold, .75);
            }
          } else {
            for (var i = 0; i < 4; i++) {
              tracer(
                plane + Offset(16 * s, 0) * u,
                p + Offset(15 * s, sign * (32 - 17 * i)) * u,
                .04 + i * .105,
                1.6,
              );
            }
          }
        }
        _plane(plane, mine, bomber, bomber ? 1.05 : .83);
      case CardKind.order:
        _lock(p, color);
        for (var i = 0; i < 3; i++) {
          final v = _phase(t, i * .09, .63 + i * .09);
          ring(p, 104 * (1 - v) + 8, color, 2, math.sin(v * math.pi));
        }
      case CardKind.counter:
        _clamp(p, Tone.red, 100 * u);
        for (final s in [-1.0, 1.0]) {
          final n = Offset(1, s) * u;
          line(p - n * 65, p + n * 65, Tone.red, 2.4, envelope);
        }
      default:
        break;
    }
    switch (art.motif) {
      case Motif.flood || Motif.torpedo:
        _wave(p, color, art.seed);
      case Motif.lightning:
        _arc(lead, p, art.seed);
      case Motif.rockets when kind == CardKind.artillery:
      case Motif.sunset:
      case Motif.weapon:
        break;
      default:
        _emblem(art, p, color, mine);
    }
  }

  void _wave(Offset p, Color color, int seed) {
    for (final s in [-1.0, 1.0]) {
      for (var j = 0; j < 3; j++) {
        final x = (120 - 210 * t + 21 * j) * s;
        final edge = Path();
        for (var i = 0; i <= 32; i++) {
          final y = i * 6.0 - 96;
          final foam =
              math.sin(i * .52 + seed + 7 * t) * 5 + math.cos(i * .81 + j) * 3;
          final q = p + Offset(x + s * (foam + y * y * .002), y) * u;
          if (i == 0) {
            edge.moveTo(q.dx, q.dy);
          } else {
            edge.lineTo(q.dx, q.dy);
          }
          if (i % 3 == 0) {
            ring(q - Offset(foam * 2, foam) * u, 1.7, _ivory, 0, envelope);
          }
        }
        canvas.drawPath(edge, ink(color, .3 * envelope, 19));
        canvas.drawPath(
          edge,
          ink(j == 0 ? Colors.white : color, .96 * envelope, 2.5),
        );
      }
    }
  }

  void _fracture(Rect rect, int seed, Color color) {
    final light = 1 - _phase(t, _impact, .59);
    final v = _phase(t, .2, .4);
    if (v <= 0) return;
    final p = rect.center;
    canvas.save();
    canvas.clipRect(rect);
    haze(p, 67, color, .41 * light * v);
    for (var i = 0; i < 9; i++) {
      final angle = (seed % 37) * .17 + i * 2 * math.pi / 9;
      final ray = Offset.fromDirection(angle, u);
      final normal = Offset(-ray.dy, ray.dx);
      final crack = Path()..moveTo(p.dx, p.dy);
      for (var j = 1; j <= 7; j++) {
        final q =
            p +
            (ray * (j * 13.0) +
                    normal * (math.sin(i * 83 + j * 45 + seed) * 7)) *
                v;
        crack.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(crack, ink(Colors.black, light, 3));
      canvas.drawPath(crack, ink(color, light, 1.65));
      canvas.drawPath(crack, ink(_ivory, light * v, .65));
    }
    canvas.restore();
  }

  void _collapse(
    Offset p,
    int seed,
    double age,
    Color accent,
    CardKind? kind,
    Offset axis,
  ) {
    final spread = 1 - math.pow(1 - age, 3).toDouble();
    final fade = 1 - _phase(age, .64, 1);
    final angle = seed % 29 * .22;
    final hot = 1 - _phase(age, .04, .49);
    // The ground scar remains under the rising smoke, even for ice or water.
    haze(p, 65, Colors.black, .96 * spread);
    haze(p, 138, accent, .72 * hot);
    ring(p, 174 * spread, accent, 5, hot * .5);
    ring(p, 164 * spread, _ivory, 1.8, hot);
    for (var i = 0; i < 18; i++) {
      final dir = Offset.fromDirection(angle + 2.4 * i, u);
      final center =
          p +
          dir * (spread * (24 + i % 5 * 9)) -
          Offset(0, age * age * (26 + i % 4 * 23)) * u;
      final radius = (20 + i % 5 * 3 + age * 18);
      haze(
        center,
        radius,
        i % 3 == 0 ? const Color(0xff968575) : _smoke,
        (.88 - .55 * age) * spread,
      );
      haze(center, radius * .72, _ember, hot * (.32 + i % 4 * .15));
    }
    // Masonry and brass chips have separate launch speeds, spin and gravity.
    for (var i = 0; i < 36; i++) {
      final age0 = _phase(age, (i % 5) * .022, 1);
      if (age0 <= 0) continue;
      final dir = Offset.fromDirection(angle + i * 2.4, u);
      final travel = (1 - math.pow(1 - age0, 2)) * (48 + i * 41 % 118);
      final tip =
          p + dir * travel.toDouble() + Offset(0, age0 * (196 * age0 - 72)) * u;
      if (i % 3 == 0) {
        final r = (4 + i % 7) * u * (1 - .52 * age0);
        canvas.save();
        canvas.translate(tip.dx, tip.dy);
        canvas.rotate(i + age0 * (i.isEven ? 8 : -6));
        final shard = Path()
          ..addPolygon([
            Offset(-r, -r * .8),
            Offset(r * .6, -r),
            Offset(r, r * .45),
            Offset(-r * .5, r),
          ], true);
        canvas.drawPath(shard, ink(const Color(0xff241c18), fade));
        line(Offset(-r, -r * .8), Offset(r * .6, -r), Tone.paper, 1.45, fade);
        line(Offset(r * .6, -r), Offset(r, r * .45), _ember, 2, fade);
        canvas.restore();
      } else {
        streak(
          tip - dir * (21 * (1 - age0)),
          tip,
          1 + i % 3 * .45,
          fade * (1 - .55 * age0),
        );
      }
    }
    burst(p, _phase(age, 0, .61), 1.28, orientation: angle);
    // Secondary blasts follow the line of fire, a bomb run, or an encirclement.
    for (var i = 0; i < 3; i++) {
      final along = (i - 1) * 56.0;
      final offset = switch (kind) {
        CardKind.tank => -axis * (along + 42),
        CardKind.fighter ||
        CardKind.bomber => Offset(-along * .45, -along * axis.dy.sign) * u,
        CardKind.artillery => Offset(along, i.isEven ? -21 : 21) * u,
        CardKind.counter => Offset.fromDirection(
          angle + 2.1 * i,
          (80 - i * 32) * u,
        ),
        _ => Offset.fromDirection(angle + 2.1 * i, 39 * u),
      };
      burst(
        p + offset,
        _phase(age, .1 + .07 * i, .5 + .09 * i),
        kind == CardKind.bomber ? 1 : .68,
        orientation: angle + i,
      );
    }
    for (var i = 0; i < 17; i++) {
      final life = (age * 1.65 + i * .416) % 1;
      final heat = math.sin(life * math.pi) * _phase(age, .12, .55) * fade;
      final q =
          p +
          Offset(
                math.sin(angle + i * 4) * 47 + 12 * math.sin(life * 6 + i),
                22 - life * (38 + i % 6 * 11),
              ) *
              u;
      haze(q, 12, _ember, .7 * heat);
      line(q, q - Offset(0, 3 * u), _ivory, 1.6, heat);
    }
  }
}
