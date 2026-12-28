import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/battle_cue.dart';
import 'mixer_native.dart' if (dart.library.js_interop) 'mixer_web.dart';

/// Short cues are decoded once per table. Silence is always a valid fallback:
/// an unavailable device, missing file or unsupported browser never blocks play.
final class TableAudio {
  TableAudio(this.pack);
  final KPack pack;

  final _mixer = BattleMixer();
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
      await _mixer.init();
      if (kIsWeb) {
        // Submit all browser decodes before yielding to the first costly frame.
        await Future.wait(ids.map(_loadSample));
      } else {
        for (final id in ids) {
          if (_closed) break;
          await _loadSample(id);
        }
      }
    } catch (_) {
      return;
    }
  }

  Future<void> _loadSample(BattleSound id) async {
    if (_closed) return;
    try {
      final source = await _mixer.load(id.file, pack.sound(id.file)!);
      if (_closed) {
        await _mixer.disposeSource(source);
      } else {
        _sounds[id] = source;
      }
    } catch (_) {
      return;
    }
  }

  void cue(GameEvent event) => play(BattleCue(event));

  void play(BattleCue cue) => _sample(cue.sound, cue.gain, cue.pan);

  void collapse(double pan) => _sample(BattleSound.wreck, .68, pan);

  void _sample(BattleSound? name, double gain, double pan) {
    if (_closed || !enabled || volume <= 0) return;
    if (name == null) return;
    final source = _sounds[name] ?? _sounds[name.fallback];
    if (source == null) return;
    final now = _elapsed.elapsedMilliseconds;
    // Draw chains and multiple updates in one frame must not stack up.
    if (_previous == name && now - _last < 80) return;
    try {
      _playing.removeWhere((h) => !_mixer.active(h));
      if (_playing.length >= 4) unawaited(_stop(_playing.removeAt(0)));
      _playing.add(_mixer.play(source, volume * gain, pan));
      _previous = name;
      _last = now;
    } catch (_) {
      return;
    }
  }

  Future<void> _stop(SoundHandle h) async {
    try {
      await _mixer.stop(h);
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
        await _mixer.disposeSource(source);
      } catch (_) {
        continue;
      }
    }
    _sounds.clear();
    try {
      await _mixer.close();
    } catch (_) {
      // The platform may already have torn down the device.
    }
  }
}
