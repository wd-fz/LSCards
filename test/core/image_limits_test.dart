import 'dart:typed_data';

import 'package:lscards/pack/image_limits.dart';
import 'package:test/test.dart';

void main() {
  Uint8List png(int width, int height) =>
      (ByteData(24)
            ..setUint32(0, 0x89504e47)
            ..setUint32(4, 0x0d0a1a0a)
            ..setUint32(8, 13)
            ..setUint32(12, 0x49484452)
            ..setUint32(16, width)
            ..setUint32(20, height))
          .buffer
          .asUint8List();

  Uint8List webp(String name, List<int> body) => Uint8List.fromList([
    ...'RIFF'.codeUnits,
    22,
    0,
    0,
    0,
    ...'WEBP$name'.codeUnits,
    10,
    0,
    0,
    0,
    ...body,
  ]);

  test('encoded PNG dimensions are bounded per side and by total pixels', () {
    expect(allowsArtwork(png(4096, 4096)), isTrue);
    expect(allowsArtwork(png(4096, 4097)), isFalse);
    expect(allowsArtwork(png(0xffffffff, 0xffffffff)), isFalse);
    expect(allowsArtwork(png(8192, 1)), isTrue);
    expect(allowsArtwork(png(8193, 1)), isFalse);
    expect(allowsArtwork(png(1, 0)), isFalse);
    final sub = Uint8List.fromList([0, 0, ...png(249, 235)]);
    expect(allowsArtwork(Uint8List.sublistView(sub, 2)), isTrue);
  });

  test('progressive JPEG metadata is skipped before reading the frame', () {
    final data = Uint8List.fromList([
      0xff,
      0xd8,
      0xff,
      0xe0,
      0,
      4,
      0,
      0,
      0xff,
      0xff,
      0xc2,
      0,
      8,
      8,
      2,
      0,
      2,
      0,
      1,
    ]);
    expect(allowsArtwork(data), isTrue);
    for (var i = 0; i < data.length; i++) {
      expect(allowsArtwork(Uint8List.sublistView(data, 0, i)), isFalse);
    }
    data[16] = 0x21;
    expect(allowsArtwork(data), isFalse);
    data[5] = 0;
    expect(allowsArtwork(data), isFalse);
  });

  test('all three WebP headers, invalid and oversized payloads', () {
    expect(allowsArtwork(webp('VP8X', [0, 0, 0, 0, 1, 1, 0, 1, 1, 0])), isTrue);
    expect(
      allowsArtwork(webp('VP8X', [0, 0, 0, 0, 1, 1, 1, 1, 1, 0])),
      isFalse,
    );
    expect(allowsArtwork(webp('VP8L', [47, 1, 0, 0, 0])), isTrue);
    expect(allowsArtwork(webp('VP8L', [47, 0, 0, 0, 15])), isFalse);
    expect(
      allowsArtwork(webp('VP8 ', [0, 0, 0, 0, 0, 0, 80, 0, 80, 0])),
      isTrue,
    );
    expect(
      allowsArtwork(webp('VP8 ', [0, 0, 0, 0, 0, 0, 0, 33, 80, 0])),
      isFalse,
    );
    expect(allowsArtwork(Uint8List.fromList(List.filled(90, 255))), isFalse);
    expect(
      allowsArtwork(Uint8List(8 * 1024 * 1024 + 1)..setAll(0, png(14, 18))),
      isFalse,
    );
  });
}
