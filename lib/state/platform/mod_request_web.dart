import 'dart:async';
import 'dart:js_interop';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

// Fetch a bodyless GET directly. The full Flutter Wasm build traps in
// ByteStream.toBytes when BrowserClient buffers an empty request body.
Future<http.StreamedResponse> requestMod(Uri url, Future<void> stop) async {
  final controller = web.AbortController();
  unawaited(stop.whenComplete(() => controller.abort()));
  try {
    final response = await web.window
        .fetch(
          url.toString().toJS,
          web.RequestInit(
            method: 'GET',
            signal: controller.signal,
            credentials: 'omit',
            redirect: 'error',
          ),
        )
        .toDart;
    return http.StreamedResponse(
      _chunks(response, url),
      response.status,
      isRedirect: response.redirected,
      headers: {'content-type': ?response.headers.get('content-type')},
      contentLength: int.tryParse(response.headers.get('content-length') ?? ''),
    );
  } catch (_) {
    throw http.ClientException('Mod request failed', url);
  }
}

Stream<List<int>> _chunks(web.Response response, Uri url) async* {
  final body = response.body;
  if (body == null) throw http.ClientException('Missing mod data', url);
  final reader = body.getReader() as web.ReadableStreamDefaultReader;
  try {
    while (true) {
      final chunk = await reader.read().toDart;
      if (chunk.done) return;
      yield (chunk.value as JSUint8Array).toDart;
    }
  } catch (_) {
    throw http.ClientException('Interrupted mod download', url);
  } finally {
    reader.releaseLock();
  }
}
