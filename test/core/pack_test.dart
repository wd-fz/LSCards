import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:test/test.dart';

import '../../tool/bundled_pack.dart';

Uint8List zip(Map<String, Uint8List> entries) {
  final archive = Archive();
  for (final e in entries.entries) {
    archive.addFile(ArchiveFile.bytes(e.key, e.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  late Uint8List bytes;
  late KPack pack;
  late KPack small;
  setUpAll(() {
    bytes = expandedCatalog().encode();
    pack = KPack.decode(bytes);
    small = pack.change({
      for (final path in pack.files.keys.where(
        (p) => p.startsWith('assets/art/'),
      ))
        path: null,
    });
  });

  test('bundled source pack: all kinds, all traits, all rarities and no diagnostics', () {
    expect(pack.rules.cards.length, 604);
    expect(pack.rules.factions.length, 12);
    expect(pack.rules.cards.values.where((c) => c.collectible).length, 567);
    expect(
      pack.rules.cards.values.map((c) => c.kind).toSet(),
      CardKind.values.toSet(),
    );
    expect(
      pack.rules.cards.values.expand((c) => c.traits).toSet(),
      Trait.values.where((t) => !t.runtimeOnly).toSet(),
    );
    expect(const CardLinter().check(pack.rules), isEmpty);
    for (final card in pack.rules.cards.values) {
      expect(pack.name(card.id), isNot(card.id));
      if (card.traits.isNotEmpty ||
          card.abilities.isNotEmpty ||
          card.maneuver != null ||
          card.id == 'china.hq') {
        expect(pack.description(card.id), isNotEmpty);
      } else {
        expect(pack.description(card.id), isEmpty);
      }
      expect(pack.artwork(card.id), isNotNull);
      expect(small.artwork(card.id), isNull);
    }
    expect(ascii.decode(pack.sound('attack')!.sublist(0, 4)), 'RIFF');
    expect(pack.sound('absent'), isNull);
    expect(pack.style('ridge.basalt').foil, isTrue);
    expect(pack.style('tide.hq').columns, 4);
    expect(pack.rulesHash, small.rulesHash);
    expect(pack.cosmeticHash, isNot(small.cosmeticHash));
  });

  test('round trip retains hashes, text and valid memory-only cache', () {
    final bytes = small.encode();
    final cache = PackCache();
    final copy = cache.load(bytes);
    expect(cache.load(Uint8List.fromList(bytes)), same(copy));
    expect(copy.rulesHash, small.rulesHash);
    expect(copy.cosmeticHash, small.cosmeticHash);
    expect(copy.rules.toJson(), small.rules.toJson());
    expect(copy.locales, small.locales);
    expect(() => copy.files.clear(), throwsUnsupportedError);
    expect(() => copy.files.values.first[0] = 1, throwsUnsupportedError);
    expect(() => copy.locales.values.first.clear(), throwsUnsupportedError);
  });

  test('locales, sound, image or style affect only the cosmetic digest', () {
    for (final patch in <Map<String, Uint8List?>>[
      {
        'locale/zh_CN.json': jsonBytes({'name.tide': '改名'}),
      },
      {
        'locale/en.json': jsonBytes({'name.tide': 'Harbor'}),
      },
      {
        'assets/art/alternate.png': Uint8List.fromList([1, 2, 3]),
      },
      {'assets/sfx/death.wav': null},
      {
        'assets/appearance.json': jsonBytes({
          'tide.scout': {'zoom': 1.7},
        }),
      },
    ]) {
      final edited = small.change(patch);
      expect(edited.rulesHash, small.rulesHash);
      expect(edited.cosmeticHash, isNot(small.cosmeticHash));
    }
    final camera = pack.style('tide.scout').copyWith(ink: .8, zoom: 1.9, y: .4);
    final copy = small.withCard(
      small.rules['tide.scout'],
      title: '改名',
      text: '预览',
      appearance: camera,
    );
    expect(copy.rulesHash, small.rulesHash);
    expect(copy.style('tide.scout').toJson(), camera.toJson());
  });

  test(
    'rules hash canonicalizes keys but detects any changed numeric field',
    () {
      const path = 'rules/cards.json';
      final rows = (readJson(small.files[path]!) as List<Object?>)
          .map(asJson)
          .toList();
      final pretty = const JsonEncoder.withIndent('  ').convert(
        rows
            .map(
              (r) =>
                  Map<String, Object?>.fromEntries(r.entries.toList().reversed),
            )
            .toList(),
      );
      expect(
        small.change({path: utf8.encode(pretty)}).rulesHash,
        small.rulesHash,
      );
      final original = rows[2];
      for (final field in ['cost', 'attack', 'health', 'operation']) {
        rows[2] = {...original, field: (original[field] as int) + 1};
        final changed = small.change({path: jsonBytes(rows)});
        expect(changed.rulesHash, isNot(small.rulesHash));
        expect(changed.cosmeticHash, small.cosmeticHash);
      }
      expect(
        small.change({
          'rules/variant.json': jsonBytes({'value': 1}),
        }).rulesHash,
        isNot(small.rulesHash),
      );
    },
  );

  test('reject unsafe, missing, corrupted and incompatible archives', () {
    final files = {...small.files, 'manifest.json': jsonBytes(small.manifest)};
    for (final path in [
      '../outside',
      'assets/art/../../x',
      '/assets/x',
      'assets\\bad',
      'notes/unknown.txt',
    ]) {
      expect(
        () => KPack.decode(zip({...files, path: Uint8List(1)})),
        throwsFormatException,
      );
    }
    for (final patch in <Json>[
      {'engine': 9},
      {'rulesHash': 'bad'},
      {'cosmeticHash': 'bad'},
    ]) {
      expect(
        () => KPack.decode(
          zip({
            ...files,
            'manifest.json': jsonBytes({...small.manifest, ...patch}),
          }),
        ),
        throwsFormatException,
      );
    }
    expect(
      () => KPack.decode(zip({...files}..remove('rules/cards.json'))),
      throwsFormatException,
    );
    expect(() => KPack.decode(Uint8List(24)), throwsFormatException);
    expect(
      () => KPack.decode(Uint8List.sublistView(bytes, 0, 100)),
      throwsFormatException,
    );
    expect(
      () => KPack.decode(
        zip({
          ...files,
          'rules/cards.json': jsonBytes([{}, {}]),
        }),
      ),
      throwsFormatException,
    );
  });

  test('linter reports invalid tokens, targets, HQ, bounds, timing and tree fields', () {
    final wrong = CardDef(
      id: 'bad',
      faction: 'missing',
      kind: CardKind.infantry,
      cost: 25,
      operation: -1,
      attack: 65,
      health: 0,
      armor: 1,
      abilities: [
        Ability(Trigger.turnStart, [
          const Effect(EffectType.damage, selector: Selector(Target.manual)),
          const Effect(EffectType.summon, token: 'unknown'),
          const Effect(EffectType.grant),
          const Effect(EffectType.cancel),
        ], condition: Group(Junction.not, [])),
        Ability(Trigger.enemyAttack, []),
      ],
    );
    final rules = RuleBook(
      cards: [wrong],
      factions: [const Faction('a', 'no_hq')],
    );
    final problems = const CardLinter().check(rules);
    expect(
      problems.where((d) => d.isError).map((d) => d.code),
      containsAll([
        'hq.missing',
        'faction.missing',
        'cost.range',
        'operation.range',
        'attack.range',
        'health.range',
        'armor.invalid',
        'manual.timing',
        'token.missing',
        'trait.missing',
        'cancel.timing',
        'group.arity',
        'trigger.invalid',
        'effects.empty',
      ]),
    );
    final free = small.rules['tide.scout'].copyWith(cost: 0);
    final warning = const CardLinter().inspect(free, small.rules).single;
    expect(warning.code, 'cost.free');
    expect(warning.severity, Severity.warning);
    expect(
      const CardLinter().inspect(free.copyWith(cost: 1), small.rules),
      isEmpty,
    );
  });

  test(
    'JSON with unbounded nesting is rejected before parsing condition nodes',
    () {
      expect(
        () => readJson(utf8.encode('${'[' * 80}true${']' * 80}')),
        throwsFormatException,
      );
      expect(() => readJson(Uint8List(3 * 1024 * 1024)), throwsFormatException);
    },
  );
}
