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
  KPack withMod(KPack mod) => withMods([mod]);

  bool _extendsStock(KPack mod) {
    // "Extend built-in" and pre-1.14 copies carry the stock history.
    final history = files['assets/previous.json'];
    final copy = mod.files['assets/previous.json'];
    return history != null &&
        copy != null &&
        KPack._contentDigest(history) == KPack._contentDigest(copy) &&
        mod.rules.cards.values.any(
          (c) => c.collectible && rules.cards.containsKey(c.id),
        );
  }

  /// Portable IDs determine the order of every rules array. Neither the order
  /// of clicks nor random installation slots may change a network match.
  KPack withMods(Iterable<KPack> additions) {
    final mods = additions.toList()..sort((a, b) => a.id.compareTo(b.id));
    if (mods.isEmpty) return this;
    final single = mods.length == 1 ? mods.single : null;
    final restore =
        single != null &&
        id == 'harbor' &&
        rulesHash == _priorManuscript &&
        _historicMods.contains(hashJson(single.manifest));

    final reserved = occupiedIds;
    final used = <String>{};
    final cards = {...rules.cards};
    final factions = <String, Faction>{if (restore) ...rules.factions};
    final library = {...rules.definitions};
    final keywords = {...rules.keywords};
    final merged = {...files};
    final looks = {...appearances};
    final words = <String, Map<String, String>>{};
    final templates = <String, Json>{};
    void addPresets(KPack pack, {bool replace = false}) {
      try {
        for (final row in _rows(pack, _presets)) {
          final key = row['name'];
          if (key is String && (replace || !templates.containsKey(key))) {
            templates[key] = row;
          }
        }
      } on Object {
        // An optional, malformed preset file must not hide valid decks.
      }
    }

    addPresets(this);
    KPack? stockCopy;
    for (final source in mods) {
      final mod = _scopeDefaults(source, used);
      final extension = _extendsStock(mod);
      final ids = mod.occupiedIds;
      if (!extension && ids.any(reserved.contains)) {
        throw ModIssue.stockConflict;
      }
      if (ids.any(used.contains) || extension && stockCopy != null) {
        throw ModIssue.modConflict;
      }
      used.addAll(ids);
      if (extension) stockCopy = mod;
      for (final f in mod.rules.factions.values) {
        if (!rules.factions.containsKey(f.id)) factions[f.id] = f;
      }
      cards.addAll(mod.rules.cards);
      for (final k in mod.rules.keywords.values) {
        final original = keywords[k.id];
        if (original != null &&
            !(extension && identical(original, rules.keywords[k.id])) &&
            canonicalJson(original.toJson()) != canonicalJson(k.toJson())) {
          throw rules.keywords.containsKey(k.id)
              ? ModIssue.stockConflict
              : ModIssue.modConflict;
        }
        keywords[k.id] = k;
      }
      library.addAll(mod.rules.definitions);
      final renamed = <String, String>{};
      for (final e in mod.files.entries) {
        final path = e.key;
        final previous = merged[path];
        if (path.startsWith('assets/art/') && previous != null) {
          final digest = KPack._contentDigest(e.value);
          if (KPack._contentDigest(previous) != digest) {
            // Individual archives may reuse an atlas name for unrelated art.
            final name = 'mod-$digest.img';
            final alias = 'assets/art/$name';
            if (merged.containsKey(alias) &&
                KPack._contentDigest(merged[alias]!) != digest) {
              throw ModIssue.modConflict;
            }
            renamed[path.substring('assets/art/'.length)] = name;
            merged[alias] = e.value;
          }
          continue;
        }
        if (!extension && path.startsWith('assets/sfx/') && previous != null) {
          continue;
        }
        if (previous != null &&
            path.startsWith('rules/') &&
            !const {_cards, _keywords, _factions}.contains(path) &&
            KPack._contentDigest(previous) != KPack._contentDigest(e.value)) {
          throw ModIssue.modConflict;
        }
        if (path.startsWith('assets/art/') ||
            path.startsWith('assets/sfx/') ||
            path.startsWith(_iconDir) ||
            path.startsWith('rules/')) {
          merged[path] = e.value;
        }
      }
      for (final e in mod.appearances.entries) {
        if (!extension && reserved.contains(e.key)) continue;
        final replacement = renamed[e.value.art];
        looks[e.key] = replacement == null
            ? e.value
            : e.value.copyWith(art: replacement);
      }
      for (final locale in mod.locales.entries) {
        final text = words.putIfAbsent(
          locale.key,
          () => {...?locales[locale.key]},
        );
        for (final e in locale.value.entries) {
          if (extension || !text.containsKey(e.key)) text[e.key] = e.value;
        }
      }
      addPresets(mod, replace: extension);
    }
    // Workshop nations lead the selector, replacements keep the stock slot.
    if (!restore) {
      for (final f in rules.factions.values) {
        factions[f.id] = stockCopy?.rules.factions[f.id] ?? f;
      }
    }
    if (cards.length > CardLinter.combinedCardLimit ||
        looks.length + (single == null ? 1 : 0) > KPack.combinedStyleLimit ||
        factions.length > CardLinter.combinedFactionLimit ||
        library.length > KeywordLibrary.maxDefinitions * 2) {
      throw ModIssue.full;
    }
    final combinedId =
        single?.id ??
        'mix-${hashJson(mods.map((m) => m.id).toList()).substring(0, 24)}';
    if (single == null) {
      if (used.contains(combinedId) || reserved.contains(combinedId)) {
        throw ModIssue.modConflict;
      }
      looks[combinedId] = style(id);
      for (final locale in words.entries) {
        locale.value['name.$combinedId'] = mods
            .map((m) => m.name(m.id))
            .join(' + ');
        locale.value.remove('mod.meta.author');
        locale.value.remove('mod.meta.summary');
      }
    }
    final combined = KPack._checked(
      restore ? id : combinedId,
      {
        ...merged,
        if (library.isNotEmpty)
          _keywords: KPack._encodeKeywords(library.values)!,
        _cards: jsonBytes(cards.values.map((c) => c.toJson()).toList()),
        _factions: jsonBytes(factions.values.map((f) => f.toJson()).toList()),
        ..._styles(looks),
        for (final locale in words.entries)
          'locale/${locale.key}.json': jsonBytes(locale.value),
        _presets: jsonBytes(templates.values.toList()),
        if (restore) ...{
          _lessons: jsonBytes([
            ..._rows(this, _lessons),
            ..._rows(single, _lessons),
          ]),
          for (final path in ['assets/manuscript.json', 'assets/japan.json'])
            path: ?single.files[path],
        },
      },
      owned: true,
      // A combination must never resolve a replay against one component.
      composed: single == null,
      standalone: restore ? null : single,
    );
    return restore ? KPack._(combinedId, combined.files, combined) : combined;
  }
}
