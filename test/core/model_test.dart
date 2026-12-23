import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/network/envelope.dart';
import 'package:lscards/network/transport.dart';
import 'package:test/test.dart';

Json roundTrip(Json json) => asJson(jsonDecode(jsonEncode(json)));

void main() {
  test(
    'canonical SHA-256 sorts nested object keys but preserves list order',
    () {
      expect(
        hashJson({'b': 2, 'a': 1}),
        '43258cff783fe7036d8a43033f830adfc60ec037382473548ac742b888292777',
      );
      expect(
        canonicalJson({
          'b': [
            {'z': false, 'w': 3},
          ],
          'a': null,
        }),
        '{"a":null,"b":[{"w":3,"z":false}]}',
      );
      expect(hashJson([1, 2]), isNot(hashJson([2, 1])));
    },
  );

  test('XorShift32 known vector, immutable shuffle, nonzero seed', () {
    var rng = XorShift32(1);
    for (final n in [270369, 67634689, 2647435461, 307599695, 2398689233]) {
      rng = rng.next();
      expect(rng.state, n);
    }
    expect(XorShift32(0).next().state, isNot(0));
    final input = [1, 2, 3, 4];
    final (output, _) = rng.shuffle(input);
    expect(output, unorderedEquals(input));
    expect(input, [1, 2, 3, 4]);
    expect(() => output.add(5), throwsUnsupportedError);
    expect(() => rng.take(0), throwsRangeError);
  });

  test(
    'state and full rule tree survive JSON without retaining mutable lists',
    () {
      final traitList = [Trait.armor, Trait.guard];
      final card = CardDef(
        id: 'p',
        faction: 'n',
        kind: CardKind.tank,
        cost: 3,
        operation: 1,
        health: 4,
        attack: 2,
        armor: 1,
        traits: traitList,
        abilities: [
          Ability(
            Trigger.deploy,
            [
              const Effect(
                EffectType.damage,
                amount: 2,
                selector: Selector(
                  Target.manual,
                  side: Allegiance.enemy,
                  kind: CardKind.bomber,
                ),
              ),
              const Effect(EffectType.summon, token: 't'),
            ],
            condition: Group(Junction.all, [
              const Check(Predicate.frontline),
              Group(Junction.not, [
                const Check(Predicate.trait, trait: Trait.smoke),
              ]),
            ]),
          ),
        ],
      );
      traitList.clear();
      expect(card.traits.length, 2);
      final rules = RuleBook(
        cards: [card],
        factions: [const Faction('n', 'hq')],
      );
      final json = rules.toJson();
      expect(RuleBook.fromJson(roundTrip(json)).toJson(), json);
      final hand = ['p'];
      final s = MatchState(
        a: Commander(
          faction: 'n',
          hand: hand,
          secrets: ['s'],
          deck: ['p', 'q'],
          credits: 4,
          capacity: 5,
          discard: ['c'],
        ),
        b: Commander(faction: 'm', fatigue: 1),
        rng: 1234,
        revision: 13,
        pieces: [
          Piece.deploy(
            3,
            Side.a,
            card,
            4,
          ).copyWith(lane: Lane.front, moved: true),
        ],
        phase: Phase.finished,
        winner: Side.a,
        turn: 10,
        active: Side.b,
        nextUid: 4,
      );
      final h = s.hash;
      hand.clear();
      expect(s.a.hand, ['p']);
      expect(() => s.a.hand.clear(), throwsUnsupportedError);
      expect(() => s.pieces.first.traits.clear(), throwsUnsupportedError);
      expect(
        () => card.abilities.first.effects.clear(),
        throwsUnsupportedError,
      );
      final copy = MatchState.fromJson(roundTrip(s.toJson()));
      expect(copy.toJson(), s.toJson());
      expect(copy.hash, h);
      expect(copy.front, Side.a);
      expect(copy.copyWith(pieces: []).front, isNull);
    },
  );

  test(
    'seeded exchanges produce identical snapshot hashes across instances',
    () {
      List<String> traces(int seed) {
        var state = MatchState(
          a: Commander(faction: 'a', deck: ['0', '1', '2', '3']),
          b: Commander(faction: 'b'),
          rng: seed,
          pieces: [],
        );
        return [
          for (final i in [0, 1, 2, 0, 1])
            (() {
              final (deck, rng) = XorShift32(state.rng).shuffle(state.a.deck);
              state = state.copyWith(
                rng: rng.state,
                revision: state.revision + 1,
                a: state.a.copyWith(hand: [deck[i]], deck: deck),
              );
              return state.hash;
            })(),
        ];
      }

      expect(traces(88), traces(88));
      expect(traces(88), isNot(traces(89)));
    },
  );

  test(
    'wire echoes every action in order and rejects invalid versions',
    () async {
      final actions = [
        Mulligan([0, 2]),
        const Play(1, slot: 0, target: 2),
        const Advance(3, 4),
        const Attack(3, 1),
        const EndTurn(),
        const CallReserve(),
        const Resign(),
      ];
      final transport = LocalLoopbackTransport();
      final incoming = transport.incoming.map((e) => e.toJson()).toList();
      final sent = [
        for (final (i, action) in actions.indexed)
          ActionEnvelope(
            matchId: 'M',
            sequence: i + 1,
            playerId: Side.a,
            beforeHash: 'hash$i',
            action: action,
          ),
      ];
      for (final e in sent) {
        await transport.send(e);
      }
      await transport.close();
      expect(await incoming, sent.map((e) => e.toJson()).toList());
      await expectLater(transport.send(sent.first), throwsStateError);
      expect(
        () => ActionEnvelope.fromJson({...sent.first.toJson(), 'protocol': 99}),
        throwsFormatException,
      );
      expect(
        () => GameAction.fromJson({'type': 'cheat'}),
        throwsFormatException,
      );
      const event = GameEvent(
        EventType.attack,
        source: 3,
        target: 1,
        side: Side.a,
      );
      expect(
        GameEvent.fromJson(roundTrip(event.toJson())).toJson(),
        event.toJson(),
      );
    },
  );

  test('handshake distinguishes appearance drift from incompatible peers', () {
    const hello = MatchHello(
      matchId: 'm',
      rulesHash: 'r',
      cosmeticHash: 'c',
      stateHash: 's',
    );
    Handshake result(Json patch) =>
        hello.compare(MatchHello.fromJson({...hello.toJson(), ...patch}));
    expect(result({}), Handshake.compatible);
    expect(result({'protocol': 2}), Handshake.wrongProtocol);
    expect(result({'matchId': 'x'}), Handshake.wrongMatch);
    expect(result({'cosmeticHash': 'x'}), Handshake.appearanceDiffers);
    expect(result({'rulesHash': 'x'}), Handshake.wrongRules);
    expect(result({'stateHash': 'x'}), Handshake.desynchronized);
  });

  test(
    'core cannot import platform libraries, clocks or ambient randomness',
    () {
      final files = Directory('lib/core')
          .listSync(recursive: true)
          .whereType<File>();
      for (final f in files.where((f) => f.path.endsWith('.dart'))) {
        expect(
          f.readAsStringSync(),
          isNot(
            matches(
              RegExp(r'package:flutter|dart:ui|dart:io|DateTime\.now|Random\('),
            ),
          ),
          reason: f.path,
        );
      }
    },
  );
}
