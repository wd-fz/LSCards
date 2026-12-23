import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/ui/editor/preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Keep this suite independent from rootBundle. It can use the standalone
  // browser test runner even without a web server hosting the game's assets.
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  test('decode an in-memory PNG with the platform image codec', () async {
    await validateArtwork(png);
  });

  test('reject empty files and oversized images before decoding', () async {
    final large = Uint8List.fromList(png);
    ByteData.sublistView(large).setUint32(16, 8193);
    for (final bytes in [Uint8List(0), large, Uint8List(8 * 1024 * 1024 + 1)]) {
      await expectLater(validateArtwork(bytes), throwsFormatException);
    }
  });
}
