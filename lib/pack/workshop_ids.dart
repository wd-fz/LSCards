part of 'kpack.dart';

// Earlier workshop builds used the same automatic IDs in every new project.
// Only scope those defaults, and only in the temporary combined view. Authors'
// explicit identifiers and in-package references keep their original meaning.
final _workshopDefault = RegExp(
  r'^(?:faction(?:-\d+)?(?:\.(?:hq|unit-\d+)(?:-\d+)?)?|custom\.\d+)$',
);

KPack _scopeDefaults(KPack pack, Set<String> occupied) {
  final collisions = pack.occupiedIds.intersection(occupied);
  if (collisions.isEmpty) return pack;
  if (collisions.contains(pack.id) ||
      !collisions.every(_workshopDefault.hasMatch)) {
    throw ModIssue.modConflict;
  }
  final prefix = 'm${hashJson(pack.id).substring(0, 12)}.';
  final aliases = {for (final id in collisions) id: '$prefix$id'};
  final declared = pack.occupiedIds;
  if (aliases.values.any(
    (id) => id.length > 64 || occupied.contains(id) || declared.contains(id),
  )) {
    throw ModIssue.modConflict;
  }
  String local(String id) => aliases[id] ?? id;

  // Work on typed references only. In particular, a script state key, a
  // skill name, a comment and a card ID may all have the same spelling.
  String script(CardScript program) {
    for (final id in program.cards.toSet().where(aliases.containsKey)) {
      program = CardScript.compile(program.replaceCard(id, local(id)));
    }
    return program.source;
  }

  Object? link(Object? value) {
    if (value is List) return value.map(link).toList();
    if (value is! Json) return value;
    return <String, Object?>{
      for (final e in value.entries)
        e.key: switch (e.key) {
          'token' || 'nation' => local(e.value as String),
          'id' when value['external'] != true => local(e.value as String),
          'key'
              when value['test'] == 'nation' ||
                  value['test'] == 'targetNation' =>
            local(e.value as String),
          'extra' => strings(e.value).map(local).toList(),
          _ => link(e.value),
        },
    };
  }

  String word(String key) {
    final dot = key.indexOf('.');
    if (dot == -1 ||
        !const {
          'name',
          'text',
          'auto',
          'theme',
        }.contains(key.substring(0, dot))) {
      return key;
    }
    return key.substring(0, dot + 1) + local(key.substring(dot + 1));
  }

  final edits = <String, Uint8List?>{
    _cards: jsonBytes([
      for (final card in pack.rules.cards.values)
        card
            .copyWith(
              id: local(card.id),
              faction: local(card.faction),
              exile: local(card.exile),
              script: script(card.program),
              abilities: [
                for (final a in card.abilities)
                  Ability.fromJson(asJson(link(a.toJson()))),
              ],
            )
            .toJson(),
    ]),
    _factions: jsonBytes([
      for (final f in pack.rules.factions.values)
        Faction(local(f.id), local(f.hq)).toJson(),
    ]),
    if (pack.rules.definitions.isNotEmpty)
      _keywords: KPack._encodeKeywords([
        for (final k in pack.rules.definitions.values)
          k.copyWith(source: script(k.program)),
      ]),
    ..._styles({
      for (final e in pack.appearances.entries) local(e.key): e.value,
    }),
    for (final l in pack.locales.entries)
      'locale/${l.key}.json': jsonBytes({
        for (final e in l.value.entries) word(e.key): e.value,
      }),
  };
  for (final f in pack.rules.factions.keys.where(aliases.containsKey)) {
    if (pack.factionIcon(f) case final bytes?) {
      edits[_iconPath(f)] = null;
      edits[_iconPath(local(f))] = bytes;
    }
  }
  if (pack.files.containsKey(_presets)) {
    try {
      edits[_presets] = jsonBytes([
        for (final row in _rows(pack, _presets))
          {
            ...row,
            'faction': local(row['faction'] as String),
            if (row['ally'] case final String ally) 'ally': local(ally),
            'copies': {
              for (final e in asJson(row['copies']).entries)
                local(e.key): e.value,
            },
          },
      ]);
    } on Object {
      // An invalid optional preset must not point at another mod's cards.
      edits[_presets] = null;
    }
  }
  return pack.change(edits);
}
