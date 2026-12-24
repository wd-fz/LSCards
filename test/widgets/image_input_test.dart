import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/ui/cards/artwork_image.dart';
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

  test(
    'read-only atlas slices decode once and retain their cache key',
    () async {
      final storage = Uint8List(png.length + 16)
        ..setRange(8, 8 + png.length, png);
      final view = Uint8List.sublistView(
        storage,
        8,
        8 + png.length,
      ).asUnmodifiableView();
      await validateArtwork(view);
      final provider = artworkImage(view);
      expect(provider.bytes, same(view));
      final decoded = Completer<ImageInfo>();
      final listener = ImageStreamListener(
        (image, _) => decoded.complete(image),
        onError: (error, stack) => decoded.completeError(error, stack),
      );
      final first = provider.resolve(ImageConfiguration.empty)
        ..addListener(listener);
      try {
        final info = await decoded.future;
        try {
          expect((info.image.width, info.image.height), (1, 1));
          final next = artworkImage(view).resolve(ImageConfiguration.empty);
          expect(next.completer, same(first.completer));
          expect(view, orderedEquals(png));
        } finally {
          info.dispose();
        }
      } finally {
        first.removeListener(listener);
        await provider.evict();
      }
    },
  );

  test('reject empty files and oversized images before decoding', () async {
    final large = Uint8List.fromList(png);
    ByteData.sublistView(large).setUint32(16, 8193);
    for (final bytes in [Uint8List(0), large, Uint8List(8 * 1024 * 1024 + 1)]) {
      await expectLater(validateArtwork(bytes), throwsFormatException);
    }
  });
}
