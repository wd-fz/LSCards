// Native side of the release-browser test. Test certificates are trusted only
// by this standalone process and only on loopback. stdout is a private pipe.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/network/room_client.dart';
import 'package:lscards/network/room_protocol.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/friend_vault.dart';
import 'package:lscards/state/store.dart';
import 'package:web_socket_channel/io.dart';

Future<void> main(List<String> args) async {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final vault = FriendVault(MemoryStore(), pack);
  final local = args.length == 2;
  final trust = local
      ? (SecurityContext(withTrustedRoots: false)
          ..setTrustedCertificates(args.first))
      : null;
  final ticket = RoomTicket.fresh(newInvitation());
  final room = RoomClient(
    pack,
    vault,
    ticket,
    Admission.create,
    dial: local
        ? (uri) {
            final client = HttpClient(context: trust)
              ..findProxy = (_) => 'DIRECT';
            return IOWebSocketChannel(
              WebSocket.connect(
                uri
                    .replace(host: '127.0.0.1', port: int.parse(args.last))
                    .toString(),
                customClient: client,
              ).whenComplete(client.close),
            );
          }
        : null,
  );
  Future<void> until(bool Function() done) async {
    if (!done()) {
      await room.changes
          .firstWhere(
            (_) =>
                done() ||
                room.status == RoomStatus.failed ||
                room.status == RoomStatus.offline,
          )
          .timeout(const Duration(seconds: 60));
    }
    if (!done()) throw StateError('${room.status} ${room.problem}');
  }

  try {
    await room.connect();
    await until(() => room.status == RoomStatus.lobby);
    room.setReady(Deck.starter(pack.rules, 'ridge', pack.name('ridge')));
    stdout.writeln(ticket.code);
    var lastReported = 0;
    await for (final command
        in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
      switch (command) {
        case 'start':
          await until(() => room.canStart);
          room.start();
          await until(() => room.live);
        case 'ready':
          // The browser may see a commit before the native TCP connection.
          await until(() => room.live && room.sequence > lastReported);
        case 'act':
          await until(() => room.live && room.session!.canInput);
          final action = room.sequence < 2 ? Mulligan([0]) : const EndTurn();
          final result = await room.session!.submit(action);
          if (!result.accepted) throw StateError('Rejected move');
        case 'finished':
          await until(() => room.session?.finished == true);
          if (room.session!.review().winner != Side.a) {
            throw StateError('Unexpected result');
          }
        case 'again':
          final round = room.round;
          room.again(true);
          await until(() => room.live && room.round > round);
        case 'resign':
          final result = await room.session!.submit(const Resign());
          if (!result.accepted) throw StateError('Rejected concession');
        case 'exit':
          return;
        default:
          throw StateError('Unknown probe instruction');
      }
      lastReported = room.sequence;
      stdout.writeln(
        jsonEncode({
          'round': room.round,
          'seq': room.sequence,
          'active': room.session?.active.name,
          'hash': room.stateHash,
          'winner': room.session?.finished == true
              ? room.session!.review().winner?.name
              : null,
        }),
      );
    }
  } finally {
    await room.close(leave: true);
  }
}
