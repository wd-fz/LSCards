// Test-only inputs from the last release that shipped optional packages.
// A full Git checkout is sufficient, even offline. No network or game assets.
import 'dart:io';

import 'package:crypto/crypto.dart';

const _snapshot =
    'c21a62c7cf2091bff7329e4a89634f6e54dd967758a2f98c5b16624fb379d190';
const _expected = {
  'docs/examples/buoy.kpack':
      '8363a77247e0f404d1a69a92eccb785ff5831dec1964adb299b2e1e75ebaaadc',
  'docs/examples/cape-defense.kpack':
      'e64c4f6c50e1d9c1df064ce362b3c24ebcbea5f10a71b7c1d1bab01d876a8199',
  'docs/examples/relay.kpack':
      '6d57eda71a092f79c780d945f9bac77692e2d98d51ed569938877454fdca62f0',
  'docs/examples/watch.kpack':
      '697f301e30db11a97e84954507a1046f6a5c50a9a03823bacc532268dd45ad1e',
  'mods/china.kpack':
      '8fd4f7368894f31f91b6d0181f9e0e3a2892ef262bd5762cf54e365b006658cf',
  'mods/deepshawn.kpack':
      'ebaf3006c0f2fb7407c9cde4955412a56307d814c0aff78c86dbfbb0583767ce',
  'mods/deepshawn/manuscript-review.json':
      '7e8e61784ade8f4485b32b9b725c45e03ecd548b9af364176c8db91b4b288262',
  'mods/japan.kpack':
      '0578871b815baecf229f682660f3c64f83dcce603fcc251d982192a3c42c3ce9',
  'test/fixtures/official/catalog.json':
      '8ee314af6b1034a0e5db9d534670eb3d0d465d93f638934a8ba145af9c2ae1ce',
  'test/fixtures/official/relay.webp':
      'c282f545c3c25e47b87a1b6ea14fc399d99c4abbd905b8ff9a1ce5ee15096655',
  'test/fixtures/official/buoy.kpack':
      '27aaba12f24543d42dbffdee110de575b11647efb571e35f754e521bffdd86ba',
  'test/fixtures/official/relay.kpack':
      'a2b47a4cd95fa357711538da90cb104d5f98290b748e88cda35330433415665d',
};

/// Extract only the named, immutable specimen. Never copy it to assets, web,
/// or a player library. Parallel tests may materialize the same file.
File testArchive(String relative) {
  final digest = _expected[relative];
  if (digest == null) throw ArgumentError.value(relative, 'relative');
  final file = File('.dart_tool/test-archives/$relative');
  if (file.existsSync() &&
      sha256.convert(file.readAsBytesSync()).toString() == digest) {
    return file;
  }
  final result = Process.runSync('git', [
    'show',
    '$_snapshot:$relative',
  ], stdoutEncoding: null);
  final bytes = result.stdout as List<int>;
  if (result.exitCode != 0 || sha256.convert(bytes).toString() != digest) {
    throw StateError(
      'Missing or damaged compatibility fixture $relative. '
      'Fetch $_snapshot in a full clone and run dart tool/test_archives.dart.',
    );
  }
  file.parent.createSync(recursive: true);
  final temp = file.parent.createTempSync('extract-');
  try {
    final pending = File('${temp.path}/input')
      ..writeAsBytesSync(bytes, flush: true);
    if (!file.existsSync() ||
        sha256.convert(file.readAsBytesSync()).toString() != digest) {
      pending.renameSync(file.path);
    }
  } finally {
    temp.deleteSync(recursive: true);
  }
  return file;
}

void main() {
  for (final path in _expected.keys) {
    testArchive(path);
  }
  stdout.writeln(
    'Verified ${_expected.length} historical inputs outside the game bundle.',
  );
}
