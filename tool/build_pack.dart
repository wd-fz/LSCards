import 'dart:io';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';
import 'package:lscards/deck/presets.dart';
import 'package:lscards/pack/kpack.dart';

import 'sound_bank.dart';

/// Rebuild from text sources. The pack itself holds the original art atlases
/// to avoid duplicating them in the repo. An optional argument replaces them.
void main(List<String> args) {
  final output = File('assets/harbor.kpack');
  final files = <String, Uint8List>{};
  if (args.isEmpty && output.existsSync()) {
    for (final file in [
      output,
      for (final a in FactionAddon.values) File(a.path),
    ]) {
      if (!file.existsSync()) continue;
      final previous = KPack.decode(file.readAsBytesSync());
      files.addAll(
        Map.fromEntries(
          previous.files.entries.where((e) => e.key.startsWith('assets/art/')),
        ),
      );
    }
  } else if (args.isNotEmpty && args.single != '--no-art') {
    final art =
        Directory(args.single)
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.webp'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    if (art.isEmpty) throw const FormatException('No WebP art found');
    for (final image in art) {
      files['assets/art/${image.uri.pathSegments.last}'] = image
          .readAsBytesSync();
    }
  }
  files.addAll(soundBank());
  final samples = Directory('content/sfx').listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final file in samples) {
    final name = file.uri.pathSegments.last;
    if (!name.endsWith('.wav')) continue;
    final key = 'assets/sfx/$name';
    if (files.containsKey(key)) throw FormatException('Duplicate cue: $name');
    files[key] = file.readAsBytesSync();
  }
  Object? source(String name) =>
      readJson(File('content/$name.json').readAsBytesSync());
  files['assets/training.json'] = jsonBytes(source('training'));
  files['assets/presets.json'] = jsonBytes(source('presets'));
  files['assets/rarity.json'] = jsonBytes(source('rarity'));
  final current = KPack.create(
    id: 'harbor',
    rules: RuleBook.fromJson({
      'cards': source('cards'),
      'factions': source('factions'),
    }),
    locales: {'zh_CN': asJson(source('zh_CN')).cast<String, String>()},
    appearances: asJson(source('appearance'))
        .map((k, v) => MapEntry(k, Appearance.fromJson(asJson(v)))),
    assets: files,
  );
  final counters = asJson(source('pre_counters'));
  final conversion = asJson(source('conversion'));
  final reinforcements = asJson(source('reinforcements'));
  final support = asJson(source('support'));
  final rally = asJson(source('rally'));
  final supply = asJson(source('supply'));
  final interdiction = asJson(source('interdiction'));
  final manuscript = asJson(source('manuscript'));
  final japan = asJson(source('japan'));
  final pack = current.change({
    'assets/japan.json': jsonBytes({...japan, 'current': current.rulesHash}),
    'assets/manuscript.json': jsonBytes({
      ...manuscript,
      'current': japan['prior'],
    }),
    'assets/interdiction.json': jsonBytes({
      ...interdiction,
      'current': manuscript['prior'],
    }),
    'assets/supply.json': jsonBytes({
      ...supply,
      'current': interdiction['prior'],
    }),
    'assets/rally.json': jsonBytes({...rally, 'current': supply['prior']}),
    'assets/support.json': jsonBytes({...support, 'current': rally['prior']}),
    'assets/reinforcements.json': jsonBytes({
      ...reinforcements,
      'current': support['prior'],
    }),
    'assets/conversion.json': jsonBytes({
      ...conversion,
      'current': reinforcements['prior'],
    }),
    'assets/pre_counters.json': jsonBytes({
      ...counters,
      'current': conversion['prior'],
    }),
    'assets/signals.json': jsonBytes({
      ...asJson(source('signals')),
      'current': counters['prior'],
    }),
    'assets/previous.json': jsonBytes({
      ...asJson(source('previous')),
      'current': counters['prior'],
    }),
  });
  if (pack.beforeJapan == null) {
    throw StateError('Unable to reconstruct 1.11 content');
  }
  if (pack.beforeManuscript == null) {
    throw StateError('Cannot reconstruct the 1.10 rules.');
  }
  if (pack.beforeInterdiction == null) {
    throw StateError('Cannot reconstruct the 1.9 rules.');
  }
  if (pack.beforeSupply == null) {
    throw StateError('Cannot reconstruct the 1.8 rules.');
  }
  if (pack.beforeRally == null) {
    throw StateError('Cannot reconstruct the 1.7.2 rules.');
  }
  if (pack.beforeSupport == null) {
    throw StateError('Cannot reconstruct the 1.7.1 rules.');
  }
  if (pack.beforeReinforcements == null) {
    throw StateError('Cannot reconstruct the 1.7.0 rules.');
  }
  if (pack.beforeConvert == null) {
    throw StateError('Cannot reconstruct the 1.6 rules.');
  }
  if (pack.beforeCounters == null) {
    throw StateError('Cannot reconstruct the 1.5.1 counter rules.');
  }
  if (pack.beforeSignals == null || pack.beforeAllyRule == null) {
    throw StateError(
      'Cannot reconstruct 1.3 or 1.2. Check the expansion and rarity tables.',
    );
  }
  if (pack.previousEdition == null) {
    throw StateError(
      'Cannot reconstruct the previous edition. Check content/previous.json.',
    );
  }
  presets(pack, strict: true);
  final addons = {for (final a in FactionAddon.values) a: _part(pack, a)};
  final core = _part(
    pack,
    null,
    excluded: {
      for (final layer in addons.values) ...layer.locales['zh_CN']!.keys,
    },
  );
  final joined = core.withAddons(addons);
  if (joined.rulesHash != pack.rulesHash ||
      joined.cosmeticHash != pack.cosmeticHash ||
      core.rulesHash != manuscript['prior']) {
    throw StateError('Expansion split changed the published card pool.');
  }
  for (final a in addons.entries) {
    presets(core.withAddons({a.key: a.value}), strict: true);
    _write(a.value, File(a.key.path));
  }
  _write(core, output);
}

