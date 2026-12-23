import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/network/transport.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:test/test.dart';

/// Two independent subscriptions to one ordered stream, including the
/// sender's own echo. No sharing of MatchState objects or Flutter dependencies.
final class _Endpoint implements MatchTransport {
  _Endpoint(this.bus, {this.write});
  final StreamController<String> bus;
  final Completer<void>? write;
  @override
  Stream<ActionEnvelope> get incoming =>
      bus.stream.map((s) => ActionEnvelope.fromJson(asJson(jsonDecode(s))));

  @override
  Future<void> send(ActionEnvelope envelope) async {
    if (write != null) {
      await write!.future;
    } else {
      bus.add(canonicalJson(envelope.toJson()));
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  late KPack pack;
  late Lineup setup;
  late StreamController<String> bus;
  setUpAll(() {
    pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
    Deck starter(String faction) =>
        Deck.starter(pack.rules, faction, pack.name(faction));
    setup = Lineup(a: starter('tide'), b: starter('ridge'), seed: 0xfedcba98);
  });
  setUp(() {
    bus = StreamController<String>.broadcast();
    addTearDown(bus.close);
  });

  test(
    'two peers agree after every echo and after replay-based reconnection',
    () async {
      final alternate = pack.change({'assets/sfx/attack.wav': null});
      final local = MatchController.start(
        pack,
        setup,
        transport: _Endpoint(bus),
      );
      var peer = MatchController.start(
        alternate,
        Lineup.fromJson(asJson(jsonDecode(jsonEncode(setup.toJson())))),
        transport: _Endpoint(bus),
      );
      addTearDown(local.close);
      addTearDown(() => peer.close());
      expect(local.hello.compare(peer.hello), Handshake.appearanceDiffers);
      final bot = Opponent(pack.rules);
      while (local.phase != Phase.finished && local.revision < 500) {
        if (local.revision == 9) {
          final saved = peer.log.code;
          await peer.close();
          peer = MatchController.resume(
            alternate,
            MatchLog.decode(saved),
            transport: _Endpoint(bus),
          );
          expect(peer.hello.compare(local.hello), Handshake.appearanceDiffers);
        }
        final actor = local.active;
        final (sender, other) = actor == Side.a ? (local, peer) : (peer, local);
        final remote = other.changes.first;
        final revision = local.revision;
        final sent = await sender.dispatch(
          actor,
          bot.choose(sender.view(actor)),
        );
        final received = await remote;
        expect(sent.accepted, isTrue);
        expect(sent.revision, revision + 1);
        expect(received.revision, sent.revision);
        expect(
          received.events.map((e) => e.toJson()),
          sent.events.map((e) => e.toJson()),
        );
        expect(peer.stateHash, local.stateHash);
      }
      expect(local.revision, greaterThan(9));
      expect(local.winner, isNotNull);
      expect(peer.log.toJson(), local.log.toJson());
    },
  );

  test(
    'closing during an unfinished write cancels the pending dispatch',
    () async {
      final gate = Completer<void>();
      final controller = MatchController.start(
        pack,
        setup,
        transport: _Endpoint(bus, write: gate),
      );
      final pending = controller.dispatch(Side.a, Mulligan());
      await controller.close();
      try {
        expect(
          (await pending.timeout(const Duration(seconds: 2))).error,
          'closed',
        );
        expect(controller.revision, 0);
      } finally {
        gate.complete();
      }
    },
  );

  test('stream closure prevents any subsequent orphan send', () async {
    final controller = MatchController.start(
      pack,
      setup,
      transport: _Endpoint(bus),
    );
    addTearDown(controller.close);
    await bus.close();
    expect((await controller.dispatch(Side.a, Mulligan())).error, 'closed');
    expect(controller.log.actions, isEmpty);
  });
  test('JSON logs and codes share one bounded decoder', () async {
    final game = MatchController.start(pack, setup);
    addTearDown(game.close);
    await game.dispatch(Side.a, const Resign());
    final raw = canonicalJson(game.log.toJson());
    expect(
      MatchLog.decode('  $raw\n').toJson(),
      MatchLog.decode(game.log.code).toJson(),
    );
    expect(() => MatchLog.decode('{"protocol":1}'), throwsFormatException);
    expect(() => MatchLog.decode('LSR1.invalid'), throwsFormatException);
    expect(
      () => MatchLog.decode('{"padding":"${'a' * 1600000}"}'),
      throwsFormatException,
    );
  });
}
