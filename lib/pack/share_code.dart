import 'dart:convert';

import 'package:archive/archive.dart';

import '../core/engine/codec.dart';
import 'kpack.dart';

String compressCode(String prefix, Json body) {
  final compressed = const ZLibEncoder().encodeBytes(jsonBytes(body), level: 9);
  return '$prefix.${base64Url.encode(compressed).replaceAll('=', '')}';
}

Json expandCode(String prefix, String input, {int limit = 16384}) {
  final code = input.trim();
  if (!code.startsWith('$prefix.') || code.length > limit * 2) {
    throw const FormatException('Invalid share code');
  }
  try {
    final payload = code.substring(prefix.length + 1);
    final bytes = base64Url.decode(base64Url.normalize(payload));
    return asJson(
      readJson(
        const ZLibDecoder().decodeBytes(
          bytes,
          verify: true,
          maxOutputSize: limit,
        ),
        limit: limit,
      ),
    );
  } catch (_) {
    throw const FormatException('Damaged or oversized share code');
  }
}
