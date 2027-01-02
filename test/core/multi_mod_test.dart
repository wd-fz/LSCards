import 'dart:convert';
import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import '../../tool/test_archives.dart' show testArchive;

void main() {
  final base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  KPack example(String name) =>
      KPack.decode(testArchive('docs/examples/$name.kpack').readAsBytesSync());

  KPack project(String id, {String nation = 'faction'}) => base.newMod(
    ModProfile(id: id, title: '模组$id'),
    FactionProfile(
      id: nation,
      title: '国$id',
      headquarters: '总部$id',
      color: 0x80cf44,
    ),
    template: 'tide',
    starter: true,
  );

  // Match the size of the three workshop releases without shipping mod assets.
  KPack catalog(String id, int size, {int? styles}) {
    final nation = '$id.country';
    final cards = [
      CardDef(
        id: '$id.hq',
        faction: nation,
        kind: CardKind.headquarters,
        health: 20,
      ),
      for (var i = 1; i < size; i++)
        CardDef(
          id: '$id.$i',
          faction: nation,
          kind: CardKind.infantry,
          health: 1,
          attack: 1,
        ),
    ];
    return KPack.create(
      id: id,
      rules: RuleBook(
        cards: cards,
        factions: [Faction(nation, cards.first.id)],
      ),
      locales: {
        'zh_CN': {'name.$id': id},
      },
      appearances: {
        for (final card in cards) card.id: const Appearance(),
        for (var i = size; i < (styles ?? size); i++)
          '$id.extra.$i': const Appearance(),
      },
    );
  }

  test(
    'large combinations preserve every card and appearance in either order',
    () {
      final a = catalog('alpha', 561, styles: 577);
      final b = catalog('bravo', 622, styles: 630);
      final c = catalog('charlie', 504, styles: 505);
      expect(
        base.withMods([a, b]).rules.cards,
        hasLength(base.rules.cards.length + 1183),
      );
      final mods = [a, b, c];
      final mixed = base.withMods(mods);
      expect(mixed.rules.cards, hasLength(base.rules.cards.length + 1687));
      expect(mixed.appearances.length, greaterThan(2048));
      final sources = [base, ...mods];
      expect(mixed.appearances.keys.toSet(), {
        ...sources.expand((p) => p.appearances.keys),
        mixed.id,
      });
      expect(
        mixed.rules.cards.keys.toSet(),
        sources.expand((p) => p.rules.cards.keys).toSet(),
      );
      expect(
        mixed.networkRulesHash,
        base.withMods(mods.reversed).networkRulesHash,
      );
    },
  );

  test('single archives and the combined library still have hard limits', () {
    expect(
      () => catalog('oversize', CardLinter.cardLimit + 1),
      throwsFormatException,
    );
    expect(
      () => catalog('styles', 2, styles: KPack.styleLimit + 1),
      throwsFormatException,
    );
    // An importable archive has a lower ceiling than the in-memory union.
    final full = catalog('a', CardLinter.cardLimit).withMod(catalog('b', 2));
    expect(full.rules.cards, hasLength(CardLinter.cardLimit + 2));
    expect(() => KPack.decode(full.encode()), throwsFormatException);
    final styles = [
      for (var i = 0; i < KPack.combinedStyleLimit; i += KPack.styleLimit)
        catalog(
          'styles$i',
          1,
          styles: (KPack.combinedStyleLimit - i).clamp(1, KPack.styleLimit),
        ),
    ];
    // Multi-mod libraries also have a style for the combined ID.
    expect(() => styles.first.withMods(styles.skip(1)), throwsA(ModIssue.full));
  });

  test('three independent packages preserve all cards and produce a portable order', () {
    final mods = [example('relay'), example('buoy'), example('watch')];
    final mixed = base.withMods(mods);
    final reverse = base.withMods(mods.reversed);
    expect(base.withMods([]), same(base));
    expect(mixed.networkRulesHash, reverse.networkRulesHash);
    expect(mixed.id, reverse.id);
    expect(mixed.rules.cards.keys, reverse.rules.cards.keys);
    expect(mixed.rules.factions.keys, reverse.rules.factions.keys);
    expect(mixed.rules.cards.length, base.rules.cards.length + 33);
    expect(mixed.restoredCatalog, isNull);
    for (final source in [base, ...mods]) {
      expect(
        mixed.rules.factions.keys,
        containsAll(source.rules.factions.keys),
      );
      expect(
        mixed.rules.definitions.keys,
        containsAll(source.rules.definitions.keys),
      );
      for (final id in source.rules.cards.keys) {
        expect(mixed.rules[id].toJson(), source.rules[id].toJson());
        expect(mixed.name(id), source.name(id));
      }
      for (final faction in source.rules.mainFactions) {
        final deck = Deck.starter(mixed.rules, faction.id, '试战');
        expect(deck.inspect(mixed.rules), isEmpty);
      }
      expect(mixed.rulesForLog(source.rulesHash), same(mixed));
    }
    final expected = [base, ...mods].expand((p) => presets(p, strict: true));
    expect(
      presets(mixed, strict: true).map((v) => v.code),
      unorderedEquals(expected.map((v) => v.code)),
    );
  });

  test('workshop defaults keep references, icons, text, TCTE, scripts and presets local', () {
    final icon = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    KPack order(KPack source) => source.withCard(
      CardDef(
        id: 'custom.1',
        faction: 'faction',
        kind: CardKind.order,
        cost: 2,
        script: 'on deploy { let u = summon(me, "faction.unit-1"); }',
        abilities: [
          Ability(Trigger.deploy, [
            const Effect(EffectType.create, token: 'faction.unit-2', amount: 1),
          ], condition: const Check(Predicate.nation, key: 'faction')),
        ],
      ),
      title: '指令${source.id}',
      text: '带来增援',
      appearance: source.style('faction.hq'),
    );
    final left = order(project('left'));
    final right = order(project('right'))
        .withFactionIcon('faction', icon)
        .change({
          'assets/presets.json': jsonBytes([
            {
              'name': 'name.right',
              'faction': 'faction',
              'copies': {
                for (var i = 1; i <= 10; i++)
                  'faction.unit-$i': i == 10 ? 3 : 4,
              },
            },
          ]),
        });
    final before = right.manifest;
    final result = base.withMods([right, left]);
    final faction = result.rules.factions.values.singleWhere(
      (v) => result.name(v.id) == '国right',
    );
    expect(faction.id, isNot('faction'));
    expect(result.name('faction'), '国left');
    expect(result.name(faction.hq), '总部right');
    expect(result.factionIcon(faction.id), icon);
    expect(result.factionIcon('faction'), isNull);
    final card = result.rules.cards.values.singleWhere(
      (c) => result.name(c.id) == '指令right',
    );
    expect(card.faction, faction.id);
    expect(card.id, isNot('custom.1'));
    expect(card.dependencies, hasLength(2));
    for (final id in card.dependencies) {
      expect(result.rules[id].faction, faction.id);
    }
    expect(card.abilities.single.checks.single.key, faction.id);
    expect(
      presets(
        result,
        strict: true,
      ).singleWhere((d) => d.faction == faction.id).cards,
      hasLength(39),
    );
    expect(base.withMods([left, right]).rulesHash, result.rulesHash);
    expect(right.manifest, before);
    expect(right.name('custom.1'), '指令right');
  });

  test('reject explicit overlaps and divergent keywords while deduplicating identical definitions', () {
    final a = project('first', nation: 'east');
    final b = project('second', nation: 'west');
    final c = project('third', nation: 'east');
    expect(() => base.withMods([a, c]), throwsA(ModIssue.modConflict));
    expect(() => base.withMods([a, a]), throwsA(ModIssue.modConflict));
    final tag = ScriptKeyword(id: 'tag', name: '月色', source: '');
    KPack bind(KPack p, ScriptKeyword k) => p.change({
      'rules/keywords.json': jsonBytes([k.toJson()]),
    });
    final one = bind(a, tag);
    final two = bind(b, tag);
    expect(base.withMods([one, two]).rules.definitions.keys, ['tag']);
    expect(
      () => base.withMods([one, bind(b, tag.copyWith(name: '异义'))]),
      throwsA(ModIssue.modConflict),
    );
    expect(
      () => base.withMods([a, project('dup', nation: 'tide')]),
      throwsA(ModIssue.stockConflict),
    );
  });

  test(
    'same art path with different bytes still yields both illustrations',
    () {
      final a = project('one', nation: 'east');
      final b = project('two', nation: 'west');
      final path = 'assets/art/${b.style("west.hq").art}';
      final other = base.artwork('ridge.hq')!;
      expect(other, isNot(equals(b.artwork('west.hq'))));
      final mixed = base.withMods([
        b.change({path: other}),
        a,
      ]);
      expect(mixed.artwork('west.hq'), other);
      expect(mixed.artwork('east.hq'), a.artwork('east.hq'));
      expect(mixed.artwork('tide.hq'), base.artwork('tide.hq'));
    },
  );
}
