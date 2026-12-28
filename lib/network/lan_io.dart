import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../core/core.dart';
import '../deck/deck.dart';
import '../pack/kpack.dart';
import '../state/match_controller.dart';
import 'envelope.dart';
import 'room_protocol.dart';

part 'lan_relay.dart';

const lanAvailable = true;
const discoveryPort = 42715;
typedef LanListing = ({String address, String code, String rules});

Future<List<InternetAddress>> _interfaces() async {
  try {
    return [
      for (final nic in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: true,
      ))
        for (final address in nic.addresses)
          if (privateIPv4(address.address) && !address.isLoopback) address,
    ];
  } on SocketException {
    return [];
  }
}

/// Discovery is optional. The WebSocket listener is useful even on networks
/// which block broadcasts or when another process already owns the UDP port.
Future<List<LanListing>> discoverRooms({
  Duration window = const Duration(milliseconds: 950),
}) async {
  final found = <String, LanListing>{};
  final nonce = newKey().substring(0, 16);
  final packet = ascii.encode('LSC1? $nonce');
  Future<void> scan(InternetAddress source) async {
    RawDatagramSocket? socket;
    try {
      final s = socket = await RawDatagramSocket.bind(source, 0);
      s.writeEventsEnabled = false;
      s.broadcastEnabled = true;
      s.listen((event) {
        if (event != RawSocketEvent.read) return;
        final reply = s.receive();
        if (reply == null ||
            reply.port != discoveryPort ||
            reply.data.length > 128 ||
            !privateIPv4(reply.address.address) ||
            found.length >= 24) {
          return;
        }
        try {
          final parts = ascii.decode(reply.data).split(' ');
          if (parts.length != 5 ||
              parts[0] != 'LSC1!' ||
              parts[1] != nonce ||
              !hexHash.hasMatch(parts[4])) {
            return;
          }
          final code = invitation(parts[3]);
          final address = lanAddress('${reply.address.address}:${parts[2]}');
          if (!reply.address.isLoopback || !found.containsKey(code)) {
            found[code] = (address: address, code: code, rules: parts[4]);
          }
        } on FormatException {
          /* Ignore unrelated network packets. */
        }
      }, onError: (Object _) {});
      final destination = source.isLoopback
          ? source
          : InternetAddress('255.255.255.255');
      s.send(packet, destination, discoveryPort);
      await Future<void>.delayed(window);
    } on SocketException {
      // A VPN, a disappearing interface or a firewall may reject a broadcast.
    } finally {
      socket?.close();
    }
  }

  final hosts = await _interfaces();
  await Future.wait([
    for (final ip in [...hosts, InternetAddress.loopbackIPv4]) scan(ip),
  ]);
  return found.values.toList();
}

final class LanHost {
  LanHost._(this._http, this.ticket, this.addresses, KPack pack)
    : _relay = _Relay(pack, ticket);

  final RoomTicket ticket;
  final List<String> addresses;
  final HttpServer _http;
  final _Relay _relay;
  RawDatagramSocket? _beacon;
  bool get discoverable => _beacon != null;
  bool _closed = false;
  final _rate = _Rate();
  final _udpRate = _Rate();

  static Future<LanHost> start(KPack pack) async {
    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      0,
      backlog: 8,
    );
    server.idleTimeout = const Duration(seconds: 12);
    final addresses = [
      for (final host in await _interfaces()) '${host.address}:${server.port}',
    ];
    final ticket = RoomTicket.fresh(
      newInvitation(),
      address: '127.0.0.1:${server.port}',
    );
    final host = LanHost._(server, ticket, List.unmodifiable(addresses), pack);
    server.listen(host._accept, onError: (Object _) {});
    await host._announce();
    return host;
  }

  Future<void> _accept(HttpRequest request) async {
    final ip = request.connectionInfo?.remoteAddress.address;
    try {
      // Native sockets do not supply Origin. Browser pages must never be
      // allowed to connect to a local listener through an embedded script.
      if (_closed ||
          ip == null ||
          !privateIPv4(ip) ||
          request.headers['origin'] != null ||
          request.uri.path != ticket.uri.path ||
          request.uri.hasQuery ||
          !WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      if (_relay.full || !_rate.take()) {
        request.response.statusCode = HttpStatus.tooManyRequests;
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(
        request,
        compression: CompressionOptions.compressionOff,
      );
      if (_closed || _relay.full) {
        await socket.close();
      } else {
        _relay.attach(socket);
      }
    } catch (_) {
      // A cancelled upgrade must not terminate the listener.
    }
  }

  Future<void> _announce() async {
    try {
      final udp = _beacon = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      udp.writeEventsEnabled = false;
      udp.listen((event) {
        if (event != RawSocketEvent.read) return;
        final q = udp.receive();
        if (q == null ||
            !_relay.open ||
            q.data.length != 22 ||
            !privateIPv4(q.address.address) ||
            !_udpRate.take()) {
          return;
        }
        try {
          final text = ascii.decode(q.data);
          if (!RegExp(r'^LSC1\? [a-f0-9]{16}$').hasMatch(text)) return;
          final response =
              'LSC1! ${text.substring(6)} ${_http.port} ${ticket.code} ${_relay.pack.networkRulesHash}';
          udp.send(ascii.encode(response), q.address, q.port);
        } on FormatException {
          return;
        } on SocketException {
          return;
        }
      }, onError: (Object _) {});
    } on SocketException {
      _beacon?.close();
      _beacon = null;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _beacon?.close();
    await _relay.close();
    await _http.close(force: true);
  }
}
