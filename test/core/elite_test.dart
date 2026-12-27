import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/draft.dart';
import 'package:lscards/deck/edit.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/card_draft.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/match_controller.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/vault.dart';
import 'package:test/test.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final rules = pack.rules;
  final ids = rules.mainFactions.map((f) => f.id);
  final elite = rules.cards.values.where((c) => c.rarity == Rarity.elite);
  test(
    'no ally-only nation issues elites, even in imported content or presets',
    () {
      expect(elite.length, 47);
      expect(elite.every((c) => ids.contains(c.faction)), isTrue);
      expect(presets(pack, strict: true).length, 10);
      for (final deck in presets(pack, strict: true)) {
        expect(
          deck.cards
              .map((id) => rules[id])
              .any((c) => c.eliteOutside(deck.faction)),
          isFalse,
        );
      }
      final invalid = CardDraft.newUnit(pack, '演习', faction: 'reef');
      final edited = invalid.copyWith(
        card: invalid.card.copyWith(rarity: Rarity.elite),
      );
      expect(
        edited.inspect(pack).map((d) => d.code),
        contains('rarity.allyElite'),
      );
      expect(() => edited.apply(pack, ''), throwsFormatException);
      final token = edited.copyWith(card: edited.card.copyWith(token: true));
      expect(
        token.inspect(pack).map((d) => d.code),
        contains('rarity.allyElite'),
      );
      final old = pack.beforeAllyRule!;
      expect(
        KPack.decode(old.encode()).rulesHash,
        pack.beforeSignals!.rulesHash,
      );
      expect(pack.rules['reef.dart'].rarity, Rarity.special);
    },
  );

  test(
    'each main as ally is barred from supplying elite cards at every gate',
    () {
      for (final main in ids) {
        final starter = Deck.starter(rules, main, '本部');
        for (final card in elite) {
          final single = Deck('单卡', main, []);
          if (card.faction == main) {
            expect(single.additionIssue(rules, card.id), isNull);
            continue;
          }
          expect(single.additionIssue(rules, card.id), DeckIssue.allyElite);
          final deck = Deck('外军', main, [
            card.id,
            ...starter.cards.skip(1),
          ], ally: card.faction);
          expect(deck.inspect(rules), {DeckIssue.allyElite});
          expect(() => Deck.fromCode(deck.code, rules), throwsFormatException);
          expect(
            () =>
                GameEngine(rules)
                    .start(starter.loadout, deck.loadout, seed: 61),
            throwsFormatException,
          );
          expect(
            () => MatchController.start(
              pack,
              Lineup(a: deck, b: starter, seed: 72),
            ),
            throwsFormatException,
          );
        }
        for (final ally in rules.factions.keys.where((id) => id != main)) {
          final empty = Deck('征召', main, [], ally: ally);
          final filled = empty.fill(rules);
          filled.validate(rules);
          expect(
            filled.cards.every((id) => !rules[id].eliteOutside(main)),
            isTrue,
          );
          var draft = Draft(rules, empty, 24);
          for (var i = 0; i < 39; i++) {
            expect(
              draft.offers.every((id) => !rules[id].eliteOutside(main)),
              isTrue,
            );
            draft = draft.choose(i % draft.offers.length);
          }
          expect(draft.complete, isTrue);
        }
      }
    },
  );

  test(
    'an ally with only elites cannot fill the final gap or trap a draft',
    () {
      final own = rules.cards.values
          .where(
            (c) =>
                c.faction == 'tide' &&
                c.rarity == Rarity.standard &&
                c.collectible,
          )
          .take(9);
      final scarce = RuleBook(
        cards: [...own, ...elite.where((c) => c.faction == 'ridge')],
        factions: [rules.primary('tide'), rules.primary('ridge')],
      );
      final empty = Deck('小队', 'tide', [], ally: 'ridge');
      expect(empty.fill(scarce).cards.length, 36);
      expect(Draft(scarce, empty, 12).offers, isEmpty);
    },
  );

  test(
    '1.2 games and mixed pre-elite lineups can resume, but cannot start again',
    () async {
      final previous = pack.beforeAllyRule!;
      final saved = MatchLog.decode(
        File('docs/replays/v1.2.0.txt').readAsStringSync(),
      );
      expect(saved.rulesHash, previous.rulesHash);
      expect(ReplayTimeline.verify(pack, saved).winner, isNotNull);
      final home = Deck.starter(previous.rules, 'ridge', '守军');
      final old = Deck('旧盟国', 'ridge', [
        'tide.admiral',
        ...home.cards.skip(1),
      ], ally: 'tide');
      final setup = Lineup(a: old, b: home, seed: 81);
      final initial = GameEngine.replayV3(previous.rules)
          .start(old.loadout, home.loadout, seed: 81);
      final record = MatchLog(
        setup: setup,
        rulesHash: previous.rulesHash,
        rulesRevision: 3,
        actions: [],
        finalHash: initial.hash,
      );
      final store = MemoryStore();
      await store.put('matches.v2.${previous.rulesHash}.active', record.code);
      final vault = BattleVault(store, pack);
      final game = MatchController.resume(pack, (await vault.pending())!);
      addTearDown(game.close);
      expect((await game.dispatch(Side.a, const Resign())).accepted, isTrue);
      await vault.save(game);
      expect((await vault.stats()).recent.single.replay(pack).winner, Side.b);
      expect(await vault.pending(), isNull);
      expect(() => MatchController.start(pack, setup), throwsFormatException);
      final current = MatchLog(
        setup: setup,
        rulesHash: pack.rulesHash,
        actions: [],
        finalHash: initial.hash,
      );
      expect(() => ReplayTimeline.verify(pack, current), throwsFormatException);
    },
  );
}
