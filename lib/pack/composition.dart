part of 'kpack.dart';

// Only the published workshop archives may restore historic training and
// replay patches. Never trust a user-controlled filename or package ID.
const _historicMods = {
  // Official 1.0.1 archives retain the historic rules, decks and lessons.
  'a758bb176e7bd6d5bc48670f0782d4429e5f0941e85e30f53aad778d0ab62da0',
  '2f0b8a5f3c2c47441c45bbfe285fd246a55ba95c742e9c17a64c6867f3623831',
  'cab0a71711be4ad67b217c0c7750150ea923c4f2d6b7c2d088a359bb2b4fae77',
  // Original 1.0.0 archives.
  '2d4bd3a012367075dac2442d598ef8b1a9d63bcd53700e4534d1add5bb6a3e69',
  'ea21624726c5370b0ae527aa3df3c6bb73f158c0b515321f6d62b73abcb8ebae',
  '606915d328be1ceb573e16d9a02525a9003059acfa16e03c4249381c0051c0a5',
};

const _presets = 'assets/presets.json';
const _lessons = 'assets/training.json';

List<Json> _rows(KPack pack, String path) {
  final bytes = pack.files[path];
  if (bytes == null) return [];
  return (readJson(bytes) as List).map(asJson).toList();
}

extension PackComposition on KPack {
  // A restored catalog shares the exact files, including the historic
  // card order, but retains the old harbor ID for patch verification.
  KPack? get restoredCatalog =>
      identical(_standalone?.files, files) ? _standalone : null;

  /// Imported archives stay independent on disk and in the editor. Only the
  /// game sees the union. Only edits to an extended stock catalog may
  /// replace stock entries in that temporary view.
  KPack withMod(KPack mod) {
    // "Extend built-in" and pre-1.14 copies carry the stock history.
    // Blank/standalone mods never do. Validate before changing active slots.
    final history = files['assets/previous.json'];
    final copy = mod.files['assets/previous.json'];
    final extension =
        history != null &&
        copy != null &&
        KPack._contentDigest(history) == KPack._contentDigest(copy) &&
        mod.rules.cards.values.any(
          (c) => c.collectible && rules.cards.containsKey(c.id),
        );
    final reserved = occupiedIds;
    if (!extension && mod.occupiedIds.any(reserved.contains)) {
      throw ModIssue.stockConflict;
    }
    final restore =
        id == 'harbor' &&
        rulesHash == _priorManuscript &&
        _historicMods.contains(hashJson(mod.manifest));
    // Keep new workshop nations at the top of the main/ally selectors.
    // Replacements keep the original position in the built-in lineup.
    final factions = {
      if (restore) ...rules.factions,
      for (final f in mod.rules.factions.values)
        if (!rules.factions.containsKey(f.id)) f.id: f,
      if (!restore)
        for (final f in rules.factions.values)
          f.id: mod.rules.factions[f.id] ?? f,
    };
    final cards = {...rules.cards, ...mod.rules.cards};
    final library = {...rules.definitions};
    for (final k in mod.rules.definitions.values) {
      final original = rules.keywords[k.id];
      if (!extension &&
          original != null &&
          canonicalJson(original.toJson()) != canonicalJson(k.toJson())) {
        throw ModIssue.stockConflict;
      }
      library[k.id] = k;
    }
    final merged = {...files};
    final renamed = <String, String>{};
    for (final e in mod.files.entries) {
      final path = e.key;
      if (path.startsWith('assets/art/')) {
        final previous = files[path];
        if (previous != null) {
          if (KPack._contentDigest(previous) == KPack._contentDigest(e.value)) {
            continue;
          }
          // Two archives may use unrelated sprite sheets with the same name.
          final name = 'mod-${KPack._contentDigest(e.value)}.img';
          renamed[path.substring('assets/art/'.length)] = name;
          merged['assets/art/$name'] = e.value;
          continue;
        }
      }
      if (!extension &&
          path.startsWith('assets/sfx/') &&
          files.containsKey(path)) {
        continue;
      }
      if (path.startsWith('assets/art/') ||
          path.startsWith('assets/sfx/') ||
          path.startsWith(_iconDir) ||
          path.startsWith('rules/')) {
        merged[path] = e.value;
      }
    }
    final looks = {...appearances};
    for (final e in mod.appearances.entries) {
      if (!extension && reserved.contains(e.key)) continue;
      final replacement = renamed[e.value.art];
      looks[e.key] = replacement == null
          ? e.value
          : e.value.copyWith(art: replacement);
    }
    final templates = <String, Json>{};
    for (final p in [this, mod]) {
      try {
        for (final row in _rows(p, _presets)) {
          final key = row['name'];
          if (key is String && (extension || !templates.containsKey(key))) {
            templates[key] = row;
          }
        }
      } on Object {
        // An optional, malformed preset file must not hide valid decks.
      }
    }
    final combined = KPack._checked(
      restore ? id : mod.id,
      {
        ...merged,
        if (library.isNotEmpty)
          _keywords: KPack._encodeKeywords(library.values)!,
        _cards: jsonBytes(cards.values.map((c) => c.toJson()).toList()),
        _factions: jsonBytes(factions.values.map((f) => f.toJson()).toList()),
        ..._styles(looks),
        for (final locale in mod.locales.entries)
          'locale/${locale.key}.json': jsonBytes({
            ...?locales[locale.key],
            for (final e in locale.value.entries)
              if (extension ||
                  !(locales[locale.key]?.containsKey(e.key) ?? false))
                e.key: e.value,
          }),
        _presets: jsonBytes(templates.values.toList()),
        if (restore) ...{
          _lessons: jsonBytes([
            ..._rows(this, _lessons),
            ..._rows(mod, _lessons),
          ]),
          for (final path in ['assets/manuscript.json', 'assets/japan.json'])
            path: ?mod.files[path],
        },
      },
      owned: true,
      standalone: restore ? null : mod,
    );
    return restore ? KPack._(mod.id, combined.files, combined) : combined;
  }
}
