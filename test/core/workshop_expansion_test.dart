import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/advanced.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/description.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/rule_source.dart';
import 'package:test/test.dart';

import '../../tool/test_archives.dart' show testArchive;

void main() {
  final pack = KPack.decode(
    testArchive('mods/deepshawn.kpack').readAsBytesSync(),
  );
  final original = pack.rules;
  final book = jsonDecode(File('content/zh_CN.json').readAsStringSync()) as Map;
  final ink = RuleText((key, [a, b, c]) {
    final pattern = book[key] as String? ?? (throw StateError('Missing $key'));
    return pattern
        .replaceAll('{0}', '$a')
        .replaceAll('{1}', '$b')
        .replaceAll('{2}', '$c');
  }, pack.name);
  const a = Side.a, b = Side.b;
  final legacy = GameEngine(original);
  late final programs = <String, CardDef>{
    for (final card in original.cards.values)
      if (AdvancedRules.expand(card.maneuver) case final program?)
        card.id: CardDef.fromJson(
          AdvancedRules.replaceSpecial(
            CardDraft.load(pack, card.id),
            program,
          ).card.toJson(),
        ),
  };
  RuleBook withEdits(Map<String, CardDef> edits) => RuleBook(
    factions: original.factions.values,
    cards: original.cards.values.map((c) => edits[c.id] ?? c),
  );

  test(
    'converted legacy effects are normal portable programs with localized text',
    () {
      final edited = withEdits(programs);
      expect(programs.length, 121);
      for (final c in programs.values) {
        expect(c.maneuver, isNull);
        expect(c.abilities, isNotEmpty);
        final source = RuleSource.encode(c.abilities);
        final restored = RuleSource.parse(source);
        expect(
          restored.map((a) => a.toJson()),
          c.abilities.map((a) => a.toJson()),
          reason: c.id,
        );
        expect(
          RuleSource.check(edited, c, restored).where((d) => d.isError),
          isEmpty,
          reason: c.id,
        );
        expect(ink.card(c), isNot(contains('null')), reason: c.id);
        expect(ink.card(c), isNot(contains(RegExp(r'\{\d\}'))), reason: c.id);
      }
      expect(const CardLinter().check(edited).where((d) => d.isError), isEmpty);
      for (final variant in ['china', 'japan']) {
        final standalone = KPack.decode(
          testArchive('mods/$variant.kpack').readAsBytesSync(),
        ).rules;
        final isolated = RuleBook(
          factions: standalone.factions.values,
          cards: standalone.cards.values.map((c) => programs[c.id] ?? c),
        );
        expect(
          const CardLinter().check(isolated).where((d) => d.isError),
          isEmpty,
        );
      }
    },
  );

  Piece troop(
    int id,
    Side side,
    String card,
    int index, {
    bool front = false,
  }) => Piece.deploy(
    id,
    side,
    original[card],
    index,
  ).copyWith(fresh: false, lane: front ? Lane.front : Lane.support);

  MatchState position(
    String id, {
    int phase = 0,
    List<String> secrets = const [],
    List<Piece>? extra,
  }) {
    final hand = [
      id,
      'china.northeast',
      'china.t34',
      'china.militia',
      'china.blue',
    ];
    const deck = [
      'china.t34',
      'china.militia',
      'china.kv',
      'china.pat',
      'china.research',
    ];
    final crowded = phase == 1;
    return MatchState(
      a: Commander(
        faction: 'china',
        capacity: crowded ? 3 : 10,
        credits: 24,
        hand: crowded ? [...hand, ...hand.skip(1)] : hand,
        deck: deck,
        campaign: const {'casualties': 2, 'lost': 2},
        lastLoss: 'china.t34',
      ),
      b: Commander(
        faction: 'japan',
        capacity: 8,
        credits: 10,
        hand: const ['japan.haGo', 'japan.ki27', 'japan.smoke', 'japan.ambush'],
        deck: deck,
        secrets: secrets,
      ),
      phase: Phase.battle,
      turn: 8,
      rng: 321 + phase,
      nextUid: 20,
      pieces: [
        troop(1, a, 'china.hq', 0),
        troop(2, b, 'japan.hq', 0),
        if (extra != null)
          ...extra
        else if (phase != 2) ...[
          troop(3, a, 'china.t34', 0, front: true),
          troop(4, a, 'china.northeast', 1),
          troop(5, a, 'japan.ki27', 2),
          troop(6, b, 'japan.haGo', 1),
          troop(7, b, 'japan.ki27', 2),
          if (crowded) ...[
            troop(8, a, 'china.militia', 3),
            troop(9, a, 'china.kv', 4),
            troop(10, b, 'china.kv', 3),
          ],
        ],
      ],
    );
  }

  // Compare game state, costs, RNG, hidden zones and formation. A new label
  // is allowed for an internal reference. Its uid and lifetime must agree.
  Json comparable(MatchState s) {
    final json = s.toJson();
    const keys = {
      'target:追踪': 'target',
      'rule:china.conference:1': 'salvo',
      'rule:china.solidarity:1': 'slotLoss',
      'rule:china.speed:0': 'speed',
      'rule:china.guerrilla:0': 'guerrillas',
      'rule:china.international:1': 'sphere',
      'rule:china.yellowRiver:1': 'shield',
      'rule:china.mines:0': 'mines',
      'rule:china.victory:0': 'victory',
    };
    void rename(Json item, String field) {
      final stored = item[field] as Map?;
      if (stored == null) return;
      item[field] = {
        for (final entry in stored.entries)
          if (entry.key == 'nextCredits')
            'debt': -(entry.value as int)
          else
            (keys[entry.key] ?? entry.key): entry.value,
      };
    }

    for (final x in json['pieces'] as List) {
      rename(x as Json, 'marks');
    }
    for (final side in ['a', 'b']) {
      rename(json[side] as Json, 'campaign');
    }
    return json;
  }

  void compare(Transition one, Transition two, String id) {
    expect(one.accepted, isTrue, reason: id);
    expect(two.accepted, isTrue, reason: id);
    if (one.state.hash == two.state.hash) return;
    final before = comparable(one.state), after = comparable(two.state);
    for (final k in before.keys.toSet().union(after.keys.toSet())) {
      expect(after[k], before[k], reason: '$id · $k');
    }
  }

  test('every expanded card can replace its legacy play on empty, normal and full boards', () {
    final failed = <String>[];
    for (final c in programs.values) {
      final id = c.id;
      final game = GameEngine(withEdits({id: c}));
      for (var n = 0; n < 3; n++) {
        final state = position(id, phase: n);
        List<Play> offers(GameEngine engine) =>
            Legality(engine.rules)
                .choices(state, a)
                .whereType<Play>()
                .where((p) => p.index == 0 && (p.slot ?? 0) == 0)
                .toList();
        final old = offers(legacy), now = offers(game);
        expect(now.map((p) => p.target), old.map((p) => p.target), reason: id);
        for (final (i, play) in old.indexed) {
          final left = legacy.apply(state, a, play);
          final right = game.apply(state, a, now[i]);
          if (left.accepted &&
              right.accepted &&
              left.state.hash == right.state.hash) {
            continue;
          }
          try {
            compare(left, right, '$id [$n] $i');
          } catch (e) {
            final why = e.toString().split('Which:').last;
            failed.add(
              '$id [$n] $i  ${why.substring(0, why.length.clamp(0, 175))}',
            );
            break;
          }
        }
      }
    }
    expect(failed, isEmpty);
  });
  // A varied formation can surface interactions missed by isolated tests.
  // For example, the first copy may destroy the source of the second one.
  test('受伤、抑制、词条变化、满场和亡计连锁仍保留原来的选项与结算', () {
    const nSeeds = 60;
    final rng = Random(73463);
    final pool = original.cards.values
        .where((c) => c.collectible && c.kind.isUnit)
        .toList();

    var checked = 0;
    for (final c in programs.values) {
      final id = c.id;
      final game = GameEngine(withEdits({id: c}));
      for (var seed = 0; seed < nSeeds; seed++) {
        final front = [a, b, null][seed % 3];
        final units = <Piece>[];
        final state0 = position(id, phase: seed % 2, extra: units);
        var uid = 3;
        for (final side in Side.values) {
          for (final row in [Lane.support, if (front == side) Lane.front]) {
            final n = rng.nextInt(5);
            for (var i = 0; i < n; i++) {
              final card = pool[rng.nextInt(pool.length)];
              var p = troop(
                uid++,
                side,
                card.id,
                i + (row == Lane.support ? 1 : 0),
                front: row == Lane.front,
              );
              if (rng.nextBool()) {
                p = p.copyWith(
                  health: 1 + rng.nextInt(p.health),
                  attack: rng.nextInt(14),
                );
              }
              if (rng.nextInt(6) == 0) p = p.suppress(card);
              if (rng.nextInt(3) == 0) {
                p = p.copyWith(
                  traits: {...p.traits, Trait.resistance},
                  resistance: 1,
                );
              }
              units.add(p);
            }
          }
        }
        final state = state0.copyWith(
          pieces: [
            for (final p in state0.pieces)
              p.copyWith(health: 1 + rng.nextInt(22)),
            ...units,
          ],
          turn: 1 + rng.nextInt(25),
          rng: 1 + rng.nextInt(2313343),
        );
        List<Play> offers(GameEngine e) =>
            Legality(e.rules)
                .choices(state, a)
                .whereType<Play>()
                .where((p) => p.index == 0 && (p.slot ?? 0) == 0)
                .toList();

        // The editable branches have new plan IDs. Compare every option's
        // position, targets and effects, not the internal spelling of its ID.
        final old = offers(legacy), now = offers(game);
        final label = '$id · $seed';
        List<Json> shapes(List<Play> plays) => [
          for (final p in plays) p.toJson()..remove('option'),
        ];
        expect(shapes(now), shapes(old), reason: label);
        for (final (i, p) in old.indexed) {
          final before = legacy.apply(state, a, p),
              after = game.apply(state, a, now[i]);
          if (!before.accepted) {
            expect(after.accepted, isFalse, reason: label);
            expect(after.state.hash, state.hash, reason: label);
          } else {
            compare(before, after, '$label · ${p.toJson()}');
          }
          checked++;
        }
      }
    }
    expect(checked, greaterThan(8000));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('deaths, passive exchanges and turn transitions preserve old state', () {
    for (final entry in programs.entries) {
      final c = entry.value;
      if (!c.kind.isUnit) continue;
      final id = c.id;
      final game = GameEngine(withEdits({id: c}));
      final state = position(
        'china.fireOnMe',
        extra: [
          troop(3, a, id, 0, front: true),
          troop(4, a, 'china.northeast', 1),
          troop(5, b, 'japan.ki27', 1),
          troop(6, b, 'china.kv', 2),
        ],
      );
      for (final move in [
        const Play(0),
        const EndTurn(),
        const Attack(3, 6),
        const Attack(3, 2),
      ]) {
        if (!Legality(original).accepts(state, a, move)) continue;
        compare(
          legacy.apply(state, a, move),
          game.apply(state, a, move),
          '$id ${move.toJson()}',
        );
      }
      final waiting = state.copyWith(active: b);
      compare(
        legacy.apply(waiting, b, const EndTurn()),
        game.apply(waiting, b, const EndTurn()),
        '$id begin',
      );
    }
  });

  test(
    'growth, march, HQ damage and attack reactions reveal only after a match',
    () {
      for (final (key, move) in <(String, GameAction)>[
        ('blue', const Attack(3, 2)),
        ('parity', const Play(0)),
        ('zhou', const Advance(3, 0)),
        ('alliance', const Attack(3, 2)),
      ]) {
        final id = 'china.$key';
        final game = GameEngine(withEdits({id: programs[id]!}));
        final s = position(
          'china.hurrah',
          secrets: [id],
          extra: [
            troop(
              3,
              a,
              'china.t34',
              key == 'zhou' ? 1 : 0,
              front: key != 'zhou',
            ),
            troop(4, b, 'japan.ki27', 1),
          ],
        );
        final old = legacy.apply(s, a, move);
        final now = game.apply(s, a, move);
        compare(old, now, id);
        expect(
          now.events
              .where((e) => e.type == EventType.reveal)
              .map((e) => e.cardId),
          [id],
        );
        expect(now.state.b.secrets, isEmpty);
      }
      for (final key in ['mountainGun', 'pk36']) {
        final id = 'china.$key';
        final game = GameEngine(withEdits({id: programs[id]!}));
        final s = position(
          'china.cheer',
          extra: [
            troop(3, a, 'china.northeast', 1),
            troop(4, key == 'pk36' ? a : b, id, key == 'pk36' ? 2 : 1),
          ],
        );
        final move = key == 'pk36' ? const Play(0) : const Advance(3, 0);
        compare(legacy.apply(s, a, move), game.apply(s, a, move), id);
      }
    },
  );
  test('a delayed order still triggers once and expires at the right boundary after a save', () {
    for (final name in [
      'speed',
      'international',
      'solidarity',
      'yellowRiver',
      'mines',
      'conference',
      'victory',
      'guerrilla',
      'unity',
    ]) {
      final id = 'china.$name';
      final game = GameEngine(withEdits({id: programs[id]!}));
      var old = position(
        id,
        extra: [
          troop(3, a, 'china.t34', 1, front: name == 'victory'),
          troop(4, b, 'japan.haGo', 1),
          troop(5, b, 'japan.ki27', 2),
        ],
      );
      old = old.copyWith(a: old.a.copyWith(hand: [id, 'china.fireOnMe']));
      var current = old;
      void move(GameAction action) {
        final lhs = legacy.apply(old, old.active, action);
        final rhs = game.apply(current, current.active, action);
        compare(lhs, rhs, '$id ${action.toJson()}');
        old = lhs.state;
        current = MatchState.fromJson(
          jsonDecode(jsonEncode(rhs.state.toJson())) as Json,
        );
        expect(current.hash, rhs.state.hash);
      }

      move(const Play(0));
      if (name == 'solidarity' || name == 'conference') move(const Play(0));
      if (name == 'victory') move(const Attack(3, 2));
      move(const EndTurn());
      if (name == 'mines') {
        move(const Advance(4, 0));
      }
      move(const EndTurn());
      move(const EndTurn());
      move(const EndTurn());
    }
  });
  test(
    'one-shot redirect and order cancellation keep hidden slots and discards',
    () {
      for (final name in ['quiet', 'tooth']) {
        final id = 'china.$name';
        final game = GameEngine(withEdits({id: programs[id]!}));
        final state = position(
          'china.hurrah',
          secrets: [id],
          extra: [
            troop(3, a, 'china.t34', 0, front: true),
            troop(4, b, 'china.puppet', 1),
          ],
        );
        final action = name == 'quiet' ? const Play(0) : const Attack(3, 2);
        final turn = game.apply(state, a, action);
        compare(legacy.apply(state, a, action), turn, id);
        expect(
          turn.events.where((e) => e.type == EventType.reveal).single.cardId,
          id,
        );
      }
    },
  );
}
