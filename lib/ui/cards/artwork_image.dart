import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart';

/// Firefox can decode via createImageBitmap, which receives the backing buffer
/// as a Blob. A read-only Dart wrapper may be stringified there, and a slice
/// can include bytes outside the image. Hand the codec just the image bytes.
Future<ui.ImmutableBuffer> artworkBuffer(Uint8List bytes) =>
    ui.ImmutableBuffer.fromUint8List(
      kIsWeb ? Uint8List.fromList(bytes) : bytes,
    );

MemoryImage artworkImage(Uint8List bytes) =>
    kIsWeb ? _WebArtwork(bytes) : MemoryImage(bytes);

/// Keep the original atlas as the cache key. Copy only on a cache miss, never
/// once per card or on every frame while aiming.
final class _WebArtwork extends MemoryImage {
  const _WebArtwork(super.bytes);

  @override
  ImageStreamCompleter loadImage(
    MemoryImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: artworkBuffer(key.bytes).then((buffer) => decode(buffer)),
    scale: key.scale,
  );
}
