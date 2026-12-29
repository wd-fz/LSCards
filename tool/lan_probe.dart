// Run through tool/test_lan_offline.sh. The two processes share no session,
// isolate, storage or Internet route. Only the manual case receives an invite.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/network/lan.dart';
import 'package:lscards/network/room_client.dart';
import 'package:lscards/network/room_protocol.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/friend_vault.dart';
import 'package:lscards/state/store.dart';

Future<void> until(RoomClient client, bool Function() done) async {
  if (!done()) {
    await client.changes
        .firstWhere(
          (_) =>
              done() ||
              client.status == RoomStatus.failed ||
              client.status == RoomStatus.offline,
        )
        .timeout(const Duration(seconds: 18));
  }
  if (!done()) throw StateError('${client.status} ${client.problem}');
}

Future<void> main(List<String> args) async {
  final host = args.first == 'host';
  final manual = args[1] == 'manual';
  final folder = args[2];
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final vault = FriendVault(MemoryStore(), pack);
  final server = host ? await LanHost.start(pack) : null;
  final share = File('$folder/invite');
  final RoomTicket ticket;
  if (host) {
    ticket = server!.ticket;
  } else if (manual) {
    final info = asJson(jsonDecode(await share.readAsString()));
    ticket = RoomTicket.fresh(
      info['code'] as String,
      address: info['address'] as String,
    );
  } else {
    final room = (await discoverRooms()).single;
    if (room.rules != pack.networkRulesHash ||
        room.address.split(':').first != '192.168.72.1') {
      throw StateError('Wrong room');
    }
    ticket = RoomTicket.fresh(room.code, address: room.address);
  }
  var c = RoomClient(
    pack,
    vault,
    ticket,
    host ? Admission.create : Admission.join,
  );
  try {
    await c.connect();
    await until(c, () => c.status == RoomStatus.lobby);
    if (host) {
      if (manual) {
        await share.writeAsString(
          jsonEncode({
            'code': displayCode(ticket.code),
            'address': server!.addresses.single,
          }),
        );
      }
      await File('$folder/ready').create();
    }
    final faction = host ? 'tide' : 'ridge';
    c.setReady(Deck.starter(pack.rules, faction, pack.name(faction)));
    if (host) {
      await until(c, () => c.canStart);
      c.start();
    }
    while (c.sequence < 6) {
      await until(c, () => c.sequence >= 6 || c.live && c.session!.canInput);
      if (c.sequence >= 6) break;
      final update = await c.session!.submit(
        c.sequence < 2 ? Mulligan([0]) : const EndTurn(),
      );
      if (!update.accepted) throw StateError('Rejected action');
    }
    if (!host) {
      final hash = c.stateHash;
      await c.close();
      c = RoomClient(
        pack,
        vault,
        (await vault.tickets()).single,
        Admission.resume,
      );
      await c.connect();
      await until(c, () => c.live);
      if (c.stateHash != hash || c.sequence != 6) {
        throw StateError('Rejoin failed');
      }
      await c.session!.submit(const Resign());
    }
    await until(c, () => c.session?.finished == true);
    if (c.sequence != 7 || c.session!.review().winner != Side.a) {
      throw StateError('Unexpected outcome');
    }
    stdout.writeln(c.stateHash);
  } finally {
    await c.close();
    await server?.close();
  }
}
