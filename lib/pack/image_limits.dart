import 'dart:typed_data';

/// Reject oversized rasters before invoking a browser codec. On the web the
/// Flutter size callback can occur only after decoding a complete first frame.
/// This is a header check, not a replacement for actually decoding the file.
bool allowsArtwork(Uint8List bytes) {
  if (bytes.length < 10 || bytes.length > 8 * 1024 * 1024) return false;
  final data = ByteData.sublistView(bytes);
  bool fits(int w, int h) =>
      w > 0 && h > 0 && w <= 8192 && h <= 8192 && w * h <= 16 * 1024 * 1024;

  if (data.getUint32(0) == 0x89504e47) {
    return bytes.length >= 24 &&
        data.getUint32(4) == 0x0d0a1a0a &&
        data.getUint32(12) == 0x49484452 &&
        fits(data.getUint32(16), data.getUint32(20));
  }

  if (data.getUint32(0) == 0x52494646 &&
      bytes.length >= 25 &&
      data.getUint32(8) == 0x57454250) {
    int read24(int i) =>
        data.getUint16(i, Endian.little) | (bytes[i + 2] << 16);
    switch (data.getUint32(12)) {
      case 0x56503858: // VP8X
        return bytes.length >= 30 && fits(read24(24) + 1, read24(27) + 1);
      case 0x5650384c: // VP8L
        final dims = data.getUint32(21, Endian.little);
        return bytes[20] == 0x2f &&
            fits((dims & 0x3fff) + 1, ((dims >>> 14) & 0x3fff) + 1);
      case 0x56503820: // VP8
        return bytes.length >= 30 &&
            fits(
              data.getUint16(26, Endian.little) & 0x3fff,
              data.getUint16(28, Endian.little) & 0x3fff,
            );
    }
  }

  // JPEG metadata can precede the frame header. Skip each length-prefixed
  // segment and stop at the first scan instead of searching compressed data.
  if (data.getUint16(0) == 0xffd8) {
    var i = 2;
    while (i + 3 < bytes.length && bytes[i] == 0xff) {
      while (i < bytes.length && bytes[i] == 0xff) {
        i++;
      }
      if (i + 2 >= bytes.length) return false;
      final marker = bytes[i++];
      if (marker == 0xda || marker == 0xd9) return false;
      if (marker == 1 || (marker >= 0xd0 && marker <= 0xd7)) continue;
      final length = data.getUint16(i);
      if (length < 2 || i + length > bytes.length) return false;
      if (marker >= 0xc0 &&
          marker <= 0xcf &&
          marker != 0xc4 &&
          marker != 0xc8 &&
          marker != 0xcc) {
        return length >= 8 &&
            fits(data.getUint16(i + 5), data.getUint16(i + 3));
      }
      i += length;
    }
  }
  return false;
}
