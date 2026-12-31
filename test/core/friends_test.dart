import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/network/lan.dart';
import 'package:lscards/network/room_client.dart';
import 'package:lscards/network/room_protocol.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/friend_vault.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../tool/bundled_pack.dart';
import '../../tool/test_archives.dart' show testArchive;

part 'friends_recovery.dart';

Future<void> waitFor(RoomClient c, bool Function() done) async {
  if (!done()) {
    await c.changes
        .firstWhere(
          (_) =>
              done() ||
              c.status == RoomStatus.failed ||
              c.status == RoomStatus.offline,
        )
        .timeout(
          const Duration(seconds: 8),
          onTimeout: () => fail('Timed out at ${c.status} / ${c.problem}'),
        );
  }
  expect(done(), isTrue, reason: '${c.status} / ${c.problem}');
}

Future<void> exercise(
  KPack pack,
  RoomTicket aTicket,
  RoomTicket bTicket,
  WebSocketChannel Function(Uri)? dial, {
  KPack? otherPack,
  String hostNation = 'tide',
  String guestNation = 'ridge',
}) async {
  final storage = MemoryStore();
  final isolated = BattleVault(storage, pack);
  Deck deck(String id) {
    final faction = pack.rules.factions.containsKey(id)
        ? id
        : pack.rules.mainFactions.first.id;
    return Deck.starter(pack.rules, faction, pack.name(faction));
  }

  final local = MatchController.start(
    pack,
    Lineup(a: deck(hostNation), b: deck(guestNation), seed: 9),
  );
  await isolated.save(local);
  addTearDown(local.close);
  final aVault = FriendVault(storage, pack);
  final guest = otherPack ?? pack;
  expect(guest.networkRulesHash, pack.networkRulesHash);
  final bVault = FriendVault(MemoryStore(), guest);
  final art = guest.change({
    for (final path in guest.files.keys.where(
      (p) => p.startsWith('assets/art/'),
    ))
      path: null,
  });

  RoomClient peer(KPack p, FriendVault v, RoomTicket ticket, Admission op) {
    final c = RoomClient(p, v, ticket, op, dial: dial, autoRetry: false);
    addTearDown(() => c.close(leave: true));
    unawaited(c.connect());
    return c;
  }

  final a = peer(pack, aVault, aTicket, Admission.create);
  await waitFor(a, () => a.status == RoomStatus.lobby);
  if (aTicket.local) {
    final rooms = await discoverRooms();
    expect(
      rooms.any(
        (r) =>
            r.code == aTicket.code &&
            r.rules == pack.networkRulesHash &&
            r.address.split(':').last == aTicket.uri.port.toString(),
      ),
      isTrue,
    );
  }
  var b = peer(art, bVault, bTicket, Admission.join);
  await waitFor(b, () => b.status == RoomStatus.lobby);
  expect(a.seat, Side.a);
  expect(b.seat, Side.b);
  expect(b.different, isTrue);
  a.setReady(deck(hostNation));
  b.setReady(deck(guestNation));
  await waitFor(a, () => a.canStart);
  b.setReady(null);
  await waitFor(a, () => !a.canStart);
  b.setReady(deck(guestNation));
  await waitFor(a, () => a.canStart);
  a.start();
  await waitFor(a, () => a.live);
  await waitFor(b, () => b.live);
  final first = a.session!.active;
  RoomClient acting() => a.session!.active == Side.a ? a : b;
  RoomClient waiting() => a.session!.active == Side.b ? a : b;
  Future<void> play(GameAction action, {bool offTurn = false}) async {
    final player = offTurn ? waiting() : acting();
    final passive = offTurn ? acting() : waiting();
    final sequence = a.sequence;
    expect(waiting().session!.botTurn, isFalse);
    expect(waiting().session!.canInput, sequence == 0);
    expect(acting().session!.canInput, isTrue);
    expect(player.session!.view!.side, player.seat);
    final pending = player.session!.submit(action);
    expect(player.sequence, sequence);
    final update = await pending.timeout(const Duration(seconds: 6));
    expect(
      update.accepted,
      isTrue,
      reason: '${update.error} ${player.problem}',
    );
    await waitFor(passive, () => passive.sequence == sequence + 1);
    expect(a.stateHash, b.stateHash);
    expect(a.sequence, b.sequence);
  }

  expect(a.stateHash, b.stateHash);
  final other = waiting();
  expect(other.session!.view!.canAct, isTrue);
  expect(other.session!.view!.legal.whereType<Mulligan>(), isNotEmpty);
  for (final illegal in [
    Mulligan([0, 0]),
    Mulligan([99]),
    const EndTurn(),
  ]) {
    expect((await other.session!.submit(illegal)).accepted, isFalse);
  }
  final staged = await other.session!.submit(Mulligan([1, 3]));
  expect(staged.queued, isTrue);
  expect(other.session!.canInput, isFalse);
  expect(other.session!.openingConfirmed, isTrue);
  await expectLater(other.session!.submit(Mulligan()), throwsStateError);
  expect(other.sequence, 0);
  final beforeOpening = a.stateHash;
  // Reconnect with the pending choice before either move was committed.
  await b.close();
  await waitFor(a, () => a.status == RoomStatus.waiting);
  b = peer(art, bVault, (await bVault.tickets()).single, Admission.resume);
  await waitFor(b, () => b.live);
  await waitFor(a, () => a.live);
  expect(waiting().session!.openingConfirmed, isTrue);
  expect(acting().session!.canInput, isTrue);
  expect(a.stateHash, beforeOpening);
  expect(b.stateHash, beforeOpening);
  expect((await acting().session!.submit(Mulligan([0]))).accepted, isTrue);
  await waitFor(a, () => a.sequence == 2);
  await waitFor(b, () => b.sequence == 2);
  expect(a.ticket.opening, isNull);
  expect(b.ticket.opening, isNull);
  expect(a.stateHash, b.stateHash);
  expect(acting().seat, first);
  final bad = await acting().session!.submit(const Play(999));
  expect(bad.accepted, isFalse);
  expect(a.sequence, 2);
  for (var turn = 0; turn < 4; turn++) {
    final hand = acting().session!.view!.legal.whereType<Play>();
    if (hand.isNotEmpty) await play(hand.first);
    await play(const EndTurn());
  }
  final saved = b.stateHash;
  await b.close();
  await waitFor(a, () => a.status == RoomStatus.waiting);
  final ticket = (await bVault.tickets()).single;
  b = peer(art, bVault, ticket, Admission.resume);
  await waitFor(b, () => b.live);
  await waitFor(a, () => a.live);
  expect(a.stateHash, saved);
  expect(b.stateHash, saved);
  final winner = acting().seat;
  await play(const Resign(), offTurn: true);
  expect(a.session!.review().winner, winner);
  expect(b.session!.review().winner, winner);
  await waitFor(a, () => a.session!.finished);
  expect(a.betweenRounds && b.betweenRounds, isTrue);
  final original = a.stateHash;
  final nextA = deck(guestNation).copyWith(name: '新编队');
  final nextB = deck(hostNation).copyWith(name: '增援');
  expect(a.canSwap && b.canSwap, isTrue);
  a.again(true, deck: nextA);
  await waitFor(b, () => b.votes.contains(Side.a));
  expect(b.ready[Side.a], nextA.faction);
  expect(b.selected, isNull);
  await waitFor(a, () => a.selected?.name == nextA.name);
  a.resync();
  await waitFor(a, () => a.live);
  expect(a.selected?.name, nextA.name);
  expect(a.roundDeck?.faction, deck(hostNation).faction);
  expect(a.stateHash, original);
  a.again(false);
  await waitFor(b, () => b.votes.isEmpty);
  await waitFor(a, () => a.selected == null);
  expect(b.ready[Side.a], isNull);
  a.again(true, deck: nextA);
  await waitFor(b, () => b.votes.contains(Side.a));
  b.again(true, deck: nextB);
  await waitFor(a, () => a.live && a.round == 2);
  await waitFor(b, () => b.live && b.round == 2);
  expect(b.session!.active, first.other);
  expect(a.session!.view!.me.faction, nextA.faction);
  expect(b.session!.view!.me.faction, nextB.faction);
  expect(a.roundDeck?.name, nextA.name);
  expect(b.roundDeck?.name, nextB.name);
  expect(a.betweenRounds || b.betweenRounds, isFalse);
  expect(a.selected, isNull);
  expect(a.votes, isEmpty);
  expect(b.sequence, 0);
  expect(waiting().session!.openingConfirmed, isFalse);
  await play(Mulligan());
  expect(waiting().session!.openingConfirmed, isTrue);
  expect(acting().session!.openingConfirmed, isFalse);
  await play(Mulligan());
  await play(const Resign());
  await b.close(leave: true);
  await a.close(leave: true);
  final sheet = await aVault.stats();
  expect(sheet.recent.length, 2);
  expect((await bVault.stats()).wins, sheet.losses);
  final replay = ReplayTimeline.verify(
    pack,
    MatchLog.decode(sheet.recent.last.code),
  );
  expect(replay.winner, winner);
  expect((await isolated.pending())!.finalHash, local.stateHash);
  expect((await isolated.stats()).recent, isEmpty);
  expect(await aVault.tickets(), isEmpty);
  expect(await bVault.tickets(), isEmpty);
}

