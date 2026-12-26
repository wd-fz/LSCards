import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ALSA's null device runs as fast as the CPU allows. Drain its output through
// a private FIFO at the game's stereo rate so a short cue cannot disappear
// before SoLoud delivers its first mixer callback.
Future<({int bytes, double peak})> _drain(File pipe) async {
  final reader = await pipe.open();
  final buffer = Uint8List(4096);
  var bytes = 0;
  final pcm = ByteData.sublistView(buffer);
  var peak = 0.0;
  try {
    while (true) {
      final count = await reader.readInto(buffer);
      if (count == 0) return (bytes: bytes, peak: peak);
      // Check complete stereo float samples at the device as well as the
      // mixer. A pipe read can begin part-way through a four-byte sample.
      for (var i = (-bytes) % 4; i + 4 <= count; i += 4) {
        final amplitude = pcm.getFloat32(i, Endian.little).abs();
        if (amplitude.isFinite && amplitude > peak) peak = amplitude;
      }
      bytes += count;
      // 44.1 kHz, two channels, 32-bit floats.
      final micros = count * Duration.microsecondsPerSecond ~/ (44100 * 2 * 4);
      await Future<void>.delayed(Duration(microseconds: micros));
    }
  } finally {
    await reader.close();
  }
}

Future<void> main() async {
  if (!Platform.isLinux) {
    throw UnsupportedError('The ALSA integration test requires Linux.');
  }
  final dir = await Directory.systemTemp.createTemp('lscards-audio-');
  try {
    final pipe = File('${dir.path}/output.pcm');
    final fifo = await Process.run('mkfifo', [pipe.path]);
    if (fifo.exitCode != 0) throw StateError(fifo.stderr.toString());
    final config = File('${dir.path}/asound.conf');
    await config.writeAsString('''
pcm.!default {
  type file
  slave.pcm { type null }
  file ${jsonEncode(pipe.path)}
  format "raw"
  hint { show on description "LSCards test output" }
}
''');
    // Keep the read end alive during device detection, even if the test
    // fails to launch or the backend opens and closes the device twice.
    final writer = await pipe.open(mode: FileMode.write);
    final drain = _drain(pipe);
    try {
      final process = await Process.start(
        'flutter',
        [
          'test',
          'integration_test/audio_test.dart',
          '-d',
          'linux',
          '-r',
          'expanded',
        ],
        environment: {'ALSA_CONFIG_PATH': config.path},
        mode: ProcessStartMode.inheritStdio,
      );
      exitCode = await process.exitCode;
    } finally {
      await writer.close();
      final output = await drain;
      stdout.writeln(
        'Virtual ALSA output: ${output.bytes} bytes, peak ${output.peak.toStringAsFixed(4)}.',
      );
      if (output.peak <= .001 && exitCode == 0) {
        throw StateError('No audible PCM reached the virtual device.');
      }
    }
  } finally {
    await dir.delete(recursive: true);
  }
}
