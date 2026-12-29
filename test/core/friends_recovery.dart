part of 'friends_test.dart';

// Inject faults only after an actual WS frame has arrived. Both room services,
// controllers and the underlying TCP connections stay real.
final class _Network {
  _Network(this.worker);
  final Uri? worker;
  late _Socket socket;
  String? disconnect, repeat;
  int connections = 0;
  bool corruptSync = false;
  late String matchId;

  IOWebSocketChannel dial(Uri requested) {
    connections++;
    final url = worker?.replace(path: requested.path) ?? requested;
    return socket = _Socket(WebSocket.connect(url.toString()), this);
  }
}

final class _Socket extends IOWebSocketChannel {
  _Socket(super.webSocket, this.network);
  final _Network network;

  @override
  Stream<dynamic> get stream => super.stream.expand<Object?>((Object? raw) {
    if (raw is! String || raw == 'pong') return [raw];
    final data = asJson(jsonDecode(raw));
    final kind = data['t'] as String;
    if (kind == 'live') {
      network.matchId = asJson(data['head'])['matchId'] as String;
    }
    if (kind == network.disconnect) {
      network.disconnect = null;
      unawaited(sink.close());
      return [];
    }
    if (kind == network.repeat) {
      network.repeat = null;
      return [raw, raw];
    }
    if (kind == 'sync' && network.corruptSync) {
      network.corruptSync = false;
      final actions = data['actions'] as List<Object?>;
      final first = asJson(actions.first);
      actions[0] = {...first, 'beforeHash': '0' * 64};
      return [jsonEncode(data)];
    }
    return [raw];
  });
}

typedef _Pair = ({
  KPack pack,
  RoomClient a,
  RoomClient b,
  _Network host,
  _Network guest,
});

Future<_Pair> _playing(
  KPack pack,
  Uri? worker, {
  Deck? east,
  Deck? west,
}) async {
  final server = worker == null ? await LanHost.start(pack) : null;
  if (server != null) addTearDown(server.close);
  final ticket = server?.ticket ?? RoomTicket.fresh(newInvitation());
  final host = _Network(worker);
  final guest = _Network(worker);
  RoomClient player(RoomTicket t, _Network network, Admission admission) {
    final c = RoomClient(
      pack,
      FriendVault(MemoryStore(), pack),
      t,
      admission,
      dial: network.dial,
    );
    addTearDown(() => c.close(leave: true));
    unawaited(c.connect());
    return c;
  }

  final a = player(ticket, host, Admission.create);
  await waitFor(a, () => a.status == RoomStatus.lobby);
  final b = player(
    RoomTicket.fresh(ticket.code, address: ticket.address),
    guest,
    Admission.join,
  );
  await waitFor(b, () => b.status == RoomStatus.lobby);
  a.setReady(east ?? Deck.starter(pack.rules, 'tide', '东'));
  b.setReady(west ?? Deck.starter(pack.rules, 'ridge', '西'));
  await waitFor(a, () => a.canStart);
  a.start();
  await waitFor(a, () => a.live);
  await waitFor(b, () => b.live);
  return (pack: pack, a: a, b: b, host: host, guest: guest);
}

