part of 'kpack.dart';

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
