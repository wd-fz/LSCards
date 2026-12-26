import 'dart:io';

import 'package:web_socket_channel/io.dart';

import 'room_protocol.dart';

IOWebSocketChannel openSocket(Uri uri) {
  if (uri.scheme == 'wss' && uri.host == publicHost) {
    return IOWebSocketChannel.connect(
      uri,
      connectTimeout: const Duration(seconds: 10),
    );
  }
  if (uri.scheme != 'ws' || !privateIPv4(uri.host)) {
    throw const FormatException('Invalid LAN server');
  }
  // LAN must work without a DNS server, HTTP proxy or Internet gateway.
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..findProxy = (_) => 'DIRECT';
  return IOWebSocketChannel(
    WebSocket.connect(
      uri.toString(),
      customClient: client,
    ).whenComplete(client.close),
  );
}
