part of 'kpack.dart';

/// A mod is a self-contained .kpack. Editing the profile or a faction's
/// appearance must leave the serialized game rules (and old replays) intact.
final class ModProfile {
  const ModProfile({
    required this.id,
    required this.title,
    this.version = '1.0',
    this.author = '',
    this.summary = '',
  });

  factory ModProfile.read(KPack pack) => ModProfile(
    id: pack.id,
    title: pack.name(pack.id),
    version: pack.lookup('mod.meta.version') ?? '1.0',
    author: pack.lookup('mod.meta.author') ?? '',
    summary: pack.lookup('mod.meta.summary') ?? '',
  );

  final String id, title, version, author, summary;

  void validate() {
    _checkIdentifier(id);
    _checkTitle(title);
    if (version.trim().isEmpty ||
        version.length > 24 ||
        author.length > 48 ||
        summary.length > 240) {
      throw ModIssue.profile;
    }
  }

  Map<String, String> get strings => {
    'name.$id': title.trim(),
    'mod.meta.version': version.trim(),
    'mod.meta.author': author.trim(),
    'mod.meta.summary': summary.trim(),
  };
}

/// Main factions own exactly one automatically created headquarters. Allies
/// do not. The generated card ID remains stable across cosmetic edits.
final class FactionProfile {
  const FactionProfile({
    required this.id,
    required this.title,
    required this.color,
    this.headquarters,
    this.theme = '',
  });
  factory FactionProfile.read(KPack pack, Faction f) => FactionProfile(
    id: f.id,
    title: pack.name(f.id),
    color: pack.style(f.id).color ?? 0x80cec4,
    headquarters: f.allyOnly ? null : pack.name(f.hq),
    theme: pack.lookup('theme.${f.id}') ?? '',
  );

  final String id, title, theme;
  final String? headquarters;
  final int color;
  bool get allyOnly => headquarters == null;

  void validate() {
    _checkIdentifier(id);
    _checkTitle(title);
    if (headquarters != null) _checkTitle(headquarters!);
    if (theme.length > 80 || color < 0 || color > 0xffffff) {
      throw ModIssue.profile;
    }
  }

  Map<String, String> strings(String hq) => {
    'name.$id': title.trim(),
    'theme.$id': theme.trim(),
    if (!allyOnly) 'name.$hq': headquarters!.trim(),
  };
}

enum ModIssue implements Exception {
  id,
  duplicateId,
  stockConflict,
  modConflict,
  title,
  duplicateTitle,
  profile,
  mainRequired,
  role,
  full,
  factionLimit,
  referenced,
  missing,
  starter,
  stale,
}

void _checkIdentifier(String id) {
  if (!CardLinter.identifier.hasMatch(id) || id.contains('..')) {
    throw ModIssue.id;
  }
}

void _checkTitle(String title) {
  if (title.trim().isEmpty || title.length > 36) throw ModIssue.title;
}

String _availableId(String stem, Set<String> taken) {
  final prefix = stem.length > 58 ? stem.substring(0, 58) : stem;
  if (!taken.contains(prefix)) return prefix;
  for (var n = 2; ; n++) {
    final candidate = '$prefix-$n';
    if (!taken.contains(candidate)) return candidate;
  }
}

Map<String, Uint8List> _styles(Map<String, Appearance> looks) => {
  _appearance: jsonBytes(looks.map((k, v) => MapEntry(k, v.toJson()))),
};

const _iconDir = 'assets/insignia/';
String _iconPath(String id) => '$_iconDir$id.png';

bool _isFactionIcon(Uint8List bytes) {
  if (bytes.length > 512 * 1024 || !allowsArtwork(bytes)) return false;
  final png = ByteData.sublistView(bytes);
  return png.getUint32(0) == 0x89504e47 &&
      png.getUint32(16) <= 256 &&
      png.getUint32(20) <= 256;
}

extension ModEditing on KPack {
  /// Faction identity is independent of the card illustration and palette.
  Uint8List? factionIcon(String id) => files[_iconPath(id)];

  KPack withFactionIcon(String id, Uint8List? png) {
    if (!rules.factions.containsKey(id)) throw ModIssue.missing;
    return change({_iconPath(id): png});
  }

  Set<String> get occupiedIds => {
    id,
    ...rules.factions.keys,
    ...rules.cards.keys,
  };

  String get nextFactionId => _availableId('faction', occupiedIds);

