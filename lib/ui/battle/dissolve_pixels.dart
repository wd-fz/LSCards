import 'dart:math' as math;
import 'dart:typed_data';

/// Canvas counterpart of shaders/dissolve.frag. Keep an unmodified source
/// and update the provided straight RGBA image in place. The browser owns
/// that destination so even a high-DPI burn never clones an image per frame.
final class DissolvePixels {
  DissolvePixels(this._work, int w, int h)
    : _input = Uint8ClampedList.fromList(_work) {
    assert(w * h * 4 == _work.length);
    _mask = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final u = (x + .5) / w;
        final v = (y + .5) / h;
        _mask[y * w + x] =
            .48 * _noise(_coarse, u * 7, v * 7) +
            .19 * _noise(_fine, u * 25, v * 25) +
            .33 * (1 - v);
      }
    }
  }

  late final Float32List _mask;
  final Uint8ClampedList _input, _work;
  double _previous = -1;

  static double _grain(int x, int y) =>
      (math.sin(x * 41.37 + y * 53.19) * 14512.17) % 1;
  static double _mix(double a, double b, double t) => a + (b - a) * t;
  static double _smooth(double t) => t <= 0
      ? 0
      : t >= 1
      ? 1
      : t * t * (3 - 2 * t);
  // Only integer lattice corners depend on sin(). Reuse exact samples at
  // both frequencies, independently of the number of pixels and cards.
  static List<Float64List> _lattice(int length) => [
    for (var y = 0; y <= length; y++)
      Float64List.fromList([for (var x = 0; x <= length; x++) _grain(x, y)]),
  ];
  static final _coarse = _lattice(7), _fine = _lattice(25);

  static double _noise(List<Float64List> grid, double x, double y) {
    final i = x.floor(), j = y.floor();
    final k = _smooth(x - i);
    return _mix(
      _mix(grid[j][i], grid[j][i + 1], k),
      _mix(grid[j + 1][i], grid[j + 1][i + 1], k),
      _smooth(y - j),
    );
  }

  void advance(double t) {
    final edge = _mix(-.09, 1.04, t);
    if (edge < _previous) {
      _work.setAll(0, _input);
      _previous = -1;
    }
    // Ahead of the flame the original pixels are already correct. Behind
    // it, transparency only needs to be set once. Touch just the moving band
    // and the pixels it crossed, even when one browser frame takes longer.
    for (var i = 0; i < _mask.length; i++) {
      final field = _mask[i];
      final d = field - edge;
      if (d >= .095 || field - _previous <= -.01) continue;
      final p = i * 4;
      if (d <= -.01) {
        _work[p + 3] = 0;
      } else {
        final a = _smooth((d + .01) / .02);
        final f = _smooth(d / .04), u = _smooth((d - .025) / .07);
        _work[p] = _mix(255, _input[p].toDouble(), u).round();
        _work[p + 1] = _mix(
          255 * (.24 + .62 * f),
          _input[p + 1].toDouble(),
          u,
        ).round();
        _work[p + 2] = _mix(
          255 * (.03 + .33 * f),
          _input[p + 2].toDouble(),
          u,
        ).round();
        _work[p + 3] = (_input[p + 3] * a).round();
      }
    }
    _previous = edge;
  }
}