void _write(KPack pack, File output) {
  final bytes = pack.encode();
  final verified = KPack.decode(bytes);
  if (verified.rulesHash != pack.rulesHash ||
      verified.cosmeticHash != pack.cosmeticHash) {
    throw StateError('Pack did not round-trip');
  }
  output.parent.createSync(recursive: true);
  output.writeAsBytesSync(bytes, flush: true);
  stdout.writeln(
    '${pack.rules.cards.length} cards, ${pack.files.length} files, ${bytes.length} bytes',
  );
  stdout.writeln(canonicalJson(pack.manifest));
}

// Keep the base manifest and every optional atlas independently loadable.
// Training that uses two factions is exposed only when both are available.
KPack _part(
  KPack full,
  FactionAddon? addon, {
  Set<String> excluded = const {},
}) {
  final optional = FactionAddon.values.map((a) => a.name).toSet();
  bool belongs(String id) =>
      addon == null ? !optional.contains(id) : id == addon.name;
  final factions = full.rules.factions.values.where((f) => belongs(f.id));
  final cards = full.rules.cards.values.where((c) => belongs(c.faction));
  final ids = {
    if (addon == null) full.id,
    ...factions.map((f) => f.id),
    ...cards.map((c) => c.id),
  };
  final looks = {for (final id in ids) id: full.style(id)};
  final art = looks.values.map((a) => a.art).toSet();
  List<Json> rows(String name) =>
      (readJson(full.files['assets/$name.json']!) as List)
          .map(asJson)
          .where((j) => belongs(j['faction'] as String))
          .toList();
  final lessons = rows('training');
  final decks = rows('presets');
  final words = full.locales['zh_CN']!;
  final keys = {
    for (final id in ids)
      for (final prefix in ['name', 'text', 'auto', 'theme', 'artTheme'])
        '$prefix.$id',
    for (final d in decks) d['name'],
    for (final lesson in lessons) ...[
      for (final suffix in ['title', 'topic', 'hint'])
        'training.${lesson['id']}.$suffix',
      'ui.steps.${lesson['id']}',
    ],
  };
  bool local(String key) =>
      addon == null ? !excluded.contains(key) : keys.contains(key);

  bool include(String path) {
    if (path.startsWith('assets/art/')) {
      return art.contains(path.substring('assets/art/'.length));
    }
    return switch (path) {
      'assets/manuscript.json' => addon == FactionAddon.china,
      'assets/japan.json' => addon == FactionAddon.japan,
      _ => addon == null && path.startsWith('assets/'),
    };
  }

  final assets = <String, Uint8List>{
    for (final e in full.files.entries)
      if (include(e.key)) e.key: e.value,
    'assets/training.json': jsonBytes(lessons),
    'assets/presets.json': jsonBytes(decks),
    if (addon != null)
      'assets/card-positions.json': jsonBytes([
        for (final (i, c) in full.rules.cards.values.indexed)
          if (belongs(c.faction)) i,
      ]),
  };
  return KPack.create(
    id: addon == null ? full.id : 'addon.${addon.name}',
    rules: RuleBook(factions: factions, cards: cards),
    locales: {
      'zh_CN': {
        for (final e in words.entries)
          if (local(e.key)) e.key: e.value,
      },
    },
    appearances: looks,
    assets: assets,
  );
}
