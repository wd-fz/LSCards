part of 'kpack.dart';

enum FactionAddon {
  china,
  japan;

  String get path => 'assets/addons/$name.kpack';
}

const _presets = 'assets/presets.json';
const _lessons = 'assets/training.json';
const _positions = 'assets/card-positions.json';

List<Json> _rows(KPack pack, String path) {
  final bytes = pack.files[path];
  if (bytes == null) return [];
  return (readJson(bytes) as List).map(asJson).toList();
}

extension PackComposition on KPack {
  /// Built-in expansions are always applied in publication order. Positions
  /// preserve the 1.12 card order, including Yamamoto's original China ID.
  KPack withAddons(Map<FactionAddon, KPack> enabled) {
    if (enabled.isEmpty) return this;
    final sources = [this];
    final cards = rules.cards.values.toList();
    for (final addon in FactionAddon.values) {
      final pack = enabled[addon];
      if (pack == null) continue;
      if (pack.rules.factions.length != 1 ||
          !pack.rules.factions.containsKey(addon.name)) {
        throw const FormatException('Wrong faction expansion');
      }
      final slots = (readJson(pack.files[_positions]!) as List).cast<int>();
      if (slots.length != pack.rules.cards.length) {
        throw const FormatException('Invalid expansion order');
      }
      for (final (i, card) in pack.rules.cards.values.indexed) {
        cards.insert(min(slots[i], cards.length), card);
      }
      sources.add(pack);
    }
    final nations = {for (final p in sources) ...p.rules.factions};
    return KPack._checked(
      id,
      {
        for (final p in sources) ...p.files,
        _cards: jsonBytes(cards.map((c) => c.toJson()).toList()),
        _factions: jsonBytes(nations.values.map((f) => f.toJson()).toList()),
        _appearance: jsonBytes({
          for (final p in sources)
            for (final e in p.appearances.entries) e.key: e.value.toJson(),
        }),
        'locale/zh_CN.json': jsonBytes({
          for (final p in sources) ...?p.locales['zh_CN'],
        }),
        _presets: jsonBytes([for (final p in sources) ..._rows(p, _presets)]),
        _lessons: jsonBytes([
          for (final p in sources)
            for (final lesson in _rows(p, _lessons))
              if (nations.containsKey(lesson['faction']) &&
                  nations.containsKey(lesson['enemy']))
                lesson,
        ]),
      }..remove(_positions),
      owned: true,
    );
  }

  /// Imported archives stay independent on disk and in the editor. Only the
  /// game sees the union. Explicit edits to an existing ID win in this view.
  KPack withMod(KPack mod) {
    final hidden = <String>{};
    // Pre-1.13 "extend built-in" projects contain frozen copies of both
    // factions. Do not silently re-enable them when loading such a project.
    if ((mod.files.containsKey('assets/manuscript.json') ||
            mod.files.containsKey('assets/japan.json')) &&
        mod.rules.factions.containsKey('tide')) {
      for (final addon in FactionAddon.values) {
        if (!rules.factions.containsKey(addon.name)) hidden.add(addon.name);
      }
    }
    final omitted = {
      ...hidden,
      for (final c in mod.rules.cards.values)
        if (hidden.contains(c.faction)) c.id,
    };
    // Keep new workshop nations at the top of the main/ally selectors.
    // Replacements keep the original position in the built-in lineup.
    final factions = {
      for (final f in mod.rules.factions.values)
        if (!hidden.contains(f.id) && !rules.factions.containsKey(f.id))
          f.id: f,
      for (final f in rules.factions.values)
        f.id: mod.rules.factions[f.id] ?? f,
    };
    final cards = {
      ...rules.cards,
      for (final c in mod.rules.cards.values)
        if (!omitted.contains(c.id)) c.id: c,
    };
    final art = {
      for (final e in mod.appearances.entries)
        if (!omitted.contains(e.key)) 'assets/art/${e.value.art}',
    };
    final merged = {...files};
    final renamed = <String, String>{};
    for (final e in mod.files.entries) {
      final path = e.key;
      if (path.startsWith(_iconDir) &&
          hidden.any((f) => _iconPath(f) == path)) {
        continue;
      }
      if (path.startsWith('assets/art/')) {
        if (hidden.isNotEmpty && !art.contains(path)) continue;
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
      if (path.startsWith('assets/art/') ||
          path.startsWith('assets/sfx/') ||
          path.startsWith(_iconDir) ||
          path.startsWith('rules/')) {
        merged[path] = e.value;
      }
    }
    final looks = {...appearances};
    for (final e in mod.appearances.entries) {
      if (omitted.contains(e.key)) continue;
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
          if (key is String && !hidden.contains(row['faction'])) {
            templates[key] = row;
          }
        }
      } on Object {
        // An optional, malformed preset file must not hide valid decks.
      }
    }
    return KPack._checked(
      mod.id,
      {
        ...merged,
        _cards: jsonBytes(cards.values.map((c) => c.toJson()).toList()),
        _factions: jsonBytes(factions.values.map((f) => f.toJson()).toList()),
        ..._styles(looks),
        for (final locale in mod.locales.entries)
          'locale/${locale.key}.json': jsonBytes({
            ...?locales[locale.key],
            for (final word in locale.value.entries)
              if (!omitted.contains(
                word.key.substring(word.key.indexOf('.') + 1),
              ))
                word.key: word.value,
          }),
        _presets: jsonBytes(templates.values.toList()),
      },
      owned: true,
      standalone: mod,
    );
  }
}
