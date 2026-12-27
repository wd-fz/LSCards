import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

typedef AudioSource = web.AudioBuffer;

final class SoundHandle {
  SoundHandle(this.source);
  final web.AudioBufferSourceNode source;
  bool playing = true;
}

/// Schedule complete short samples on the browser's audio rendering thread.
/// A busy Flutter frame must not starve a main-thread audio callback.
final class BattleMixer {
  web.AudioContext? _context;
  late final web.GainNode _output;

  Future<void> init() async {
    final context = _context = web.AudioContext();
    _output = context.createGain()..connect(context.destination);
  }

  Future<AudioSource> load(String name, Uint8List bytes) {
    // decodeAudioData takes ownership. Never detach the shared pack buffer.
    final copy = Uint8List.fromList(bytes);
    return _context!.decodeAudioData(copy.buffer.toJS).toDart;
  }

  Future<void> _resume(web.AudioContext context) async {
    try {
      await context.resume().toDart;
    } catch (_) {
      // Playback may be restricted until the next user interaction.
    }
  }

  SoundHandle play(AudioSource source, double volume, double pan) {
    final context = _context!;
    if (context.state == 'suspended') unawaited(_resume(context));
    final gain = context.createGain();
    gain.gain.value = volume;
    final stereo = context.createStereoPanner();
    stereo.pan.value = pan;
    final node = context.createBufferSource()..buffer = source;
    node.connect(gain);
    gain.connect(stereo);
    stereo.connect(_output);
    final voice = SoundHandle(node);
    node.onended = ((web.Event _) {
      voice.playing = false;
      node.onended = null;
      node.disconnect();
      gain.disconnect();
      stereo.disconnect();
    }).toJS;
    node.start();
    return voice;
  }

  bool active(SoundHandle h) => h.playing;
  Future<void> stop(SoundHandle h) async {
    if (h.playing) h.source.stop();
  }

  // AudioBuffers are reclaimed once the table drops its references.
  Future<void> disposeSource(AudioSource source) async {}

  Future<void> close() async {
    final context = _context;
    if (context == null) return;
    _context = null;
    await context.close().toDart;
  }
}
