import 'dart:async';
import 'dart:io';

import 'package:lscards/ai/opponent.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/network/transport.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/session.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

import '../../tool/simulate.dart' show duel;
import 'fixture.dart' show arena, e, unit;

final class DeferredTransport implements MatchTransport {
  final queue = StreamController<ActionEnvelope>.broadcast(sync: true);
  final sent = <ActionEnvelope>[];
  @override
  Stream<ActionEnvelope> get incoming => queue.stream;
  @override
  Future<void> send(ActionEnvelope envelope) async {
    sent.add(envelope);
  }

  @override
  Future<void> close() => queue.close();
}

void main() {
  late KPack pack;
  late Deck a, b;
  late Lineup setup;
  setUpAll(() {
    pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
    a = Deck.starter(pack.rules, 'tide', '堤岸小队');
    b = Deck.starter(pack.rules, 'ridge', '山地甲队');
    setup = Lineup(a: a, b: b, seed: 82119);
  });

  test('deck validation: size, main faction, coalition, tokens, copies and identifier', () {
    expect(a.inspect(pack.rules), isEmpty);
    expect(b.inspect(pack.rules), isEmpty);
    final coalition = Deck('盟军', 'tide', [
      ...a.cards.take(27),
      ...b.cards.take(12),
    ]);
    expect(coalition.inspect(pack.rules), isEmpty);
    expect(
      Deck('盟军', 'tide', [
        ...a.cards.take(26),
        ...b.cards.take(13),
      ]).inspect(pack.rules),
      contains(DeckIssue.allyLimit),
    );
    final invalid = Deck('', 'x', [
      'tide.hq',
      'tide.sailor',
      'x',
      ...List.filled(5, 'tide.guard'),
    ]);
    expect(
      invalid.inspect(pack.rules),
      containsAll([
        DeckIssue.name,
        DeckIssue.faction,
        DeckIssue.forbidden,
        DeckIssue.size,
        DeckIssue.copies,
        DeckIssue.unknown,
      ]),
    );
    expect(() => invalid.validate(pack.rules), throwsFormatException);
    expect(() => a.cards.clear(), throwsUnsupportedError);
  });

  test(
    'deck codes round trip with Unicode; reject malformed and oversized codes',
    () {
      expect(a.code.startsWith('LSD1.'), isTrue);
      expect(a.code.length, lessThan(canonicalJson(a.toJson()).length));
      expect(Deck.fromCode(a.code, pack.rules).toJson(), a.toJson());
      for (final code in [
        '',
        'other.abc',
        'LSD1.foo',
        'LSD1.${'x' * 40000}',
        a.copyWith(cards: []).code,
      ]) {
        expect(() => Deck.fromCode(code, pack.rules), throwsFormatException);
      }
    },
  );

  test(
    'saved decks survive a new library, rename safely, and isolate packs',
    () async {
      final store = MemoryStore();
      final lib = DeckLibrary(store, pack.id, pack.rules);
      await lib.save(a);
      await lib.save(b);
      expect(
        (await DeckLibrary(
          store,
          pack.id,
          pack.rules,
        ).load()).map((d) => d.name),
        [a.name, b.name],
      );
      expect(await DeckLibrary(store, 'other', pack.rules).load(), isEmpty);
      await expectLater(lib.save(b), throwsFormatException);
      await lib.save(a.copyWith(name: '堤岸乙队'), replace: a.name);
      await lib.remove(b.name);
      expect((await lib.load()).single.name, '堤岸乙队');
    },
  );

  test(
    'authoritative echoes, busy guard, rejection, and closing a pending send',
    () async {
      final wire = DeferredTransport();
      final match = MatchController.start(pack, setup, transport: wire);
      final first = match.dispatch(Side.a, Mulligan());
      expect(match.revision, 0);
      expect((await match.dispatch(Side.a, Mulligan())).error, 'busy');
      wire.queue.add(wire.sent.first);
      expect((await first).revision, 1);
      expect(match.revision, 1);
      final after = match.stateHash;
      final next = match.changes.first;
      wire.queue.add(wire.sent.first);
      expect((await next).error, 'sequence');
      for (final pair in [
        ('matchId', 'other', 'match'),
        ('playerId', 'a', 'actor'),
        ('beforeHash', 'bad', 'hash'),
      ]) {
        final event = match.changes.first;
        wire.queue.add(
          ActionEnvelope.fromJson({
            ...wire.sent.first.toJson(),
            'sequence': 2,
            'playerId': 'b',
            'beforeHash': after,
            pair.$1: pair.$2,
          }),
        );
        expect((await event).error, pair.$3);
        expect(match.stateHash, after);
      }
      final pending = match.dispatch(Side.b, Mulligan());
      await match.close();
      expect((await pending).error, 'closed');
      expect((await match.dispatch(Side.b, Mulligan())).error, 'closed');
    },
  );

  test('resume retains only the verified public event sequence', () async {
    final game = MatchController.start(pack, setup);
    addTearDown(game.close);
    final sent = <GameEvent>[];
    for (final action in [
      Mulligan(),
      Mulligan(),
      const EndTurn(),
      const EndTurn(),
    ]) {
      final step = await game.dispatch(game.active, action);
      expect(step.accepted, isTrue);
      sent.addAll(step.events);
    }
    final resumed = MatchController.resume(
      pack,
      MatchLog.decode(game.log.code),
    );
    addTearDown(resumed.close);
    expect(
      resumed.restoredEvents.map((e) => e.toJson()),
      sent.map((e) => e.toJson()),
    );
    expect(
      resumed.restoredEvents
          .where((e) => e.type == EventType.draw)
          .single
          .cardId,
      isNull,
    );
    expect(() => resumed.restoredEvents.clear(), throwsUnsupportedError);
    await resumed.dispatch(resumed.active, const EndTurn());
    expect(resumed.restoredEvents, hasLength(sent.length));
  });

  test('illegal local actions never enter the replay; handshake distinguishes cosmetic edits', () async {
    final m = MatchController.start(pack, setup);
    final next = MatchController.start(
      pack.change({'assets/sfx/attack.wav': null}),
      setup,
    );
    expect(m.hello.compare(next.hello), Handshake.appearanceDiffers);
    expect((await m.dispatch(Side.b, Mulligan())).error, 'actor');
    expect((await m.dispatch(Side.a, const Play(0))).error, 'illegal');
    expect(m.log.actions, isEmpty);
    await m.dispatch(Side.a, Mulligan());
    expect(m.hello.compare(next.hello), Handshake.desynchronized);
    await m.close();
    await next.close();
  });

  test(
    'second seat can open, with persisted order, hands, supply and rematches',
    () async {
      final vault = BattleVault(MemoryStore(), pack);
      final second = Lineup(a: a, b: b, seed: setup.seed, first: Side.b);
      expect(second.matchId, isNot(setup.matchId));
      final game = PlaySession.start(pack, second, vault: vault);
      addTearDown(game.close);
      expect(game.botTurn, isTrue);
      expect(game.view!.hand, hasLength(5));
      expect(game.view!.opponent.handCount, 4);
      expect(game.view!.me.reserve, isTrue);
      expect(game.view!.opponent.reserve, isFalse);
      await game.stepBot();
      expect(game.canInput, isTrue);
      final pending = (await vault.pending())!;
      expect(pending.setup.first, Side.b);
      final resumed = PlaySession.resume(pack, pending, vault);
      addTearDown(resumed.close);
      expect(resumed.view!.side, Side.a);
      await resumed.submit(Mulligan());
      expect(resumed.active, Side.b);
      expect(resumed.view!.turn, 1);
      while (resumed.botTurn) {
        await resumed.stepBot();
      }
      expect(resumed.view!.turn, 2);
      expect(resumed.view!.me.reserve, isTrue);
      expect(resumed.view!.legal.whereType<CallReserve>(), hasLength(1));
      await resumed.submit(const Resign());
      final replay = (await vault.stats()).recent.single.replay(pack);
      expect(replay.view(0, Side.a).active, Side.b);
      expect(replay.winner, Side.b);
      final retry = await resumed.rematch(pack, 95);
      addTearDown(retry.close);
      expect(retry.active, Side.b);
      expect(retry.view!.me.reserve, isTrue);
    },
  );

  test('AI refills spent credit for a useful play or lethal attack, never for a pass', () {
    final bot = Opponent(e.rules);
    final s = arena(cp: 0, hand: ['foot']);
    final ready = s.copyWith(a: s.a.copyWith(reserve: true, capacity: 1));
    expect(bot.choose(e.view(ready, Side.a)), isA<CallReserve>());
    final waiting = ready.copyWith(a: ready.a.copyWith(hand: []));
    expect(bot.choose(e.view(waiting, Side.a)), isA<EndTurn>());
    final p = waiting.copyWith(
      pieces: [
        s.piece(1)!,
        s.piece(2)!.copyWith(health: 1),
        unit(3, Side.a, 'gun', 1),
      ],
    );
    expect(bot.choose(e.view(p, Side.a)), isA<CallReserve>());
    final boosted = e.apply(p, Side.a, const CallReserve()).state;
    expect(
      bot.choose(e.view(boosted, Side.a)).toJson(),
      const Attack(3, 2).toJson(),
    );
  });

  test('hotseat handoff hides both views, resume is covered and finished history replays', () async {
    final vault = BattleVault(MemoryStore(), pack);
    final room = PlaySession.start(
      pack,
      Lineup(a: a, b: b, seed: 123, mode: MatchMode.hotseat),
      vault: vault,
    );
    expect(room.view!.hand.length, 4);
    await room.submit(Mulligan());
    expect(room.covered, isTrue);
    expect(room.view, isNull);
    await expectLater(room.submit(Mulligan()), throwsStateError);
    expect(await vault.hasPending(), isTrue);
    final resumed = PlaySession.resume(pack, (await vault.pending())!, vault);
    await room.close();
    expect(resumed.view, isNull);
    expect(resumed.restoredEvents, isEmpty);
    resumed.uncover();
    expect(resumed.restoredEvents.single.type, EventType.mulligan);
    expect(resumed.view!.hand.length, 5);
    expect(resumed.view!.side, Side.b);
    await resumed.submit(Mulligan());
    expect(resumed.covered, isTrue);
    resumed.uncover();
    await resumed.submit(const EndTurn());
    expect(resumed.view, isNull);
    resumed.uncover();
    await resumed.submit(const Resign());
    expect(resumed.view!.winner, Side.a);
    expect(await vault.hasPending(), isFalse);
    await resumed.checkpoint();
    final stats = await vault.stats();
    expect(stats.hotseat, 1);
    expect(stats.recent.single.replay(pack).winner, Side.a);
    expect(stats.recent.single.replay(pack).length, 5);
    await resumed.close();
  });

  test('practice always projects side A, including AI mulligan; saved result records defeat', () async {
    final vault = BattleVault(MemoryStore(), pack);
    final room = PlaySession.start(pack, setup, vault: vault);
    await room.submit(Mulligan());
    expect(room.view!.side, Side.a);
    expect(room.view!.legal, isEmpty);
    expect(room.botTurn, isTrue);
    await expectLater(room.submit(Mulligan()), throwsStateError);
    await room.stepBot();
    expect(room.canInput, isTrue);
    await room.submit(const Resign());
    expect((await vault.stats()).losses, 1);
    await room.close();
  });

  test(
    'replay verification rejects reordered, modified or truncated logs',
    () async {
      final m = MatchController.start(pack, setup);
      await m.dispatch(Side.a, Mulligan());
      await m.dispatch(Side.b, Mulligan());
      final log = m.log;
      final changed = log.toJson();
      final truncated = MatchLog.fromJson({
        ...changed,
        'actions': [log.actions.first.toJson()],
      });
      final fake = MatchLog.fromJson({...changed, 'finalHash': 'wrong'});
      final reordered = MatchLog.fromJson({
        ...changed,
        'actions': log.actions.reversed.map((a) => a.toJson()).toList(),
      });
      final wrong = MatchLog.fromJson({...changed, 'rulesHash': 'other'});
      for (final bad in [truncated, fake, reordered, wrong]) {
        expect(() => ReplayTimeline.verify(pack, bad), throwsFormatException);
      }
      await m.close();
    },
  );

  test('AI takes direct lethal before spending on a deployment', () {
    final s = arena(hand: ['foot'], pieces: [unit(3, Side.a, 'gun', 0)]);
    final position = s.copyWith(
      pieces: [s.piece(1)!, s.piece(2)!.copyWith(health: 2), s.piece(3)!],
    );
    for (final level in Difficulty.values) {
      final bot = Opponent(e.rules, level: level);
      expect(
        bot.choose(e.view(position, Side.a)).toJson(),
        const Attack(3, 2).toJson(),
      );
    }
  });

  test('20 AI matches finish through transport; every saved action and hash replays', () async {
    for (var i = 0; i < 20; i++) {
      final log = await duel(pack, i);
      final replay = ReplayTimeline.verify(pack, MatchLog.decode(log.code));
      expect(replay.length, log.actions.length + 1);
      expect(replay.winner, isNotNull);
      expect(replay.events(replay.length - 1).last.type, EventType.victory);
      expect(log.actions.any((a) => a.action is Resign), isFalse);
      expect(
        replay
            .view(replay.length - 1, replay.winner!.other)
            .pieces
            .any(
              (p) =>
                  pack.rules[p.cardId].kind == CardKind.headquarters &&
                  p.health == 0,
            ),
        isTrue,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
  test(
    'a bot trapped by a custom end-turn loop exits through the action stream',
    () async {
      final card = pack.rules['ridge.guard'].copyWith(
        abilities: [
          Ability(Trigger.turnEnd, [const Effect(EffectType.damage)]),
          Ability(Trigger.hurt, [
            const Effect(EffectType.heal),
            const Effect(EffectType.damage),
          ]),
        ],
      );
      final custom = pack.withCard(
        card,
        title: 'Loop',
        text: '',
        appearance: pack.style(card.id),
      );
      final trapped = PlaySession.sandbox(
        custom,
        MatchState(
          active: Side.b,
          phase: Phase.battle,
          rng: 6,
          turn: 2,
          nextUid: 4,
          a: Commander(faction: 'tide'),
          b: Commander(faction: 'ridge'),
          pieces: [
            Piece.deploy(1, Side.a, pack.rules['tide.hq'], 2, fresh: false),
            Piece.deploy(2, Side.b, pack.rules['ridge.hq'], 2, fresh: false),
            Piece.deploy(3, Side.b, card, 1, fresh: false),
          ],
        ),
      );
      addTearDown(trapped.close);
      expect((await trapped.stepBot()).error, startsWith('budget'));
      expect(trapped.view!.revision, 0);
      expect((await trapped.stepBot()).accepted, isTrue);
      expect(trapped.view!.winner, Side.a);
    },
  );
}
