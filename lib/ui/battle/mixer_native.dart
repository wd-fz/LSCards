import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';

export 'package:flutter_soloud/flutter_soloud.dart'
    show AudioSource, SoundHandle;

/// SoLoud shares one device. Each table owns its samples, including during
/// route transitions when two tables can overlap.
final class BattleMixer {
  static Future<void>? _starting;
  static int _serial = 0;
  final int _table = ++_serial;

  Future<void> init() async {
    final engine = SoLoud.instance;
    if (!engine.isInitialized || _starting != null) {
      await (_starting ??= engine.init(bufferSize: 512).whenComplete(() {
        _starting = null;
      }));
    }
  }

  Future<AudioSource> load(String name, Uint8List bytes) =>
      SoLoud.instance.loadMem('table-$_table-$name.wav', bytes);

  SoundHandle play(AudioSource source, double volume, double pan) =>
      SoLoud.instance.play(source, volume: volume, pan: pan);

  bool active(SoundHandle h) => SoLoud.instance.getIsValidVoiceHandle(h);
  Future<void> stop(SoundHandle h) => SoLoud.instance.stop(h);
  Future<void> disposeSource(AudioSource source) =>
      SoLoud.instance.disposeSource(source);

  Future<void> close() async {}
}
