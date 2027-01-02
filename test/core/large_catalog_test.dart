import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/deck/presets.dart';
import 'package:test/test.dart';

KPack library(String id, int count) {
  final hq = '$id.hq';
  final cards = [
    CardDef(id: hq, faction: id, kind: CardKind.headquarters, health: 20),
    for (var i = 1; i < count; i++)
      CardDef(
        id: '$id.$i',
        faction: id,
        kind: CardKind.infantry,
        cost: 2,
        operation: 1,
        attack: 2,
        health: 3,
        traits: const [Trait.guard],
      ),
  ];
  return KPack.create(
    id: 'lib.$id',
    rules: RuleBook(cards: cards, factions: [Faction(id, hq)]),
    locales: {
      'zh_CN': {for (final c in cards) 'name.${c.id}': c.id},
    },
    appearances: {
      for (final c in cards) c.id: const Appearance(color: 0xdddddd),
    },
  );
}

void main() {
  test('composed starter lists include entries beyond the first 64', () {
    KPack catalog(String id) => library(id, 15).change({
      'assets/presets.json': jsonBytes([
        for (var i = 1; i <= 40; i++)
          {
            'name': 'starter.$id.$i',
            'faction': id,
            'copies': {for (var j = 1; j <= 13; j++) '$id.$j': 3},
          },
      ]),
      'locale/zh_CN.json': jsonBytes({
        for (var i = 1; i <= 40; i++) 'starter.$id.$i': '$id $i',
      }),
    });
    final combined = catalog('one')
        .withMods([catalog('two'), catalog('three')]);
    final decks = presets(combined, strict: true);
    expect(decks.length, 120);
    expect(
      decks.map((d) => d.name),
      containsAll(['one 40', 'two 40', 'three 40']),
    );
  });
  test('large catalogs preserve all rows, art and network identity in either order', () {
    const n = CardLinter.cardLimit;
    final base = library('stock', n);
    final parts = [for (var i = 0; i < 4; i++) library('set$i', n)];
    final all = base.withMods(parts);
    expect(all.rules.cards.length, CardLinter.combinedCardLimit);
    expect(all.appearances.length, all.rules.cards.length + 1);
    expect(all.appearances, contains(all.id));
    expect(all.name('set3.4095'), 'set3.4095');
    expect(all.style('set3.4095').color, 0xdddddd);
    expect(
      all.networkRulesHash,
      base.withMods(parts.reversed).networkRulesHash,
    );
    expect(
      () => base.withMods([...parts, library('over', 2)]),
      throwsA(ModIssue.full),
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
  test(
    'individual archives still reject excessive counts and oversized JSON',
    () {
      expect(
        () => library('excess', CardLinter.cardLimit + 1),
        throwsFormatException,
      );
      final small = library('normal', 3);
      final words = jsonBytes({'id': 'x' * (2 * 1024 * 1024)});
      expect(
        () => small.change({'locale/zh_CN.json': words}),
        throwsFormatException,
      );
      expect(
        KPack.decode(small.encode()).networkRulesHash,
        small.networkRulesHash,
      );
    },
  );
}
