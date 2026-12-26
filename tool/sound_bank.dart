import 'dart:math';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';

/// Short synthesized accents. build_pack.dart adds the edited field effects.
Map<String, Uint8List> soundBank() {
  const rate = 22050;
  Uint8List render(
    double duration,
    double Function(double t, double noise) synth,
  ) {
    final samples = (duration * rate).round();
    final data = ByteData(44 + samples * 2);
    void text(int offset, String text) {
      for (final (i, c) in text.codeUnits.indexed) {
        data.setUint8(offset + i, c);
      }
    }

    void short(int offset, int n) => data.setUint16(offset, n, Endian.little);
    void number(int offset, int n) => data.setUint32(offset, n, Endian.little);
    text(0, 'RIFF');
    number(4, data.lengthInBytes - 8);
    text(8, 'WAVEfmt ');
    number(16, 16);
    short(20, 1);
    short(22, 1);
    number(24, rate);
    number(28, rate * 2);
    short(32, 2);
    short(34, 16);
    text(36, 'data');
    number(40, samples * 2);
    var rng = XorShift32(6394);
    var filter = 0.0;
    for (var i = 0; i < samples; i++) {
      rng = rng.next();
      filter = .73 * filter + .27 * (rng.state / 2147483648 - 1);
      final sample = synth(i / rate, filter * 2) * min(1, (samples - i) / 200);
      data.setInt16(
        44 + i * 2,
        (sample.clamp(-1, 1) * 23500).round(),
        Endian.little,
      );
    }
    return data.buffer.asUint8List();
  }

  double note(double t, double freq, double release) =>
      t < 0 ? 0 : sin(2 * pi * t * freq) * min(1, t * 190) * exp(-release * t);
  double knock(double t, double start, double freq) =>
      note(t - start, freq, 42);
  return {
    'assets/sfx/deploy.wav': render(
      .22,
      (t, n) =>
          .7 * knock(t, 0, 134) + .25 * knock(t, .035, 200) + n * exp(-30 * t),
    ),
    'assets/sfx/advance.wav': render(
      .28,
      (t, n) =>
          .4 * knock(t, 0, 188) +
          .4 * knock(t, .1, 116) +
          n * sin(t * 12) * .48,
    ),
    'assets/sfx/attack.wav': render(
      .46,
      (t, n) =>
          1.2 * n * exp(-8 * t) +
          .75 * sin(2 * pi * t * (94 - 80 * t)) * exp(-10 * t),
    ),
    'assets/sfx/death.wav': render(
      .6,
      (t, n) => (n + .6 * sin(2 * pi * t * (67 - 35 * t))) * exp(-5 * t),
    ),
    'assets/sfx/reveal.wav': render(
      .34,
      (t, n) => .42 * note(t, 830, 14) + .34 * note(t - .08, 590, 15),
    ),
    'assets/sfx/turn.wav': render(
      .4,
      (t, n) => .24 * note(t, 440, 9) + .27 * note(t - .1, 659, 9),
    ),
    'assets/sfx/repair.wav': render(
      .72,
      (t, n) =>
          .33 * knock(t, 0, 170) +
          .21 * note(t, 583, 6) +
          .13 * note(t - .025, 1174, 8) +
          .08 * note(t - .05, 1741, 11) +
          .12 * n * exp(-16 * t),
    ),
    'assets/sfx/shield.wav': render(
      .49,
      (t, n) =>
          .36 * note(t, 243, 9) +
          .23 * note(t, 487, 8) +
          .13 * note(t, 992, 8) +
          .17 * n * exp(-17 * t),
    ),
    'assets/sfx/rally.wav': render(
      .39,
      (t, n) =>
          .46 * note(t, 146 + t * 320, 10) +
          .28 * note(t - .065, 312 + t * 490, 12) +
          .18 * n * exp(-7 * t),
    ),
    'assets/sfx/link.wav': render(
      .44,
      (t, n) =>
          .29 * note(t, 615, 19) +
          .29 * note(t - .114, 615, 16) +
          .16 * note(t - .126, 1234, 13),
    ),
    'assets/sfx/capture.wav': render(
      .55,
      (t, n) =>
          .48 * knock(t, 0, 123) +
          .49 * knock(t, .135, 125) +
          .23 * note(t - .105, 310, 8) +
          .15 * n * sin(16 * t) * exp(-3 * t),
    ),
    'assets/sfx/card.wav': render(
      .17,
      (t, n) => .36 * n * sin(18 * t) * exp(-5 * t) + .31 * knock(t, .072, 235),
    ),
    'assets/sfx/victory.wav': render(
      1.3,
      (t, n) =>
          .29 * note(t, 330, 4) +
          .28 * note(t - .18, 440, 4) +
          .28 * note(t - .36, 554, 4) +
          .29 * note(t - .55, 659, 3) +
          .22 * note(t - .55, 880, 4),
    ),
  };
}