  KPack withProfile(ModProfile profile) {
    profile.validate();
    if (profile.id != id && occupiedIds.contains(profile.id)) {
      throw ModIssue.duplicateId;
    }
    final styles = {...appearances};
    if (id != profile.id && styles.containsKey(id)) {
      styles[profile.id] = styles.remove(id)!;
    }
    final words = {...?locales['zh_CN']};
    if (profile.id != id) words.remove('name.$id');
    words.addAll(profile.strings);
    return change({
      if (id != profile.id) ..._styles(styles),
      'locale/zh_CN.json': jsonBytes(words),
    }, newId: profile.id);
  }

  /// Start with just the chosen nation, never unrelated cards or presets.
  /// Only artwork actually used by the mod is copied from the source.
  KPack newMod(
    ModProfile profile,
    FactionProfile first, {
    required String template,
    bool starter = false,
  }) {
    profile.validate();
    if (first.allyOnly) throw ModIssue.mainRequired;
    return _addNation(null, profile, first, this, template, starter);
  }

  KPack addFaction(
    FactionProfile profile, {
    required KPack source,
    required String template,
    bool starter = false,
  }) => _addNation(
    this,
    ModProfile.read(this),
    profile,
    source,
    template,
    starter,
  );

  KPack editFaction(FactionProfile profile) {
    final faction = rules.factions[profile.id];
    if (faction == null) throw ModIssue.missing;
    _checkFaction(this, profile, creating: false);
    if (faction.allyOnly != profile.allyOnly) throw ModIssue.role;
    return change({
      'locale/zh_CN.json': jsonBytes({
        ...?locales['zh_CN'],
        ...profile.strings(faction.hq),
      }),
      ..._styles({
        ...appearances,
        faction.id: style(faction.id).copyWith(color: profile.color),
      }),
    });
  }

  KPack withoutFaction(String factionId) {
    final f = rules.factions[factionId];
    if (f == null) throw ModIssue.missing;
    if (!f.allyOnly && rules.mainFactions.length == 1) {
      throw ModIssue.mainRequired;
    }
    final removed = {
      f.id,
      for (final c in rules.cards.values)
        if (c.faction == factionId) c.id,
    };
    final left = rules.cards.values.where((c) => c.faction != factionId);
    if (rules.definitions.values.any(
          (d) => d.program.cards.any(removed.contains),
        ) ||
        left.any(
          (c) =>
              c.exile == factionId ||
              c.referencedFactions.contains(factionId) ||
              c.dependencies.any(removed.contains),
        )) {
      throw ModIssue.referenced;
    }
    final styles = {...appearances}..removeWhere((k, _) => removed.contains(k));
    final retained = styles.values.map((a) => a.art).toSet();
    final edits = <String, Uint8List?>{
      _iconPath(factionId): null,
      _factions: jsonBytes(
        rules.factions.values
            .where((v) => v.id != f.id)
            .map((v) => v.toJson())
            .toList(),
      ),
      _cards: jsonBytes(left.map((c) => c.toJson()).toList()),
      ..._styles(styles),
      for (final key in removed)
        if (style(key).art.startsWith('custom-') &&
            !retained.contains(style(key).art))
          'assets/art/${style(key).art}': null,
    };
    for (final locale in locales.entries) {
      final words = {...locale.value}
        ..remove('theme.$factionId')
        ..remove('artTheme.$factionId');
      for (final key in removed) {
        words.remove('name.$key');
        words.remove('auto.$key');
        words.remove('text.$key');
      }
      edits['locale/${locale.key}.json'] = jsonBytes(words);
    }
    return change(edits);
  }
}

void _checkFaction(
  KPack? pack,
  FactionProfile profile, {
  required bool creating,
}) {
  profile.validate();
  if (pack == null) return;
  if (creating && pack.occupiedIds.contains(profile.id)) {
    throw ModIssue.duplicateId;
  }
  if (pack.rules.factions.keys.any(
    (id) =>
        id != profile.id &&
        pack.name(id).trim().toLowerCase() ==
            profile.title.trim().toLowerCase(),
  )) {
    throw ModIssue.duplicateTitle;
  }
}

const starterCount = 10;

