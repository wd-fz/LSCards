import 'dart:io';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';

/// Build portable workshop archives. The application build has no dependency
/// on this directory. Reuse atlases from the previous distribution.
void main() {
  Object? source(String key) =>
      readJson(File('mods/deepshawn/$key.json').readAsBytesSync());
  final all = RuleBook.fromJson({
    'cards': source('cards'),
    'factions': source('factions'),
  });
  final art = {
    for (final name in ['deepshawn', 'china', 'japan'])
      if (File('mods/$name.kpack').existsSync())
        for (final entry in KPack.decode(
          File('mods/$name.kpack').readAsBytesSync(),
        ).files.entries)
          if (entry.key.startsWith('assets/art/')) entry.key: entry.value,
  };
  final looks = asJson(source('appearance'));
  final words = asJson(source('zh_CN')).cast<String, String>();
  final jp = asJson(source('japan'));
  final cn = asJson(source('manuscript'));
  for (final (name, title) in [
    ('deepshawn', '中国与日本'),
    ('china', '中国'),
    ('japan', '日本'),
  ]) {
    final both = name == 'deepshawn';
    bool include(String faction) => both || faction == name;
    final rules = RuleBook(
      factions: all.factions.values.where((f) => include(f.id)),
      cards: all.cards.values.where((c) => include(c.faction)),
    );
    final ids = {...rules.cards.keys, ...rules.factions.keys};
    final styles = {
      for (final id in ids) id: Appearance.fromJson(asJson(looks[id])),
    };
    final decks = (source('presets') as List)
        .map(asJson)
        .where((d) => include(d['faction'] as String))
        .toList();
    final lessons = (source('training') as List)
        .map(asJson)
        .where(
          (l) =>
              include(l['faction'] as String) &&
              (!all.factions.containsKey(l['enemy']) ||
                  rules.factions.containsKey(l['enemy'])),
        )
        .toList();
    final keys = {
      for (final id in ids)
        for (final prefix in ['name', 'text', 'auto', 'theme', 'artTheme'])
          '$prefix.$id',
      for (final d in decks) d['name'],
      for (final l in lessons) ...[
        for (final suffix in ['title', 'topic', 'hint'])
          'training.${l['id']}.$suffix',
        'ui.steps.${l['id']}',
      ],
    };
    final profile = ModProfile(
      id: both ? 'deepshawn' : 'deepshawn.$name',
      title: title,
      author: 'DeepShawn',
      version: '1.0',
      summary:
          '${rules.cards.values.where((c) => c.collectible).length} 张可组牌 · ${decks.length} 套预组 · ${both ? "含中日对战训练" : "单国模组"}',
    );
    final pack = KPack.create(
      id: profile.id,
      rules: rules,
      appearances: styles,
      locales: {
        'zh_CN': {
          for (final e in words.entries)
            if (keys.contains(e.key)) e.key: e.value,
          ...profile.strings,
        },
      },
      assets: {
        for (final path
            in styles.values.map((v) => 'assets/art/${v.art}').toSet())
          path: art[path]!,
        'assets/presets.json': jsonBytes(decks),
        'assets/training.json': jsonBytes(lessons),
        if (both) ...{
          'assets/manuscript.json': jsonBytes({...cn, 'current': jp['prior']}),
          'assets/japan.json': jsonBytes({
            ...jp,
            'current': '33f116f323b1ae08565a67aa9751728035531222e359bb061b006aa50ebfbe28',
          }),
        },
      },
    );
    profile.validate();
    final bytes = pack.encode();
    final check = KPack.decode(bytes);
    if (hashJson(pack.manifest) != hashJson(check.manifest)) {
      throw StateError('Invalid $name archive');
    }
    File('mods/$name.kpack').writeAsBytesSync(bytes);
    stdout.writeln(
      '$name ${rules.cards.length} cards, ${lessons.length} lessons, ${hashJson(pack.manifest)}',
    );
  }
}
