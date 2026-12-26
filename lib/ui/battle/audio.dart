import 'dart:async';

import 'package:flutter_soloud/flutter_soloud.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/battle_cue.dart';

/// Short cues are decoded once per table. Silence is always a valid fallback:
/// an unavailable device, missing file or unsupported browser never blocks play.
final class TableAudio {
  TableAudio(this.pack);
  final KPack pack;

  // SoLoud keys in-memory sounds by name. Two routes overlap during a
  // transition. Each needs its own sources for independent disposal.
  static int _serial = 0;
  final int _table = ++_serial;
  static Future<void>? _starting;

  final _sounds = <BattleSound, AudioSource>{};
  final _playing = <SoundHandle>[];
  final _elapsed = Stopwatch()..start();
  int _last = -1000;
  BattleSound? _previous;
  double volume = 1;
  Future<void>? _loading;
  bool _closed = false;
  bool enabled = false;

  Future<void> enable(bool value) {
    enabled = value && !_closed;
    if (!enabled) {
      hush();
      return Future<void>.value();
    }
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final ids = BattleSound.values.where(
        (id) => pack.sound(id.file)?.isNotEmpty ?? false,
      );
      if (ids.isEmpty) return;
      final engine = SoLoud.instance;
      if (!engine.isInitialized || _starting != null) {
        await (_starting ??= engine.init(bufferSize: 512).whenComplete(() {
          _starting = null;
        }));
      }
      for (final id in ids) {
        if (_closed) break;
        try {
          final file = pack.sound(id.file)!;
          final name = 'table-$_table-${id.file}.wav';
          final source = await engine.loadMem(name, file);
          if (_closed) {
            await engine.disposeSource(source);
          } else {
            _sounds[id] = source;
          }
        } catch (_) {
          continue;
        }
      }
    } catch (_) {
      return;
    }
  }

  void cue(GameEvent event) => play(BattleCue(event));

  void play(BattleCue cue) {
    if (_closed || !enabled || volume <= 0) return;
    final name = cue.sound;
    if (name == null) return;
    final source = _sounds[name] ?? _sounds[name.fallback];
    if (source == null) return;
    final now = _elapsed.elapsedMilliseconds;
    // Draw chains and multiple updates in one frame must not stack up.
    if (_previous == name && now - _last < 80) return;
    try {
      final engine = SoLoud.instance;
      _playing.removeWhere((h) => !engine.getIsValidVoiceHandle(h));
      if (_playing.length >= 4) unawaited(_stop(_playing.removeAt(0)));
      _playing.add(
        engine.play(source, volume: volume * cue.gain, pan: cue.pan),
      );
      _previous = name;
      _last = now;
    } catch (_) {
      return;
    }
  }

  Future<void> _stop(SoundHandle h) async {
    try {
      await SoLoud.instance.stop(h);
    } catch (_) {
      // The mixer may already have released the voice or device.
    }
  }

  void hush() {
    for (final h in _playing) {
      unawaited(_stop(h));
    }
    _playing.clear();
    _previous = null;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    hush();
    enabled = false;
    await _loading;
    for (final source in _sounds.values) {
      try {
        await SoLoud.instance.disposeSource(source);
      } catch (_) {
        continue;
      }
    }
    _sounds.clear();
  }
}