KPack _addNation(
  KPack? parent,
  ModProfile mod,
  FactionProfile profile,
  KPack source,
  String template,
  bool starter,
) {
  _checkFaction(parent, profile, creating: true);
  if (mod.id == profile.id) throw ModIssue.duplicateId;
  if ((parent?.rules.factions.length ?? 0) >= 32) throw ModIssue.factionLimit;
  final cards = <CardDef>[...?parent?.rules.cards.values];
  if (cards.length + (profile.allyOnly ? 0 : 1) + (starter ? starterCount : 0) >
      CardLinter.cardLimit) {
    throw ModIssue.full;
  }
  final from = source.rules.primary(template);
  final ids = {mod.id, ...?parent?.occupiedIds, profile.id};
  String reserve(String suffix) {
    final stem = profile.id.length > 42
        ? profile.id.substring(0, 42)
        : profile.id;
    final key = _availableId('$stem.$suffix', ids);
    ids.add(key);
    return key;
  }

  final hq = profile.allyOnly ? '' : reserve('hq');
  final faction = profile.allyOnly
      ? Faction.ally(profile.id)
      : Faction(profile.id, hq);
  final words = <String, String>{
    if (parent == null) ...mod.strings else ...?parent.locales['zh_CN'],
    ...profile.strings(hq),
  };
  final looks = <String, Appearance>{...?parent?.appearances};
  final assets = <String, Uint8List>{};
  final imported = <String, String>{};
  // A pre-existing atlas of the same name in an imported mod may have
  // unrelated pixels. Never overwrite an existing image when copying art.
  void copyLook(String to, String old, {int? color}) {
    final look = source.style(old);
    final bytes = source.artwork(old);
    var art = look.art;
    if (bytes != null && art.isNotEmpty) {
      art = imported.putIfAbsent(art, () {
        final existing = parent?.files['assets/art/$art'];
        if (existing != null &&
            (identical(bytes, existing) ||
                KPack._contentDigest(existing) ==
                    KPack._contentDigest(bytes))) {
          return art;
        }
        final name = existing == null
            ? art
            : 'custom-${KPack._contentDigest(bytes)}.img';
        assets['assets/art/$name'] = bytes;
        return name;
      });
    }
    looks[to] = look.copyWith(art: art, color: color);
  }

  copyLook(profile.id, template, color: profile.color);
  if (parent == null) copyLook(mod.id, source.id);
  if (!profile.allyOnly) {
    cards.add(
      CardDef(
        id: hq,
        faction: profile.id,
        kind: CardKind.headquarters,
        health: source.rules[from.hq].health,
      ),
    );
    copyLook(hq, from.hq);
  }
  if (starter) {
    // A self-contained kit needs ten ordinary cards (40 possible copies).
    // Exclude token dependencies, so a kit never references another faction.
    final choices = source.rules.cards.values
        .where(
          (c) =>
              c.faction == template &&
              c.exile.isEmpty &&
              c.collectible &&
              (c.rarity == Rarity.standard ||
                  template == "china" && c.rarity == Rarity.limited) &&
              c.maneuver == null &&
              !c.programmable &&
              c.dependencies.isEmpty &&
              c.referencedFactions.isEmpty,
        )
        .take(starterCount)
        .toList();
    if (choices.length != starterCount) throw ModIssue.starter;
    for (final (i, example) in choices.indexed) {
      final cardId = reserve('unit-${i + 1}');
      cards.add(
        example.copyWith(
          id: cardId,
          faction: profile.id,
          rarity: Rarity.standard,
        ),
      );
      words['name.$cardId'] = source.name(example.id);
      words['text.$cardId'] = source.description(example.id);
      if (source.lookup('auto.${example.id}') == '1') {
        words['auto.$cardId'] = '1';
      }
      copyLook(cardId, example.id);
    }
  }
  final factions = <Faction>[...?parent?.rules.factions.values, faction];
  if (parent == null) {
    return KPack.create(
      id: mod.id,
      rules: RuleBook(cards: cards, factions: factions),
      locales: {'zh_CN': words},
      appearances: looks,
      assets: {
        ...assets,
        for (final file in source.files.entries)
          if (file.key.startsWith('assets/sfx/')) file.key: file.value,
      },
    );
  }
  return parent.change({
    ...assets,
    ..._styles(looks),
    _cards: jsonBytes(cards.map((c) => c.toJson()).toList()),
    _factions: jsonBytes(factions.map((f) => f.toJson()).toList()),
    'locale/zh_CN.json': jsonBytes(words),
  });
}
