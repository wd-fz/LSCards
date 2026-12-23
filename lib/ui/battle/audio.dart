import 'dart:async';

import 'package:flutter_soloud/flutter_soloud.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';

/// Short cues are decoded once per table. Silence is always a valid fallback:
/// an unavailable device, missing file or unsupported browser never blocks play.
final class TableAudio {
  TableAudio(this.pack);
  final KPack pack;
  final _sounds = <String, AudioSource>{};
  Future<void>? _loading;
  bool _closed = false;
  bool enabled = false;

  void enable(bool value) {
    enabled = value;
    if (enabled) unawaited(_loading ??= _load());
  }

  Future<void> _load() async {
    try {
      final ids = [
        'deploy',
        'attack',
        'death',
        'advance',
        'turn',
        'reveal',
        'victory',
      ].where((id) => pack.sound(id)?.isNotEmpty ?? false);
      if (ids.isEmpty) return;
      final engine = SoLoud.instance;
      if (!engine.isInitialized) await engine.init(bufferSize: 512);
      for (final id in ids) {
        if (_closed) break;
        try {
          final file = pack.sound(id)!;
          final name = '$id-${hashBytes(file).substring(0, 12)}.wav';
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

  void cue(GameEvent event) {
    if (_closed || !enabled) return;
    final name = switch (event.type) {
      EventType.retaliate => 'attack',
      EventType.order || EventType.secretSet => 'deploy',
      _ => event.type.name,
    };
    final source = _sounds[name];
    if (source == null) return;
    try {
      SoLoud.instance.play(source, volume: .55);
    } catch (_) {
      return;
    }
  }

  Future<void> close() async {
    _closed = true;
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
