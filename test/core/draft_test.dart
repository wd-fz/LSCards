import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/draft.dart';
import 'package:lscards/deck/edit.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

void main() {
  final pack = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  test('drafting in all main nations produces legal, reproducible lineups', () {
    for (final faction in pack.rules.mainFactions.map((f) => f.id)) {
      for (var seed = 1; seed <= 12; seed++) {
        final initial = Deck('Draft', faction, []);
        var a = Draft(pack.rules, initial, seed);
        var b = Draft(pack.rules, initial, seed);
        for (var i = 0; i < deckSize; i++) {
          expect(a.offers, b.offers);
          expect(a.offers.toSet().length, inInclusiveRange(1, 3));
          final pick = (i + seed) % a.offers.length;
          a = a.choose(pick);
          b = b.choose(pick);
        }
        expect(a.complete, isTrue);
        expect(a.offers, isEmpty);
        expect(a.deck.alliedCount(pack.rules), lessThanOrEqualTo(allyLimit));
        expect(a.deck.curve(pack.rules).reduce((a, b) => a + b), deckSize);
        expect(a.deck.code, b.deck.code);
      }
    }
  });

  test('draft avoids an undersized coalition, and auto-fill preserves the original cards', () {
    final small = RuleBook(
      factions: [
        for (final f in ['a', 'b', 'c']) Faction(f, 'hq.$f'),
      ],
      cards: [
        for (final (name, n) in [('a', 7), ('b', 1), ('c', 3)])
          for (var i = 0; i < n; i++)
            CardDef(id: '$name.$i', faction: name, kind: CardKind.infantry),
      ],
    );
    final starting = Deck('Test', 'a', ['a.0']);
    var draft = Draft(small, starting, 19);
    for (var i = 0; i < deckSize - 1; i++) {
      expect(draft.offers, isNot(contains('b.0')));
      draft = draft.choose(0);
    }
    expect(draft.complete, isTrue);
    final filled = starting.fill(small);
    expect(filled.cards.first, 'a.0');
    expect(filled.inspect(small), isEmpty);
    expect(Draft(small, Deck('Test', 'b', []), 5).offers, isEmpty);
  });
}
