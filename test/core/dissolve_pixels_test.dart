import 'dart:math' as math;
import 'dart:typed_data';

import 'package:lscards/ui/battle/dissolve_pixels.dart';
import 'package:test/test.dart';

// Independent per-pixel reference for shaders/dissolve.frag. No lookup
// tables, previous frame or assumption about the browser's refresh rate.
double _smooth(double lo, double hi, double x) {
  final t = ((x - lo) / (hi - lo)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double _noise(double x, double y) {
  double grain(int u, int v) {
    final n = math.sin(41.37 * u + 53.19 * v) * 14512.17;
    return n - n.floor();
  }

  final i = x.floor(), j = y.floor();
  final u = _smooth(0, 1, x - i), v = _smooth(0, 1, y - j);
  double row(int r) => (1 - u) * grain(i, r) + u * grain(i + 1, r);
  return (1 - v) * row(j) + v * row(j + 1);
}

void main() {
  test('Canvas 燃烧逐像素匹配着色器，高低帧率、半透明插画与倒放都保持火焰边缘', () {
    for (final (width, height) in [(1, 1), (9, 13), (65, 48), (128, 91)]) {
      final original = Uint8ClampedList.fromList([
        for (var p = 0; p < width * height * 4; p++) (p * 73 + 31) % 256,
      ]);
      final work = Uint8ClampedList.fromList(original);
      final mask = DissolvePixels(work, width, height);
      final stamps = [
        0.0,
        .04,
        .16,
        .16,
        .37,
        .41,
        .49,
        .50,
        .718,
        .98,
        1.0,
        .36,
        .86,
        .05,
        .96,
        1.0,
      ];
      for (final t in stamps) {
        mask.advance(t);
        for (var p = 0; p < width * height; p++) {
          final u = (p % width + .5) / width;
          final v = (p ~/ width + .5) / height;
          final field =
              .48 * _noise(7 * u, 7 * v) +
              .19 * _noise(25 * u, 25 * v) +
              .33 * (1 - v);
          final d = field - (-.09 + 1.13 * t);
          final alpha = _smooth(-.01, .01, d);
          final blend = _smooth(.025, .095, d);
          final heat = _smooth(0, .04, d);
          final k = p * 4;
          final expected = (original[k + 3] * alpha).round();
          if ((work[k + 3] - expected).abs() > 1) {
            fail('alpha changed at $p / $t');
          }
          if (expected == 0) continue;
          final flame = [1.0, .24 + .62 * heat, .03 + .33 * heat];
          for (var c = 0; c < 3; c++) {
            final value =
                (255 * flame[c] * (1 - blend) + original[k + c] * blend)
                    .round();
            if ((work[k + c] - value).abs() > 1) {
              fail('channel $c changed at $p / $t');
            }
          }
        }
      }
      expect([
        for (var i = 3; i < work.length; i += 4) work[i],
      ], everyElement(0));
    }
  });
}
