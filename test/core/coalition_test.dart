import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/draft.dart';
import 'package:lscards/deck/edit.dart';
import 'package:lscards/deck/library.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/sandbox.dart';
import 'package:lscards/state/store.dart';
import 'package:test/test.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final rules = pack.rules;
  final engine = GameEngine(rules);
  final pool = rules.cards.values.where((c) => c.collectible);
  final main = rules.mainFactions.map((f) => f.id);

  test('十国支援牌各两张，每套联合预组四张', () {
    final added = pool
        .where(
          (c) =>
              pack.beforeRally!.rules.cards.containsKey(c.id) &&
              !pack.beforeSupport!.rules.cards.containsKey(c.id),
        )
        .toList();
    expect(added, hasLength(20));
    expect(
      added.map((c) => pack.style(c.id).index),
      unorderedEquals(List.generate(20, (i) => i)),
    );
    for (final f in pack.beforeManuscript!.rules.factions.values) {
      final pair = added.where((c) => c.faction == f.id);
      expect(pair, hasLength(2));
      expect(pair.where((c) => c.kind.isUnit), hasLength(1));
      expect(
        pair.where(
          (c) => c.kind == (f.allyOnly ? CardKind.counter : CardKind.order),
        ),
        hasLength(1),
      );
    }
    final ids = added.map((c) => c.id).toSet();
    final decks = presets(pack.beforeManuscript!, strict: true);
    expect(
      decks.expand((d) => d.cards).where(ids.contains),
      unorderedEquals(ids),
    );
    for (final deck in decks) {
      expect(deck.cards.where(ids.contains), hasLength(4));
    }
  });

  test('paired starters collectively showcase every nation and round trip', () {
    final templates = presets(pack, strict: true);
    expect(
      templates.map((d) => d.faction),
      unorderedEquals([...main, "china", "china", "japan"]),
    );
    expect(
      templates.map((d) => d.ally).whereType<String>(),
      unorderedEquals(
        rules.factions.values.where((f) => f.allyOnly).map((f) => f.id),
      ),
    );
    expect(templates.map((d) => d.name).toSet(), hasLength(templates.length));
    final newCards = strings(
      asJson(readJson(pack.files['assets/signals.json']!))['added'],
    );
    expect(newCards, hasLength(20));
    expect(
      templates.expand((d) => d.cards).where(newCards.contains),
      unorderedEquals(newCards),
    );
    for (final template in templates) {
      expect(
        template.alliedCount(rules),
        template.ally == null ? 0 : allyLimit,
      );
      expect(template.inspect(rules), isEmpty);
      final restored = Deck.fromCode(template.code, rules);
      expect(restored.cards, template.cards);
      expect(restored.ally, template.ally);
    }
  });

  test(
    'all 77 coalitions fill, round-trip and start with a separate 20 HP HQ',
    () {
      expect(main.length, 7);
      expect(deckSize, 39);
      expect(allyLimit, 12);
      for (final primary in main) {
        final solo = Deck.starter(rules, primary, 'solo');
        expect(solo.cards.toSet(), hasLength(39));
        expect(solo.partner(rules), isNull);
        for (final ally in rules.factions.keys.where((n) => n != primary)) {
          final coalition = Deck(
            'coalition',
            primary,
            [],
            ally: ally,
          ).fill(rules);
          expect(coalition.inspect(rules), isEmpty);
          expect(coalition.alliedCount(rules), 12);
          expect(Deck.fromCode(coalition.code, rules).ally, ally);
          final s = engine.start(coalition.loadout, solo.loadout, seed: 97);
          expect(s.a.hand.length, 4);
          expect(s.b.hand.length, 5);
          expect(s.a.deck.length, 35);
          expect(s.b.deck.length, 34);
          expect([...s.a.hand, ...s.a.deck], unorderedEquals(coalition.cards));
          expect(s.piece(1)!.cardId, rules.primary(primary).hq);
          expect(s.piece(1)!.health, 20);
          expect(s.piece(1)!.slot, 0);
          expect(s.piece(2)!.health, 20);
          final invalid = Deck('third', primary, [
            pool
                .firstWhere((c) => c.faction != primary && c.faction != ally)
                .id,
          ], ally: ally);
          expect(invalid.inspect(rules), contains(DeckIssue.allies));
        }
      }
    },
  );

  test(
    'ally-only nations can draft as partners, never provide headquarters',
    () async {
      for (final f in rules.factions.values.where((f) => f.allyOnly)) {
        final draft = Deck('invalid', f.id, []);
        expect(draft.inspect(rules), contains(DeckIssue.faction));
        expect(Draft(rules, draft, 24).offers, isEmpty);
        expect(
          () => engine.start(draft.loadout, draft.loadout, seed: 3),
          throwsFormatException,
        );
        final card = pool.firstWhere((c) => c.faction == f.id);
        final trial = sandbox(pack, card.id, pack);
        expect(trial.session.view!.hand.first, card.id);
        expect(main, contains(trial.session.view!.me.faction));
        await trial.session.close();
        var run = Draft(rules, Deck('ally', main.first, [], ally: f.id), 31);
        for (var i = 0; i < deckSize; i++) {
          expect(
            run.offers,
            everyElement(
              predicate<String>(
                (id) => [f.id, main.first].any(rules[id].belongsTo),
              ),
            ),
          );
          final position = run.offers.indexWhere(
            (id) => rules[id].faction == f.id,
          );
          run = run.choose(position < 0 ? 0 : position);
        }
        expect(run.complete, isTrue);
      }
    },
  );

  test('the editor, validator and draft agree on every rarity limit', () {
    for (final f in rules.factions.values) {
      expect(
        pool.where((c) => c.faction == f.id),
        hasLength(switch (f.id) {
          'china' => 130,
          'japan' => 47,
          _ => f.allyOnly ? 25 : 53,
        }),
      );
      for (final (rarity, max) in [
        (Rarity.standard, 4),
        (Rarity.limited, 3),
        (Rarity.special, 2),
        (Rarity.elite, 1),
      ]) {
        if (rarity == Rarity.elite && f.allyOnly) {
          expect(
            pool.where((c) => c.faction == f.id && c.rarity == rarity),
            isEmpty,
          );
          continue;
        }
        final c = pool.firstWhere(
          (c) => c.faction == f.id && c.rarity == rarity,
        );
        expect(c.copyLimit, max);
        final primary = f.allyOnly ? main.first : f.id;
        final legal = Deck('x', primary, List.filled(max, c.id));
        expect(legal.inspect(rules), {DeckIssue.size});
        expect(legal.additionIssue(rules, c.id), DeckIssue.copies);
        expect(
          legal.copyWith(cards: [...legal.cards, c.id]).inspect(rules),
          contains(DeckIssue.copies),
        );
        expect(legal.fill(rules).counts[c.id], max);
        final code = CardDraft.load(pack, c.id).share(pack, pack);
        expect(CardDraft.fromCode(code).card.rarity, rarity);
      }
    }
    final base = rules['tide.scout'].toJson()..remove('rarity');
    expect(CardDef.fromJson(base).rarity, Rarity.standard);
    expect(
      () => CardDef.fromJson({...base, 'rarity': 'invalid'}),
      throwsArgumentError,
    );
  });

  test('legacy 24-card lists retain picks while malformed lists are not silently repaired', () async {
    final ids = [
      'tide.scout',
      'tide.guard',
      'tide.fog',
      'tide.eel',
      'tide.coast',
      'tide.tern',
      'ridge.guard',
      'ridge.jam',
    ];
    final list = Deck('legacy', 'tide', [...ids, ...ids, ...ids]);
    final loaded = Deck.fromCode(list.code, rules);
    expect(loaded.cards.take(24), list.cards);
    expect(loaded.inspect(rules), isEmpty);
    final invalid = Deck('broken', 'tide', List.filled(24, 'tide.scout'));
    expect(() => Deck.fromCode(invalid.code, rules), throwsFormatException);
    final store = MemoryStore();
    final raw = jsonEncode([list.toJson(), invalid.toJson()]);
    await store.put('decks.v1.harbor', raw);
    final saved = await DeckLibrary(store, pack.id, rules).load();
    expect(saved.first.cards, loaded.cards);
    expect(saved.last.cards, invalid.cards);
    expect(await store.get('decks.v1.harbor'), raw);
  });

  test(
    'no duplicate illustrations or reminders on the 567 collectible faces',
    () {
      expect(pool.map((c) => pack.name(c.id)).toSet().length, pool.length);
      final tiles = <(String, int)>{};
      for (final c in pool) {
        final look = pack.style(c.id);
        expect(tiles.add((look.art, look.index)), isTrue, reason: c.id);
        final text = pack.description(c.id);
        for (final t in c.traits) {
          expect(text, contains(pack.lookup('trait.${t.name}')), reason: c.id);
        }
        if (c.abilities.isEmpty && c.maneuver == null) {
          expect(text, isNot(contains('。')), reason: c.id);
          expect(text, isNot(contains('，')), reason: c.id);
        }
        expect(text, isNot(contains('阵亡时')), reason: c.id);
        for (final ab in c.abilities) {
          if (ab.trigger == Trigger.death) {
            expect(text, contains('亡计'), reason: c.id);
          }
          if (ab.trigger == Trigger.deploy && c.kind.isUnit) {
            expect(text, contains('部署'), reason: c.id);
          }
        }
      }
    },
  );

  test('every collectible is playable with appropriate targets, and every counter can trigger', () {
    final homes = main.toList();
    for (final c in pool) {
      final home = main.contains(c.faction) ? c.faction : homes.first;
      final away = homes.firstWhere((f) => f != home);
      final trigger = c.kind == CardKind.counter
          ? c.abilities.firstOrNull
          : null;
      final filter = trigger?.condition;
      final needed = filter is Check && filter.test == Predicate.kind
          ? filter.kind
          : null;
      CardDef find(CardKind? k) => pool.firstWhere(
        (v) =>
            v.kind ==
                (k == CardKind.headquarters
                    ? CardKind.infantry
                    : k ?? CardKind.infantry) &&
            v.choices.isEmpty,
      );
      final ally = find(c.choices.firstOrNull?.kind);
      final other = find(needed ?? c.choices.firstOrNull?.kind);
      final attacker = other.kind.isUnit ? other : find(null);
      final start = MatchState(
        a: Commander(
          faction: home,
          credits: creditLimit,
          capacity: creditLimit,
          hand: [c.id, if (c.choosesHand) 'tide.scout'],
          deck: List.filled(8, 'tide.scout'),
        ),
        b: Commander(
          faction: away,
          credits: 12,
          capacity: 12,
          hand: [other.id],
          deck: List.filled(8, 'ridge.guard'),
        ),
        phase: Phase.battle,
        turn: 13,
        rng: 255,
        nextUid: 5,
        pieces: [
          Piece.deploy(
            1,
            Side.a,
            rules[rules.primary(home).hq],
            0,
            fresh: false,
          ),
          Piece.deploy(
            2,
            Side.b,
            rules[rules.primary(away).hq],
            0,
            fresh: false,
          ),
          Piece.deploy(3, Side.a, ally, 1, fresh: false),
          Piece.deploy(
            4,
            Side.b,
            attacker,
            0,
            fresh: false,
          ).copyWith(lane: Lane.front),
        ],
      );
      final plays = engine.view(start, Side.a).legal.whereType<Play>();
      expect(plays, isNotEmpty, reason: c.id);
      final result = engine.apply(start, Side.a, plays.first);
      expect(result.accepted, isTrue, reason: c.id);
      expect(
        result.state.hash,
        engine
            .apply(start, Side.a, GameAction.fromJson(plays.first.toJson()))
            .state
            .hash,
      );
      // The six event-specific reactions are exercised in china_test.dart.
      if (c.kind == CardKind.counter && trigger == null) {
        expect(c.faction, 'china');
        expect(result.state.a.secrets, [c.id]);
      }
      if (trigger != null) {
        final turn = engine.apply(result.state, Side.a, const EndTurn()).state;
        final options = engine.view(turn, Side.b).legal;
        final reaction = trigger.trigger == Trigger.enemyAttack
            ? options.whereType<Attack>().first
            : options.whereType<Play>().first;
        final outcome = engine.apply(turn, Side.b, reaction);
        expect(
          outcome.events.where((e) => e.type == EventType.reveal).single.cardId,
          c.id,
        );
        expect(outcome.state.a.discard, contains(c.id));
      }
    }
  });
}
