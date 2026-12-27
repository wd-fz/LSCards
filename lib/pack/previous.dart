part of 'kpack.dart';

const _priorJapan =
    '1f5cba43a3dffa41a492f32b093b8fb317d67f26948dda4227c4a2483f70c637';
const _priorManuscript =
    '9f27a0344e91026957e9c212710e6b6d698f4220c718e7584a94289dd9d776d3';
const _priorInterdiction =
    '42798884271a5100185075e8d5b3fa685d044dccb0354d9d4bdbef53295f4946';
const _priorSupply =
    '595d1d2da93f9682787e14af3d561546543144f0d5622872bf6711e039128684';
const _priorRally =
    'c10c88b6abc22982b9812d2a82da08f146e8365db52c7c03d11aa17b6f34d06a';
const _priorSupport =
    'ed2c3cb9303ad3c5d698bdc9a08aabe57acf16a56018672c33d132f0b69d24d0';
const _priorReinforcements =
    '8cb5d702a60ba318f2d05150f4df6f3a409c9a0f62d2653189b361ecec25c95f';
const _priorConvert =
    '1a95acca6068b8f4ea31d0e0c3e0ed86d8f73e0ac54aa5114bd1d3b33a75f4b8';

/// Restore older cards and remove additions, verifying both ends of each patch.
KPack? _beforeExpansion(KPack pack, String key, String prior) {
  final bytes = pack.files[key];
  if (pack.id != 'harbor' || bytes == null || pack.rulesHash == prior) {
    return null;
  }
  try {
    final patch = asJson(readJson(bytes, limit: 128 * 1024));
    if (patch['current'] != pack.rulesHash || patch['prior'] != prior) {
      return null;
    }
    final added = strings(patch['added'] ?? const []).toSet();
    final nations = strings(patch['factions'] ?? const []).toSet();
    final old = {
      for (final c in readList(patch['restore'] ?? const [], CardDef.fromJson))
        c.id: c,
    };
    final lessons = strings(patch['training'] ?? const []).toSet();
    final training = pack.files['assets/training.json'];
    final original = _archiveVersion(pack, {
      if (training != null && lessons.isNotEmpty)
        'assets/training.json': jsonBytes([
          for (final lesson in readJson(training) as List)
            if (!lessons.contains(asJson(lesson)['id'])) lesson,
        ]),
      key: null,
      if (nations.isNotEmpty)
        _factions: jsonBytes([
          for (final f in pack.rules.factions.values)
            if (!nations.contains(f.id)) f.toJson(),
        ]),
      if (pack.files['assets/presets.json'] case final bytes?
          when nations.isNotEmpty)
        'assets/presets.json': jsonBytes([
          for (final p in readJson(bytes) as List)
            if (!nations.contains(asJson(p)['faction'])) p,
        ])
      else if (added.isNotEmpty)
        'assets/presets.json': null,
      if (patch['descriptions'] != null)
        'locale/zh_CN.json': jsonBytes({
          ...?pack.locales['zh_CN'],
          ...asJson(patch['descriptions']).cast<String, String>(),
        }),
      _cards: jsonBytes([
        for (final c in pack.rules.cards.values)
          if (!added.contains(c.id)) (old[c.id] ?? c).toJson(),
      ]),
    });
    return original.rulesHash == prior ? original : null;
  } catch (_) {
    return null;
  }
}

const _counterArchive = 'assets/pre_counters.json';
const _priorCounters =
    '78dbcf182f990ad7f2e49247b704690613b5d08df7d012c6af77550b602a6a60';

/// 1.4 的新卡不应改变 1.3 回放的初始牌库。去掉扩展后必须与当时
/// 发布的整个规则摘要一致。改过规则的模组不继承本体存档。
KPack? _beforeSignals(KPack pack) {
  const prior =
      '30cf9eb065faf660c53d2aebaaca8babec4431bf7f5e24bee1492495a82c9194';
  const key = 'assets/signals.json';
  final bytes = pack.files[key];
  if (pack.id != 'harbor' || bytes == null || pack.rulesHash == prior) {
    return null;
  }
  try {
    final patch = asJson(readJson(bytes, limit: 32 * 1024));
    if (patch['current'] != pack.rulesHash || patch['prior'] != prior) {
      return null;
    }
    final added = strings(patch['added']).toSet();
    final newLessons = strings(patch['training']).toSet();
    final original = pack.files['assets/previous.json'];
    final training = pack.files['assets/training.json'];
    final old = _archiveVersion(pack, {
      key: null,
      // 回放携带原卡组。新版预组与新关卡可能引用旧版没有的牌。
      'assets/presets.json': null,
      if (training != null)
        'assets/training.json': jsonBytes([
          for (final lesson in readJson(training) as List)
            if (!newLessons.contains(asJson(lesson)['id'])) lesson,
        ]),
      _cards: jsonBytes([
        for (final c in pack.rules.cards.values)
          if (!added.contains(c.id)) c.toJson(),
      ]),
      if (original != null)
        'assets/previous.json': jsonBytes({
          ...asJson(readJson(original)),
          'current': prior,
        }),
    });
    return old.rulesHash == prior ? old : null;
  } catch (_) {
    return null;
  }
}

/// 只为已发布的岬湾战线牌包恢复上一版规则。校验版本、卡表和最终摘要。
/// 编辑过规则的包、缺失或损坏的可选补丁不会影响当前对局。
KPack? _readPredecessor(KPack pack) {
  const prior =
      'a534b32be15fd83f817ccfe39900d3422405b7ad435b5e09c33cbf1405a9e8c6';
  final bytes = pack.files['assets/previous.json'];
  if (pack.id != 'harbor' || bytes == null || pack.rulesHash == prior) {
    return null;
  }
  try {
    final patch = asJson(readJson(bytes, limit: 128 * 1024));
    final source = pack.beforeAllyRule ?? pack;
    if ((patch['current'] != pack.rulesHash &&
            patch['current'] != source.rulesHash) ||
        patch['previous'] != prior) {
      return null;
    }
    final added = strings(patch['added']).toSet();
    final replacements = {
      for (final c in readList(patch['restore'], CardDef.fromJson)) c.id: c,
    };
    final lessons = strings(patch['training']).toSet();
    final training = pack.files['assets/training.json'];
    final old = _archiveVersion(pack, {
      _oldRarity: null,
      _cards: jsonBytes([
        for (final c in source.rules.cards.values)
          if (!added.contains(c.id)) (replacements[c.id] ?? c).toJson(),
      ]),
      'locale/zh_CN.json': jsonBytes({
        ...?pack.locales['zh_CN'],
        ...asJson(patch['descriptions']).cast<String, String>(),
      }),
      'assets/previous.json': null,
      'assets/presets.json': null,
      if (training != null)
        'assets/training.json': jsonBytes([
          for (final item in readJson(training) as List)
            if (lessons.contains(asJson(item)['id'])) item,
        ]),
    });
    return old.rulesHash == prior ? old : null;
  } catch (_) {
    return null;
  }
}
