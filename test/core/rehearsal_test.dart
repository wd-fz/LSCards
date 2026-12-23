import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

import '../../tool/simulate.dart' show duel;

void main() {
  late KPack pack;
  late MatchLog log;
  late ReplayTimeline timeline;
  setUpAll(() async {
    pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
    log = await duel(pack, 0);
    timeline = ReplayTimeline.verify(pack, log);
  });

  test('forking any recorded action including the second seat keeps the original hash sequence', () async {
    final other = pack.change({'assets/sfx/deploy.wav': null});
    for (final (i, action) in log.actions.indexed) {
      final fork = timeline.rehearse(other, i);
      try {
        expect(fork.stateHash, action.beforeHash);
        expect(fork.active, action.playerId);
        expect(
          (await fork.dispatch(action.playerId, action.action)).accepted,
          isTrue,
        );
        final next = i + 1 == log.actions.length
            ? log.finalHash
            : log.actions[i + 1].beforeHash;
        expect(fork.stateHash, next);
        expect(() => fork.log, throwsStateError);
      } finally {
        await fork.close();
      }
    }
    expect(timeline.winner, isNotNull);
    expect(timeline.length, log.actions.length + 1);
  });

  test('B takes over without revealing hidden cards and AI plays A. A different result is isolated', () async {
    final store = MemoryStore();
    final vault = BattleVault(store, pack);
    final pending = PlaySession.start(pack, log.setup, vault: vault);
    addTearDown(pending.close);
    await pending.checkpoint();
    final initial = (await vault.pending())!.code;
    final official = MatchController.resume(pack, log);
    await vault.save(official);
    await official.close();
    final recorded = (await vault.stats()).recent.single.code;
    await pending.checkpoint();

    final game = PlaySession.rehearse(pack, timeline, 1);
    addTearDown(game.close);
    expect(game.active, Side.b);
    expect(game.view!.side, Side.b);
    expect(game.view!.hand, timeline.view(1, Side.b).hand);
    expect(game.mode, MatchMode.rehearsal);
    expect(game.botTurn, isFalse);
    expect((await game.submit(Mulligan())).accepted, isTrue);
    expect(game.botTurn, isTrue);
    expect(game.view!.side, Side.b);
    await expectLater(game.submit(const EndTurn()), throwsStateError);
    final bot = Opponent(pack.rules);
    while (!game.finished && game.view!.revision < 500) {
      final update = game.botTurn
          ? await game.stepBot()
          : await game.submit(bot.choose(game.view!));
      expect(update.accepted, isTrue);
    }
    expect(game.finished, isTrue);
    await expectLater(game.rematch(pack, 12), throwsStateError);

    final alternative = PlaySession.rehearse(pack, timeline, 1);
    addTearDown(alternative.close);
    expect((await alternative.submit(const Resign())).accepted, isTrue);
    expect(alternative.view!.winner, Side.a);
    expect((await vault.pending())!.code, initial);
    expect((await vault.stats()).recent.single.code, recorded);
    expect(timeline.view(1, Side.b).phase, Phase.mulligan);
  });

  test('rehearsals reject live games, impossible indices, transient lineups and other rules', () async {
    final pending = MatchController.start(pack, log.setup);
    addTearDown(pending.close);
    await pending.dispatch(Side.a, Mulligan());
    final unfinished = ReplayTimeline.verify(pack, pending.log);
    expect(() => PlaySession.rehearse(pack, unfinished, 0), throwsStateError);
    for (final i in [-1, timeline.length - 1, timeline.length]) {
      expect(() => PlaySession.rehearse(pack, timeline, i), throwsStateError);
    }
    final changed = pack.withoutCard('ridge.sniper');
    expect(
      () => PlaySession.rehearse(changed, timeline, 0),
      throwsFormatException,
    );
    final Deck a = log.setup.a;
    final ephemeral = Lineup(
      a: a,
      b: log.setup.b,
      seed: 2,
      mode: MatchMode.rehearsal,
    );
    expect(() => MatchController.start(pack, ephemeral), throwsFormatException);
  });
}
