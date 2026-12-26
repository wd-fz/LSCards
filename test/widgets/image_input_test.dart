import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
    'faction icon keeps its aspect ratio and fits a 256 pixel square',
    () async {
      for (final (w, h) in [(512, 320), (320, 512)]) {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
            .drawColor(const ui.Color(0x994488ff), ui.BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(w, h);
        picture.dispose();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final icon = await encodeFactionIcon(Uint8List.sublistView(bytes!));
        final data = ByteData.sublistView(icon);
        expect((data.getUint32(16), data.getUint32(20)), (w ~/ 2, h ~/ 2));
        await validateArtwork(icon);
      }
    },
  );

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