void _recoveryTests(KPack Function() load, String? endpoint) {
  final base = endpoint == null ? null : Uri.parse(endpoint);
  for (final worker in [null, ?base]) {
    final transport = worker == null ? 'LAN' : 'Worker';
    test('$transport 双方同时确认换牌，两个选择各提交一次', () async {
      final pair = await _playing(load(), worker);
      final a = pair.a, b = pair.b;
      final first = a.session!.active;
      for (final seat in [a, b]) {
        expect(seat.sequence, 0);
        expect(seat.session!.canInput, isTrue);
        expect(seat.session!.view!.allowsOpening(Mulligan([0, 2])), isTrue);
      }
      final updates = await Future.wait([
        a.session!.submit(Mulligan([0, 2])),
        b.session!.submit(Mulligan([1])),
      ]);
      expect(updates.every((m) => m.accepted), isTrue);
      expect(updates.where((m) => m.queued), hasLength(1));
      await waitFor(a, () => a.sequence >= 2);
      await waitFor(b, () => b.sequence >= 2);
      expect(a.stateHash, b.stateHash);
      for (final seat in [a, b]) {
        expect(seat.sequence, 2);
        expect(seat.ticket.opening, isNull);
        expect(seat.session!.view!.phase, Phase.battle);
        expect(seat.session!.active, first);
      }
    });

    test('$transport 跳费、摧毁指挥点槽与反制锁定在重复消息和重连后保持一致', () async {
      final source = load();
      final cards = [...source.rules.cards.values];
      final orders = <String>[], counters = <String>[];
      for (var i = 0; i < 10; i++) {
        final order = CardDef(
          id: 'expand.$i',
          faction: 'tide',
          kind: CardKind.order,
          abilities: [
            Ability(Trigger.deploy, [
              const Effect(EffectType.filledCapacity, amount: 11),
              const Effect(
                EffectType.destroyCapacity,
                selector: Selector(Target.enemyHq),
              ),
              const Effect(EffectType.credits, amount: 5),
            ]),
          ],
        );
        final trap = CardDef(
          id: 'trap.$i',
          faction: 'ridge',
          kind: CardKind.counter,
          cost: 1,
          abilities: [
            Ability(Trigger.enemyAttack, [const Effect(EffectType.cancel)]),
          ],
        );
        cards.addAll([order, trap]);
        orders.addAll(List.filled(i == 9 ? 3 : 4, order.id));
        counters.addAll(List.filled(i == 9 ? 3 : 4, trap.id));
      }
      final mod = source.change({
        'rules/cards.json': jsonBytes(cards.map((c) => c.toJson()).toList()),
      }, newId: 'supply');
      final pair = await _playing(
        mod,
        worker,
        east: Deck('港口', 'tide', orders),
        west: Deck('山口', 'ridge', counters),
      );
      final a = pair.a, b = pair.b;
      Future<void> play(GameAction move) async {
        final actor = a.session!.active == Side.a ? a : b;
        final next = a.sequence + 1;
        expect((await actor.session!.submit(move)).accepted, isTrue);
        await waitFor(a, () => a.sequence == next);
        await waitFor(b, () => b.sequence == next);
        expect(a.stateHash, b.stateHash);
      }

      await play(Mulligan());
      await play(Mulligan());
      if (a.session!.active == Side.a) await play(const EndTurn());
      final first = b.session!.view!.hand.first;
      await play(const Play(0));
      expect(b.session!.view!.secrets, [first]);
      expect(a.session!.view!.opponent.credits, 1);
      expect(b.session!.view!.me.credits, 0);
      final locked = b.stateHash;
      expect((await b.session!.submit(const Disarm(0))).accepted, isFalse);
      expect(b.stateHash, locked);
      await play(const EndTurn());
      final start = a.session!.view!.me.capacity;
      pair.guest.repeat = 'commit';
      await play(const Play(0));
      expect(a.session!.view!.me.capacity, start + 11);
      expect(b.session!.view!.me.capacity, 0);
      expect(a.session!.view!.opponent.credits, 1);
      expect(a.session!.view!.me.credits, start + 16);
      expect(b.session!.view!.opponent.credits, start + 16);
      final hash = b.stateHash;
      b.resync();
      await waitFor(b, () => b.live);
      await waitFor(a, () => a.live);
      expect(b.stateHash, hash);
      expect(b.session!.view!.secrets, [first]);
      await play(const Play(0));
      final full = start + 22;
      expect(a.session!.view!.me.credits, 24);
      expect(a.session!.view!.me.capacity, full);
      await play(const EndTurn());
      final returned = b.session!.view!;
      expect(returned.secrets, isEmpty);
      expect(returned.handCard(returned.handOrder.first), first);
      expect(returned.me.credits, 1);
      await play(const EndTurn());
      expect(a.session!.view!.me.capacity, full);
      expect(a.session!.view!.me.credits, full);
    });

    test('$transport 流亡指令收缴两张牌，重连后能部署复制牌并再次晋升老兵', () async {
      final base = load();
      // Give each side 39 legal cards with the same effect, independent of the room seed.
      final cards = [...base.rules.cards.values];
      final infantry = <String>[], orders = <String>[];
      for (var i = 0; i < 10; i++) {
        final recruit = CardDef(
          id: 'advance.$i',
          faction: 'tide',
          kind: CardKind.infantry,
          attack: 1,
          health: 1,
          traits: {Trait.blitz},
          abilities: [
            Ability(Trigger.enterFront, [
              const Effect(EffectType.promote, amount: 2, defense: 2),
            ]),
          ],
        );
        final order = base.rules['forge.scrap'].copyWith(
          id: 'sweep.$i',
          exile: 'ridge',
          rarity: Rarity.standard,
          cost: 0,
        );
        cards.addAll([recruit, order]);
        final copies = i == 9 ? 3 : 4;
        infantry.addAll(List.filled(copies, recruit.id));
        orders.addAll(List.filled(copies, order.id));
      }
      final mod = base.change({
        'rules/cards.json': jsonBytes(cards.map((c) => c.toJson()).toList()),
      }, newId: 'rally');
      final pair = await _playing(
        mod,
        worker,
        east: Deck('东', 'tide', infantry),
        west: Deck('西', 'ridge', orders),
      );
      final a = pair.a, b = pair.b;
      Future<void> play(GameAction move) async {
        final actor = a.session!.active == Side.a ? a : b;
        final next = a.sequence + 1;
        expect((await actor.session!.submit(move)).accepted, isTrue);
        await waitFor(a, () => a.sequence == next);
        await waitFor(b, () => b.sequence == next);
        expect(a.stateHash, b.stateHash);
      }

      await play(Mulligan());
      await play(Mulligan());
      if (a.session!.active == Side.b) await play(const EndTurn());
      await play(a.session!.view!.legal.whereType<Play>().first);
      await play(a.session!.view!.legal.whereType<Play>().first);
      await play(a.session!.view!.legal.whereType<Advance>().first);
      expect(
        b.session!.view!.pieces.singleWhere((u) => u.has(Trait.veteran)).health,
        2,
      );
      await play(const EndTurn());
      pair.guest.repeat = 'commit';
      await play(const Play(0));
      final hand = b.session!.view!.hand;
      expect(
        hand.where((id) => mod.rules[id].traits.contains(Trait.captured)),
        hasLength(2),
      );
      expect(a.session!.view!.opponent.revealed, isEmpty);
      final hash = a.stateHash;
      b.resync();
      await waitFor(b, () => b.live);
      await waitFor(a, () => a.live);
      expect(b.stateHash, hash);
      expect(b.session!.view!.hand, hand);
      expect(mod.rules[hand.last].faction, 'forge');
      expect(mod.rules[hand.last].health, 1);
      await play(
        b.session!.view!.legal.whereType<Play>().firstWhere(
          (m) => m.index == hand.length - 1,
        ),
      );
      await play(b.session!.view!.legal.whereType<Advance>().first);
      final unit = a.session!.view!.pieces.singleWhere(
        (u) => u.has(Trait.veteran),
      );
      expect(unit.cardId, hand.last);
      expect(unit.has(Trait.captured), isTrue);
      expect((unit.attack, unit.health), (2, 2));
    });

    // The automatic curve also samples higher-cost units and exiles.
    // Use 39 distinct one-cost test cards so the first draw is always legal.
    Future<_Pair> selectionPair(KPack pack) {
      Deck choices(String nation) => Deck(
        nation,
        nation,
        pack.rules.cards.values
            .where((c) => c.collectible && c.faction == nation && c.cost == 1)
            .map((c) => c.id)
            .take(deckSize)
            .toList(),
      );
      return _playing(
        pack,
        worker,
        east: choices('tide'),
        west: choices('ridge'),
      );
    }

    test('$transport 词条脚本发报、重复帧、重连、总部被击毁和逐步回放', () async {
      final mod = KPack.decode(
        testArchive('docs/examples/relay.kpack').readAsBytesSync(),
      );
      final deck = presets(mod, strict: true).single;
      final pack = load().withMod(mod);
      final pair = await _playing(pack, worker, east: deck, west: deck);
      final a = pair.a, b = pair.b;
      var synced = false;
      final played = <Side>{};
      while (!a.session!.finished) {
        final seq = a.sequence + 1;
        expect(seq, lessThan(60));
        final side = a.session!.active;
        final actor = side == Side.a ? a : b;
        final peer = side == Side.a ? b : a;
        final view = actor.session!.view!;
        final plays = view.legal
            .whereType<Play>()
            .where(
              (p) => pack.rules[view.hand[p.index]].kind != CardKind.counter,
            )
            .toList();
        int points(Play p) =>
            pack.rules[view.hand[p.index]].keywords['radio'] ?? 1;
        plays.sort((x, y) => points(y).compareTo(points(x)));
        final GameAction move = view.phase == Phase.mulligan
            ? Mulligan()
            : plays.firstOrNull ?? const EndTurn();
        if (move is Play) {
          played.add(side);
          if (!synced) pair.guest.repeat = 'commit';
        }
        final outcome = await actor.session!.submit(move);
        expect(
          outcome.accepted,
          isTrue,
          reason:
              '$seq ${move.toJson()} ${outcome.error} ${actor.status} ${actor.problem}',
        );
        await waitFor(a, () => a.sequence == seq);
        await waitFor(b, () => b.sequence == seq);
        expect(a.stateHash, b.stateHash);
        if (move is Play && !synced) {
          expect(actor.session!.view!.me.marks['信号'], greaterThan(0));
          expect(
            peer.session!.view!.opponent.marks,
            actor.session!.view!.me.marks,
          );
          peer.resync();
          await waitFor(peer, () => peer.live);
          await waitFor(actor, () => actor.live);
          expect(peer.sequence, seq);
          expect(a.stateHash, b.stateHash);
          synced = true;
        }
        // Respect the room's per-socket burst limit during automated play.
        await Future<void>.delayed(const Duration(milliseconds: 135));
      }
      expect(played, Side.values.toSet());
      expect(a.saveFailed || b.saveFailed, isFalse);
      expect(b.session!.view!.winner, a.session!.view!.winner);
      expect(synced, isTrue);
      expect(
        a.session!.view!.pieces.any(
          (u) =>
              u.health <= 0 &&
              pack.rules[u.cardId].kind == CardKind.headquarters,
        ),
        isTrue,
      );
      final result = a.session!.review().winner;
      expect(b.session!.review().winner, result);
      await a.close(leave: true);
      await b.close(leave: true);
      final left = (await a.vault.stats()).recent.single;
      final right = (await b.vault.stats()).recent.single;
      expect(left.code, right.code);
      expect(
        ReplayTimeline.verify(pack, MatchLog.decode(left.code)).winner,
        result,
      );
    }, timeout: const Timeout(Duration(seconds: 115)));

    for (final mode in ['原始专属', '工坊自定义', '公式与筛选']) {
      final advanced = mode != '原始专属';
      test('$transport 部署选择同步至对手，断线后复现相同结果 · $mode', () async {
        final source = advanced ? load() : expandedCatalog();
        final unit = advanced
            ? CardDef(
                id: 'trial',
                faction: 'tide',
                kind: CardKind.infantry,
                health: 3,
                attack: 2,
                abilities: [
                  Ability(Trigger.deploy, [
                    const Effect(EffectType.draw),
                  ], branch: Branch.choice),
                  Ability(
                    Trigger.deploy,
                    [
                      if (mode == '公式与筛选') ...[
                        const Effect(
                          EffectType.mark,
                          key: '补给',
                          amountFrom: Formula(
                            Metric.units,
                            where: CardFilter(kind: CardKind.infantry),
                            offset: 1,
                          ),
                        ),
                        const Effect(
                          EffectType.buff,
                          amountFrom: Formula(
                            Metric.marks,
                            key: '补给',
                            offset: 1,
                          ),
                        ),
                        const Effect(
                          EffectType.pieceMark,
                          key: '推进',
                          amount: 2,
                        ),
                      ] else ...[
                        const Effect(EffectType.buff, amount: 3),
                        const Effect(EffectType.mark, key: '补给', amount: 2),
                      ],
                    ],
                    branch: Branch.choice,
                    skill: '突破',
                  ),
                ],
              )
            : source.rules['china.sabre'];
        final pack = source.change({
          'rules/cards.json': jsonBytes([
            for (final c in source.rules.cards.values)
              if (c.collectible &&
                  (c.faction == 'tide' || c.faction == 'ridge'))
                unit
                    .copyWith(
                      id: c.id,
                      cost: 1,
                      faction: c.faction,
                      rarity: c.rarity,
                    )
                    .toJson()
              else
                c.toJson(),
          ]),
        });
        final pair = await selectionPair(pack);
        final a = pair.a, b = pair.b;
        for (var i = 1; i <= 2; i++) {
          final player = a.session!.active == Side.a ? a : b;
          expect((await player.session!.submit(Mulligan())).accepted, isTrue);
          await waitFor(a, () => a.sequence == i);
          await waitFor(b, () => b.sequence == i);
        }
        final actor = a.session!.active == Side.a ? a : b;
        final result = await actor.session!.submit(
          Play(0, slot: 0, option: advanced ? 'plan.1' : 'attack'),
        );
        expect(result.accepted, isTrue);
        for (final client in [a, b]) {
          await waitFor(client, () => client.sequence == 3);
          client.resync();
          await waitFor(client, () => client.live);
          expect(client.session!.view!.piece(3)!.attack, 5);
          if (advanced) {
            final v = client.session!.view!;
            expect((client == actor ? v.me : v.opponent).marks, {'补给': 2});
            if (mode == '公式与筛选') expect(v.piece(3)!.mark('mod:推进'), 2);
          }
          expect(client.sequence, 3);
        }
        expect(a.stateHash, b.stateHash);
      });
    }
    test('$transport 手选转换按一次提交，双方重连后复现原手牌位置', () async {
      final source = load();
      // Every starter draw in this mod exercises a selection regardless of
      // the room seed. The two clients still use real decks and the relay.
      final model = source.rules['river.barter'];
      final pack = source.change({
        'rules/cards.json': jsonBytes([
          for (final c in source.rules.cards.values)
            if (c.collectible &&
                c.id != 'tide.petrel' &&
                (c.faction == 'tide' || c.faction == 'ridge'))
              model
                  .copyWith(id: c.id, faction: c.faction, rarity: c.rarity)
                  .toJson()
            else
              c.toJson(),
        ]),
      });
      final pair = await selectionPair(pack);
      final a = pair.a, b = pair.b;
      for (var i = 1; i <= 2; i++) {
        final player = a.session!.active == Side.a ? a : b;
        expect((await player.session!.submit(Mulligan())).accepted, isTrue);
        await waitFor(a, () => a.sequence == i);
        await waitFor(b, () => b.sequence == i);
      }
      final east = a.session!.active == Side.a;
      final actor = east ? a : b, other = east ? b : a;
      final last = actor.session!.view!.hand.length - 1;
      expect((await actor.session!.submit(const Play(0))).accepted, isFalse);
      expect(actor.sequence, 2);
      (east ? pair.guest : pair.host).repeat = 'commit';
      final move = await actor.session!.submit(Play(0, handTarget: last));
      expect(move.accepted, isTrue);
      await waitFor(other, () => other.sequence == 3);
      expect(other.session!.view!.opponent.revealed, isEmpty);
      final hash = actor.stateHash;
      for (final client in [actor, other]) {
        client.resync();
        await waitFor(client, () => client.live);
        expect(client.sequence, 3);
        expect(client.stateHash, hash);
      }
      expect(actor.session!.view!.hand[last - 1], 'neutral.stock');
      expect(
        actor.session!.view!.hand.where((c) => c == 'neutral.stock'),
        hasLength(1),
      );
      expect(a.stateHash, b.stateHash);
    });

    group('$transport network recovery', () {
      late _Pair pair;
      setUp(() async {
        if (worker != null) {
          expect(worker.scheme == 'wss' || worker.host == '127.0.0.1', isTrue);
        }
        pair = await _playing(load(), worker);
      });
      test('pre-ack loss, post-commit loss, auto-retry, duplicate and tampered replay', () async {
        final (:a, :b, :host, :guest, pack: _) = pair;
        final first = a.session!.active == Side.a;
        final actor = first ? a : b;
        final peer = first ? b : a;
        final sender = first ? host : guest;
        final reviewer = first ? guest : host;
        final initial = actor.stateHash;

        reviewer.disconnect = 'offer';
        // The cached choice is submitted automatically on resync. Lose the
        // sender's echo on that retry and duplicate it on the other seat.
        sender.disconnect = 'commit';
        reviewer.repeat = 'commit';
        final lost = await actor.session!.submit(Mulligan([0]));
        expect(lost.accepted, isFalse);
        expect(actor.sequence, 0);
        expect(actor.stateHash, initial);
        expect(peer.stateHash, initial);
        expect(actor.ticket.opening?.choice.indices, [0]);
        await waitFor(peer, () => peer.sequence == 1);
        await waitFor(peer, () => peer.live && sender.connections == 2);
        await waitFor(actor, () => actor.live);
        expect(actor.sequence, 1);
        expect(actor.session!.openingConfirmed, isTrue);
        expect(actor.ticket.opening, isNull);
        expect(actor.stateHash, peer.stateHash);
        expect(reviewer.repeat, isNull);

        reviewer.corruptSync = true;
        peer.resync();
        await waitFor(peer, () => peer.status == RoomStatus.failed);
        expect(peer.problem, 'desync');
        expect(peer.sequence, 1);
        expect(actor.stateHash, peer.stateHash);
        await peer.connect();
        await waitFor(peer, () => peer.live);
        await waitFor(actor, () => actor.live);
        expect(actor.stateHash, peer.stateHash);
        expect((await peer.session!.submit(const Resign())).accepted, isTrue);
        await waitFor(actor, () => actor.session!.finished);
        expect(actor.sequence, 2);
        expect(actor.stateHash, peer.stateHash);
      });

      test('seat replacement, invalid session, impersonation and illegal move never advance play', () async {
        final (:a, :b, :host, :guest, :pack) = pair;
        final initial = a.stateHash;
        final unknown = RoomTicket.fresh(
          a.ticket.code,
          address: a.ticket.address,
        ).bind(Side.b);
        final intruder = RoomClient(
          pack,
          FriendVault(MemoryStore(), pack),
          unknown,
          Admission.resume,
          dial: _Network(worker).dial,
        );
        addTearDown(intruder.close);
        await intruder.connect();
        await waitFor(intruder, () => intruder.status == RoomStatus.failed);
        expect(intruder.problem, 'auth');
        expect(b.live, isTrue);

        final first = a.session!.active == Side.a;
        final sender = first ? host : guest;
        final actor = first ? a : b;
        final active = actor.seat!;
        void inject(Side claimed) {
          final env = ActionEnvelope(
            matchId: sender.matchId,
            sequence: 1,
            playerId: claimed,
            beforeHash: initial!,
            action: const Play(999),
          );
          sender.socket.sink.add(
            jsonEncode({
              't': 'offer',
              'round': 1,
              'envelope': env.toJson(),
              'after': {'active': active.name, 'hash': initial, 'winner': null},
            }),
          );
        }

        inject(active.other);
        await waitFor(actor, () => actor.problem == 'actor');
        inject(active);
        await waitFor(
          actor,
          () => actor.problem == (worker == null ? 'illegal' : 'desync'),
        );
        expect(a.sequence, 0);
        expect(b.sequence, 0);
        final second = RoomClient(
          pack,
          b.vault,
          b.ticket,
          Admission.resume,
          dial: _Network(worker).dial,
        );
        addTearDown(() => second.close(leave: true));
        await second.connect();
        await waitFor(b, () => b.status == RoomStatus.failed);
        expect(b.problem, 'replaced');
        await waitFor(second, () => second.live);
        await waitFor(a, () => a.live);
        expect(second.stateHash, initial);
        expect(second.seat, Side.b);
        expect((await second.session!.submit(const Resign())).accepted, isTrue);
        await waitFor(a, () => a.session!.finished);
        expect(a.stateHash, second.stateHash);
        expect(a.sequence, 1);
      });

      test('two independent seats play to natural victory and replay the identical log', () async {
        final (:a, :b, :pack, host: _, guest: _) = pair;
        final strategy = Opponent(pack.rules);
        var plays = 0;
        var attacks = 0;
        while (!a.session!.finished) {
          expect(a.sequence, lessThan(450));
          final seq = a.sequence + 1;
          final active = a.session!.active;
          final player = active == Side.a ? a : b;
          final waiting = active == Side.b ? a : b;
          final action = strategy.choose(player.session!.view!);
          if (action is Play) plays++;
          if (action is Attack) attacks++;
          expect(action, isNot(isA<Resign>()));
          final move = await player.session!.submit(action);
          expect(
            move.accepted,
            isTrue,
            reason:
                '$seq ${action.runtimeType} ${player.problem} ${move.error}',
          );
          await waitFor(waiting, () => waiting.sequence == seq);
          expect(a.stateHash, b.stateHash);
          expect(a.session!.active, b.session!.active);
          if (seq == 16) {
            waiting.resync();
            await waitFor(waiting, () => waiting.live);
            await waitFor(player, () => player.live);
            expect(waiting.sequence, seq);
            expect(a.stateHash, b.stateHash);
          }
          // Interactive pacing keeps both clients within the public token bucket.
          await Future<void>.delayed(const Duration(milliseconds: 135));
        }
        expect(plays, greaterThan(0));
        expect(attacks, greaterThan(0));
        expect(a.session!.finished && b.session!.finished, isTrue);
        final winner = a.session!.review().winner;
        expect(winner, isNotNull);
        expect(b.session!.review().winner, winner);
        await a.close(leave: true);
        await b.close(leave: true);
        final left = (await a.vault.stats()).recent.single;
        final right = (await b.vault.stats()).recent.single;
        expect(left.won, !right.won);
        expect(left.code, right.code);
        expect(
          ReplayTimeline.verify(pack, MatchLog.decode(left.code)).winner,
          winner,
        );
      }, timeout: const Timeout(Duration(seconds: 145)));
    });
  }
}
