part of 'kpack.dart';

const _priorConvert =
    '1a95acca6068b8f4ea31d0e0c3e0ed86d8f73e0ac54aa5114bd1d3b33a75f4b8';

KPack? _beforeConvert(KPack pack) {
  const key = 'assets/conversion.json';
  final bytes = pack.files[key];
  if (pack.id != 'harbor' || bytes == null || pack.rulesHash == _priorConvert) {
    return null;
  }
  try {
    final patch = asJson(readJson(bytes, limit: 32 * 1024));
    if (patch['current'] != pack.rulesHash || patch['prior'] != _priorConvert) {
      return null;
    }
    final added = strings(patch['added']).toSet();
    final lessons = strings(patch['training']).toSet();
    final training = pack.files['assets/training.json'];
    final original = _archiveVersion(pack, {
      if (training != null)
        'assets/training.json': jsonBytes([
          for (final lesson in readJson(training) as List)
            if (!lessons.contains(asJson(lesson)['id'])) lesson,
        ]),
      key: null,
      'assets/presets.json': null,
      _cards: jsonBytes([
        for (final c in pack.rules.cards.values)
          if (!added.contains(c.id)) c.toJson(),
      ]),
    });
    return original.rulesHash == _priorConvert ? original : null;
  } catch (_) {
    return null;
  }
}

const _counterArchive = 'assets/pre_counters.json';
const _priorCounters =
    '78dbcf182f990ad7f2e49247b704690613b5d08df7d012c6af77550b602a6a60';

/// Older replays must resolve a revealed counter with its original effects.
/// Only the exact released rule set can supply a verified historical edition.
KPack? _beforeCounters(KPack pack) {
  final bytes = pack.files[_counterArchive];
  if (pack.id != 'harbor' ||
      bytes == null ||
      pack.rulesHash == _priorCounters) {
    return null;
  }
  try {
    final patch = asJson(readJson(bytes, limit: 128 * 1024));
    if (patch['current'] != pack.rulesHash ||
        patch['prior'] != _priorCounters) {
      return null;
    }
    final old = {
      for (final c in readList(patch['restore'], CardDef.fromJson)) c.id: c,
    };
    final original = _archiveVersion(pack, {
      _counterArchive: null,
      _cards: jsonBytes([
        for (final c in pack.rules.cards.values) (old[c.id] ?? c).toJson(),
      ]),
      'locale/zh_CN.json': jsonBytes({
        ...?pack.locales['zh_CN'],
        ...asJson(patch['descriptions']).cast<String, String>(),
      }),
    });
    return original.rulesHash == _priorCounters ? original : null;
  } catch (_) {
    return null;
  }
}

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
