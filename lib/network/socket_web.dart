import 'package:web_socket_channel/web_socket_channel.dart';

import 'room_protocol.dart';

WebSocketChannel openSocket(Uri uri) {
  if (uri.scheme != 'wss' ||
      uri.host != publicHost ||
      uri.hasPort && uri.port != 443) {
    throw const FormatException('Public WSS required');
  }
  return WebSocketChannel.connect(uri);
}
