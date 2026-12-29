import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../pack/image_limits.dart';
import '../pack/official_catalog.dart';
import 'platform/mod_request.dart'
    if (dart.library.js_interop) 'platform/mod_request_web.dart';
import 'store.dart';

/// A download is tied to the signed release before any ZIP parsing or writes.
/// Keep an owned immutable copy so a caller cannot change it after validation.
final class OfficialDownload {
  OfficialDownload._(this.release, this.bytes);
  final OfficialVersion release;
  final Uint8List bytes;

  factory OfficialDownload.checked(OfficialVersion release, Uint8List input) {
    release.requireCompatible(download: true);
    final bytes = Uint8List.fromList(input).asUnmodifiableView();
    release.file.verify(bytes);
    return OfficialDownload._(release, bytes);
  }
}

/// No connection is opened at startup. Only the workshop asks for a catalog.
/// A fresh client per request allows a timeout to cancel an isolated transfer.
final class OfficialStore {
  OfficialStore(this._store, {http.Client Function()? createClient})
    : _client = createClient;
  static const cacheKey = 'official.catalog.v1';
  final LocalStore _store;
  final http.Client Function()? _client;
  OfficialCatalog? _accepted;
  bool _pagesAlias = false;
  bool get usingPagesAlias => _pagesAlias;
  Future<OfficialCatalog>? _refresh;

  Future<OfficialCatalog?> cached() async {
    if (_accepted != null) return _accepted;
    try {
      final raw = await _store.get(cacheKey);
      if (raw == null || raw.length > catalogLimit) return null;
      final catalog = await OfficialCatalog.verify(utf8.encode(raw));
      return _accepted ??= catalog;
    } catch (_) {
      // A damaged optional cache never hides valid installed files.
      return _accepted;
    }
  }

  Future<OfficialCatalog> refresh() => _refresh ??= _load().whenComplete(() {
    _refresh = null;
  });

  Future<OfficialCatalog> _load() async {
    final previous = await cached();
    final bytes = await _get('$officialOrigin/catalog.json', catalogLimit);
    final catalog = await OfficialCatalog.verify(bytes);
    catalog.requireSuccessorOf(previous);
    _accepted = catalog;
    try {
      await _store.put(cacheKey, utf8.decode(bytes));
    } catch (_) {
      // The signed release metadata needed offline is also in the shelf.
    }
    return catalog;
  }

  Future<Uint8List> screenshot(OfficialFile image) async {
    if (image.size > catalogLimit ||
        image.url != '$officialOrigin/images/${image.sha256}.webp') {
      throw OfficialIssue.invalidCatalog;
    }
    final bytes = await _get(image.url, image.size);
    image.verify(bytes);
    if (!allowsArtwork(bytes)) throw OfficialIssue.archive;
    return bytes;
  }

  Future<OfficialDownload> download(
    OfficialVersion version, {
    void Function(double fraction)? progress,
  }) async {
    version.requireCompatible(download: true);
    final file = version.file;
    final bytes = await _get(file.url, file.size, progress: progress);
    return OfficialDownload.checked(version, bytes);
  }

  Future<Uint8List> _get(
    String url,
    int limit, {
    void Function(double)? progress,
  }) async {
    final target = Uri.parse(url);
    if (target.origin != officialOrigin ||
        target.hasQuery ||
        target.hasFragment ||
        target.userInfo.isNotEmpty) {
      throw OfficialIssue.invalidCatalog;
    }
    // Both origins are aliases of the same static Pages deployment. Never
    // follow redirects or retry a signature, integrity or compatibility error.
    final alias = target.replace(host: 'lscards-mods.pages.dev');
    final catalog = target.path == '/catalog.json';
    if (_pagesAlias && !catalog) return _transfer(alias, limit, progress);
    try {
      final data = await _transfer(target, limit, progress);
      if (catalog) _pagesAlias = false;
      return data;
    } on OfficialIssue catch (error) {
      if (error != OfficialIssue.network) rethrow;
      final data = await _transfer(alias, limit, progress);
      if (catalog) _pagesAlias = true;
      return data;
    }
  }

  Future<Uint8List> _transfer(
    Uri target,
    int limit,
    void Function(double)? progress,
  ) async {
    final client = _client?.call();
    const timeout = Duration(seconds: 18);
    final abort = Completer<void>();
    final total = Timer(const Duration(minutes: 3), abort.complete);
    try {
      // The standard and legacy workflows share the same native HTTP /
      // browser Fetch implementation, including cancellation and redirects.
      final pending = client == null
          ? requestMod(target, abort.future)
          : client.send(
              http.AbortableRequest('GET', target, abortTrigger: abort.future)
                ..followRedirects = false,
            );
      final response = await pending.timeout(timeout);
      final mime = response.headers['content-type']?.split(';').first;
      if (response.statusCode != 200 ||
          response.isRedirect ||
          (target.path == '/catalog.json' &&
              mime != null &&
              mime != 'application/json')) {
        throw OfficialIssue.network;
      }
      final data = BytesBuilder(copy: false);
      var last = -1;
      final stream = response.stream.timeout(
        timeout,
        onTimeout: (sink) {
          if (!abort.isCompleted) abort.complete();
          sink.addError(OfficialIssue.network);
          sink.close();
        },
      );
      await for (final chunk in stream) {
        if (data.length + chunk.length > limit) throw OfficialIssue.length;
        data.add(chunk);
        final percent = data.length * 100 ~/ limit;
        if (last != percent) {
          progress?.call(data.length / limit);
          last = percent;
        }
      }
      return data.takeBytes();
    } on OfficialIssue {
      rethrow;
    } catch (_) {
      throw OfficialIssue.network;
    } finally {
      total.cancel();
      if (!abort.isCompleted) abort.complete();
      client?.close();
    }
  }
}
