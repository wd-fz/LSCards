import 'dart:convert';
import 'dart:math';

import '../core/core.dart';
import '../pack/kpack.dart';
import 'envelope.dart';

const roomProtocol = 1;
const publicHost = 'lscards-api.wd-fz.org';
const maxMoves = 4096;
const maxFrameBytes = 8192;
const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
final _random = Random.secure();
final hexHash = RegExp(r'^[0-9a-f]{64}$');

String newInvitation() =>
    List.generate(10, (_) => _alphabet[_random.nextInt(32)]).join();
String newKey() => List.generate(
  32,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String digestOf(String text) => hashBytes(utf8.encode(text));

String invitation(String text) {
  final normalized = text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (normalized.length != 10 ||
      !normalized.split('').every(_alphabet.contains)) {
    throw const FormatException('code');
  }
  return normalized;
}

String displayCode(String code) =>
    '${code.substring(0, 5)}-${code.substring(5)}';

/// Never allow a typed LAN destination to become an arbitrary remote WS URL.
bool privateIPv4(String host) {
  final n = host.split('.').map(int.tryParse).toList();
  if (n.length != 4 ||
      n.any((x) => x == null || x < 0 || x > 255) ||
      n.join('.') != host) {
    return false;
  }
  final a = n[0]!, b = n[1]!;
  return a == 10 ||
      a == 127 ||
      a == 192 && b == 168 ||
      a == 172 && b >= 16 && b <= 31 ||
      a == 169 && b == 254 ||
      a == 100 && b >= 64 && b <= 127;
}

String lanAddress(String input) {
  final parts = input.trim().split(':');
  final port = int.tryParse(parts.last);
  if (parts.length != 2 ||
      !privateIPv4(parts.first) ||
      port == null ||
      port < 1 ||
      port > 65535) {
    throw const FormatException('address');
  }
  return '${parts.first}:$port';
}

enum Admission { create, join, resume }

typedef OpeningLock = ({int round, String matchId, Mulligan choice});

/// A ticket belongs to the device. Only the short invitation may be shared.
/// A LAN ticket never supplies a URL for a public connection (or vice versa).
final class RoomTicket {
  RoomTicket._(this.code, this._key, this.address, this.seat, [this.opening]);
  final OpeningLock? opening;

  RoomTicket withOpening(OpeningLock? value) =>
      RoomTicket._(code, _key, address, seat, value);
  factory RoomTicket.fresh(String code, {String? address}) => RoomTicket._(
    invitation(code),
    newKey(),
    address == null ? null : lanAddress(address),
    null,
  );

  final String code;
  final String _key;
  final String? address;
  final Side? seat;
  bool get local => address != null;
  Uri get uri {
    final path = '/v1/rooms/${digestOf(code)}';
    return local
        ? Uri.parse('ws://$address$path')
        : Uri(scheme: 'wss', host: publicHost, path: path);
  }

  RoomTicket bind(Side seat) =>
      RoomTicket._(code, _key, address, seat, opening);

  Json authenticate(Admission op, KPack pack) => {
    't': 'open',
    'v': roomProtocol,
    'op': op.name,
    'code': code,
    'key': _key,
    'protocol': protocolVersion,
    'rulesRevision': battleRulesRevision,
    'rulesHash': pack.networkRulesHash,
    'cosmeticHash': pack.cosmeticHash,
  };

  Json forLocalStorage() => {
    'code': code,
    'key': _key,
    'address': ?address,
    'seat': seat!.name,
    if (opening case final lock?)
      'opening': {
        'round': lock.round,
        'matchId': lock.matchId,
        'indices': lock.choice.indices,
      },
  };
  factory RoomTicket.restore(Json data) {
    final secret = data['key'] as String;
    if (!hexHash.hasMatch(secret)) throw const FormatException('key');
    OpeningLock? lock;
    if (data['opening']
        case {
          'round': int round,
          'matchId': String matchId,
          'indices': List<Object?> indices,
        }
        when indices.length <= 10 && indices.every((i) => i is int)) {
      lock = (
        round: round,
        matchId: matchId,
        choice: Mulligan(indices.cast<int>()),
      );
    }
    return RoomTicket._(
      invitation(data['code'] as String),
      secret,
      data['address'] == null ? null : lanAddress(data['address'] as String),
      Side.values.byName(data['seat'] as String),
      lock,
    );
  }
}

typedef Outcome = ({String hash, Side active, Side? winner});
Json outcomeJson(Outcome result) => {
  'hash': result.hash,
  'active': result.active.name,
  'winner': result.winner?.name,
};
Outcome readOutcome(Json data) {
  final hash = data['hash'] as String;
  if (!hexHash.hasMatch(hash)) throw const FormatException('hash');
  return (
    hash: hash,
    active: Side.values.byName(data['active'] as String),
    winner: enumOrNull(Side.values, data['winner']),
  );
}

ActionEnvelope readEnvelope(Object? raw) {
  final data = asJson(raw);
  final envelope = ActionEnvelope.fromJson(data);
  if (canonicalJson(data) != canonicalJson(envelope.toJson())) {
    throw const FormatException('envelope');
  }
  return envelope;
}
