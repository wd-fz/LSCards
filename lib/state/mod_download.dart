import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/engine/codec.dart';
import 'platform/mod_request.dart'
    if (dart.library.js_interop) 'platform/mod_request_web.dart';

/// Both endpoints serve the same files from /mods. Only change the backup
/// revision when publishing different archives. Old clients can still fetch
/// the exact bytes they know if Pages has moved on to a newer catalog.
enum FactionMod {
  china(
    'CN',
    '中国',
    130,
    4217001,
    '8fd4f7368894f31f91b6d0181f9e0e3a2892ef262bd5762cf54e365b006658cf',
  ),
  japan(
    'JP',
    '日本',
    47,
    1749345,
    '0578871b815baecf229f682660f3c64f83dcce603fcc251d982192a3c42c3ce9',
  );

  const FactionMod(
    this.code,
    this.title,
    this.collectible,
    this.size,
    this.sha,
  );
  final String code, title, sha;
  final int collectible, size;

  String get file => '$name.kpack';
  Uri get site => Uri.https('cards.wd-fz.org', '/mods/$file');
  Uri get repository => Uri.https(
    'raw.githubusercontent.com',
    '/wd-fz/LSCards/v1.17.2/mods/$file',
  );
}

/// One cancellable request per user action. No connections on app startup.
final class ModDownload {
  ModDownload(this.mod, {this.request = requestMod});
  final FactionMod mod;
  final Future<http.StreamedResponse> Function(Uri, Future<void>) request;
  Completer<void>? _abort;
  bool _cancelled = false;
  bool get cancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    _abort?.complete();
    _abort = null;
  }

  Future<Uint8List> fetch(void Function(int) progress) async {
    try {
      return await _read(mod.site, progress);
    } on Exception {
      if (_cancelled) rethrow;
      progress(0);
      return _read(mod.repository, progress);
    }
  }

  Future<Uint8List> _read(Uri url, void Function(int) progress) async {
    if (_cancelled) throw http.RequestAbortedException(url);
    final abort = _abort = Completer<void>();
    try {
      final response = await request(
        url,
        abort.future,
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', url);
      }
      if (response.contentLength != null &&
          response.contentLength != mod.size) {
        throw const FormatException('Unexpected mod size');
      }
      final bytes = Uint8List(mod.size);
      var used = 0;
      await response.stream
          .forEach((block) {
            if (abort.isCompleted) throw http.RequestAbortedException(url);
            final end = used + block.length;
            if (end > bytes.length) {
              throw const FormatException('Oversized mod');
            }
            bytes.setRange(used, end, block);
            used = end;
            progress(used);
          })
          .timeout(const Duration(seconds: 60));
      if (used != mod.size || hashBytes(bytes) != mod.sha) {
        throw const FormatException('Invalid mod download');
      }
      return bytes;
    } finally {
      if (!abort.isCompleted) abort.complete();
      _abort = null;
    }
  }
}
