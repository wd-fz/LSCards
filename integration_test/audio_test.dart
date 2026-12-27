import 'dart:typed_data' show Endian;

import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/battle_cue.dart';
import 'package:lscards/ui/battle/audio.dart';

// ALSA's null sink can finish a short voice before play() returns. Check the
// actual PCM output instead of polling the set of still-playing handles.
Future<void> _checkOutput(
  TableAudio table,
  EventType type, {
  bool muted = false,
  CardKind? kind,
  String? code,
}) async {
  final engine = SoLoud.instance;
  final output = engine.startMixerOutputStream(chunkPCMFrames: 4096);
  try {
    var chunks = 0;
    final frames = muted ? output.take(4) : output;
    final signal = frames.any((bytes) {
      chunks++;
      final pcm = ByteData.sublistView(bytes);
      for (var i = 0; i < pcm.lengthInBytes; i += 4) {
        if (pcm.getFloat32(i, Endian.little).abs() > .001) return true;
      }
      return false;
    });
    // The mixer uses a broadcast stream. Subscribe before the short cue.
    if (kind == null) {
      table.cue(GameEvent(type, code: code));
    } else {
      table.play(BattleCue(GameEvent(type), kind: kind));
    }
    expect(await signal.timeout(const Duration(seconds: 3)), !muted);
    if (muted) {
      expect(chunks, 4, reason: 'Capture four complete silent buffers.');
    }
  } finally {
    engine.stopMixerOutputStream();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'overlapping tables keep playing after the previous route is disposed',
    (t) async {
      final bytes = await rootBundle.load('assets/harbor.kpack');
      final pack = KPack.decode(Uint8List.sublistView(bytes));
      final first = TableAudio(pack), second = TableAudio(pack);
      final engine = SoLoud.instance;
      addTearDown(() async {
        await first.close();
        await second.close();
        if (engine.isInitialized) engine.deinit();
      });
      final count = pack.files.keys
          .where((p) => p.startsWith('assets/sfx/'))
          .length;
      expect(count, isPositive);
      await first.enable(true);
      expect(
        engine.activeSounds.length,
        count,
        reason: 'Use an audio device or a virtual output for this integration test.',
      );
      await second.enable(true);
      expect(engine.activeSounds.length, count * 2);
      await first.close();
      expect(
        engine.activeSounds.length,
        count,
        reason: 'The next route must retain its own sounds.',
      );
      // SoLoud normally suspends its device after 500 ms without a voice.
      // Keep the silent sample window independent of loading and CPU time.
      engine.setAudioDeviceIdleTimeout(null);
      try {
        await engine.startAudioDevice();
        await second.enable(false);
        await _checkOutput(second, EventType.attack, muted: true);
        await second.enable(true);
        second.volume = 0;
        await _checkOutput(
          second,
          EventType.attack,
          kind: CardKind.fighter,
          muted: true,
        );
        second.volume = .7;
        await _checkOutput(second, EventType.attack, kind: CardKind.fighter);
        second.hush();
        for (final zone in ['unit', 'hand', 'deck']) {
          second.volume = 0;
          await _checkOutput(
            second,
            EventType.convert,
            code: zone,
            muted: true,
          );
          second.volume = .7;
          await _checkOutput(second, EventType.convert, code: zone);
          second.hush();
        }
      } finally {
        engine.setAudioDeviceIdleTimeout(const Duration(milliseconds: 500));
      }
      await second.close();
      expect(engine.activeSounds, isEmpty);

      // Simulate a fast restart while the preceding table is still loading.
      final third = TableAudio(pack), fourth = TableAudio(pack);
      await Future.wait([
        third.enable(true),
        fourth.enable(true),
        third.close(),
      ]);
      expect(engine.activeSounds.length, count);
      // The next table must also wake up a genuinely stopped device.
      await engine.stopAudioDevice();
      expect(engine.getAudioDeviceState(), AudioDeviceState.stopped);
      await _checkOutput(fourth, EventType.advance);
      fourth.hush();
      await engine.stopAudioDevice();
      await _checkOutput(fourth, EventType.attack, kind: CardKind.artillery);
      await fourth.close();
      expect(engine.activeSounds, isEmpty);
    },
  );
}
