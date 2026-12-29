import 'dart:async';

import 'package:http/http.dart' as http;

Future<http.StreamedResponse> requestMod(Uri url, Future<void> stop) {
  final client = http.Client();
  unawaited(stop.whenComplete(client.close));
  return client.send(
    http.AbortableRequest('GET', url, abortTrigger: stop)
      ..followRedirects = false,
  );
}