void main() {
  late KPack pack;
  setUpAll(() {
    pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  });
  test(
    'public room has a WSS-only URL without the invitation or credential',
    () {
      final code = newInvitation();
      final fresh = RoomTicket.fresh(displayCode(code).toLowerCase());
      expect(fresh.uri.scheme, 'wss');
      expect(fresh.uri.host, publicHost);
      expect(fresh.uri.toString(), isNot(contains(code)));
      expect(fresh.uri.hasQuery, isFalse);
      expect(fresh.code, code);
      for (final bad in [
        'https://test.org',
        '1.2.3.4:6789',
        '127.0.0.1:0',
        '10.0.0.1:80/suffix',
        '192.168.1.256:80',
        '10.1.1.02:22',
        '127.0.0.1:99999',
      ]) {
        expect(
          () => RoomTicket.fresh(code, address: bad),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'offline LAN • discovery, manual address, reconnect and rematch',
    () async {
      final host = await LanHost.start(pack);
      addTearDown(host.close);
      expect(host.discoverable, isTrue);
      final ticket = RoomTicket.fresh(
        host.ticket.code,
        address: host.ticket.address,
      );
      await exercise(pack, host.ticket, ticket, null);
    },
  );
  late final mod = KPack.decode(
    pack
        .newMod(
          const ModProfile(id: 'seas', title: '临海行动'),
          const FactionProfile(
            id: 'cape',
            title: '群岛',
            color: 0x218683,
            headquarters: '晨曦港',
          ),
          template: 'tide',
          starter: true,
        )
        .encode(),
  );
  test('custom faction • different rules blocked and matching mod can play over LAN', () async {
    final host = await LanHost.start(mod);
    addTearDown(host.close);
    final guest = RoomTicket.fresh(
      host.ticket.code,
      address: host.ticket.address,
    );
    final wrong = RoomClient(
      pack,
      FriendVault(MemoryStore(), pack),
      guest,
      Admission.join,
      autoRetry: false,
    );
    addTearDown(wrong.close);
    await wrong.connect();
    await waitFor(wrong, () => wrong.status == RoomStatus.failed);
    expect(wrong.problem, 'pack');
    await exercise(mod, host.ticket, guest, null);
  });
  late final china = pack.withMod(
    KPack.decode(testArchive('mods/china.kpack').readAsBytesSync()),
  );

  Future<void> checkPk36Room(Uri? worker) async {
    final host = worker == null ? await LanHost.start(china) : null;
    if (host != null) addTearDown(host.close);
    final owner = host?.ticket ?? RoomTicket.fresh(newInvitation());
    final guest = RoomTicket.fresh(owner.code, address: owner.address);
    Uri endpoint(Uri uri) => worker?.replace(path: uri.path) ?? uri;
    final first = RoomClient(
      china,
      FriendVault(MemoryStore(), china),
      owner,
      Admission.create,
      dial: (uri) => IOWebSocketChannel.connect(endpoint(uri)),
      autoRetry: false,
    );
    addTearDown(first.close);
    await first.connect();
    await waitFor(first, () => first.status == RoomStatus.lobby);

    // Exact same China archive, differing only by the legacy engine digest.
    final old = await WebSocket.connect(endpoint(guest.uri).toString());
    addTearDown(old.close);
    old.add(
      jsonEncode({
        ...guest.authenticate(Admission.join, china),
        'rulesHash': china.rulesHash,
      }),
    );
    final rejection = asJson(
      jsonDecode(await old.first.timeout(const Duration(seconds: 8)) as String),
    );
    expect(rejection['t'], 'error');
    expect(rejection['code'], 'pack');
    await old.close();
    await first.close(leave: true);

    // Matched clients still reconnect, rematch and verify each other's log.
    final matchedHost = worker == null ? await LanHost.start(china) : null;
    if (matchedHost != null) addTearDown(matchedHost.close);
    final matched = matchedHost?.ticket ?? RoomTicket.fresh(newInvitation());
    await exercise(
      china,
      matched,
      RoomTicket.fresh(matched.code, address: matched.address),
      worker == null
          ? null
          : (uri) => IOWebSocketChannel.connect(endpoint(uri)),
    );
  }

  test('PK36 rules digest rejects pre-fix China peers over LAN', () async {
    await checkPk36Room(null);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test(
    'failed public upgrade leaves offline modes usable and saves untouched',
    () async {
      final store = MemoryStore();
      final journal = FriendVault(store, pack);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response.statusCode = 503;
        unawaited(req.response.close());
      });
      final cloud = RoomClient(
        pack,
        journal,
        RoomTicket.fresh(newInvitation()),
        Admission.create,
        dial: (uri) => IOWebSocketChannel.connect(
          uri.replace(scheme: 'ws', host: '127.0.0.1', port: server.port),
        ),
      );
      addTearDown(cloud.close);
      await cloud.connect();
      await waitFor(cloud, () => cloud.status == RoomStatus.offline);
      expect(await journal.tickets(), isEmpty);
      final local = BattleVault(store, pack);
      final deck = Deck.starter(pack.rules, 'tide', '本地');
      final game = MatchController.start(
        pack,
        Lineup(a: deck, b: deck, seed: 12),
      );
      addTearDown(game.close);
      expect((await game.dispatch(game.active, Mulligan())).accepted, isTrue);
      await local.save(game);
      expect((await local.pending())!.finalHash, game.stateHash);
      final server2 = await LanHost.start(pack);
      addTearDown(server2.close);
      final room = RoomClient(pack, journal, server2.ticket, Admission.create);
      addTearDown(room.close);
      await room.connect();
      await waitFor(room, () => room.status == RoomStatus.lobby);
    },
  );
  test(
    'identical mod copies have independent tickets, replays and scores',
    () async {
      final storage = MemoryStore();
      final first = ModStore(storage, 'one');
      final second = ModStore(storage, 'two');
      final left = FriendVault(first, pack);
      final right = FriendVault(second, pack);
      final unmodded = FriendVault(storage, pack);
      final desktop = BattleVault(first, pack);
      final code = newInvitation();
      final a = RoomTicket.fresh(code).bind(Side.a);
      final b = RoomTicket.fresh(code).bind(Side.b);
      for (var i = 0; i < 7; i++) {
        await left.remember(RoomTicket.fresh(newInvitation()).bind(Side.a));
      }
      await left.remember(a);
      await right.remember(b);
      expect((await left.tickets()).length, 6);
      expect((await left.tickets()).first.seat, Side.a);
      expect((await right.tickets()).single.seat, Side.b);
      expect(await unmodded.tickets(), isEmpty);

      final deck = Deck.starter(pack.rules, 'tide', '联队');
      final game = MatchController.start(
        pack,
        Lineup(a: deck, b: deck, seed: 42, mode: MatchMode.online),
      );
      addTearDown(game.close);
      await expectLater(desktop.save(game), throwsStateError);
      expect((await game.dispatch(Side.b, const Resign())).accepted, isTrue);
      await left.finish(game, a);
      await left.finish(game, a);
      await right.finish(game, b);
      final sheet = await left.stats();
      expect(sheet.wins, 1);
      expect(sheet.recent.single.won, isTrue);
      expect((await right.stats()).losses, 1);
      expect((await unmodded.stats()).recent, isEmpty);
      expect((await desktop.stats()).recent, isEmpty);
      expect(await desktop.pending(), isNull);
      final log = jsonEncode(
        MatchLog.decode(sheet.recent.single.code).toJson(),
      );
      expect(log, isNot(contains(code)));
      for (final ticket in [a, b]) {
        expect(log, isNot(contains(ticket.forLocalStorage()['key'])));
      }
      await first.purge();
      expect(await left.tickets(), isEmpty);
      expect((await left.stats()).recent, isEmpty);
      expect((await right.tickets()).single.code, code);
      expect((await right.stats()).recent.single.won, isFalse);
    },
  );
  final url = Platform.environment['LSCARDS_WORKER'];
  _recoveryTests(() => pack, url);
  for (final endpoint in [null, if (url != null) Uri.parse(url)]) {
    test(
      'two mods in reverse order, reconnect and swap decks over ${endpoint == null ? "LAN" : "Worker"}',
      () async {
        KPack load(String slug) => KPack.decode(
          testArchive('docs/examples/$slug.kpack').readAsBytesSync(),
        );
        final first = pack.withMods([load('buoy'), load('relay')]);
        final second = pack.withMods([load('relay'), load('buoy')]);
        final host = endpoint == null ? await LanHost.start(first) : null;
        if (host != null) addTearDown(host.close);
        final ticket = host?.ticket ?? RoomTicket.fresh(newInvitation());
        await exercise(
          first,
          ticket,
          RoomTicket.fresh(ticket.code, address: ticket.address),
          endpoint == null
              ? null
              : (uri) => IOWebSocketChannel.connect(
                  endpoint.replace(path: uri.path),
                ),
          otherPack: second,
          hostNation: 'relay',
          guestNation: 'buoy',
        );
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );
  }
  if (url != null) {
    test('PK36 rules digest rejects pre-fix China peers over Worker', () async {
      await checkPk36Room(Uri.parse(url));
    }, timeout: const Timeout(Duration(seconds: 90)));
    for (final custom in [false, true]) {
      test(
        'real Worker • ${custom ? 'custom faction' : 'base pack'} with two independent engines',
        () async {
          final id = newInvitation();
          final base = Uri.parse(url);
          expect(base.scheme == 'wss' || base.host == '127.0.0.1', isTrue);
          await exercise(
            custom ? mod : pack,
            RoomTicket.fresh(id),
            RoomTicket.fresh(id),
            (uri) => IOWebSocketChannel.connect(base.replace(path: uri.path)),
          );
        },
        timeout: const Timeout(Duration(seconds: 90)),
      );
    }
  }
}
