part of 'kpack.dart';

const _oldRarity = 'assets/rarity.json';

/// Only accessed internally for verified legacy lineups. A pack loaded into
/// the desk or the editor always passes the full, current CardLinter.
KPack _archiveVersion(KPack pack, Map<String, Uint8List?> changes) {
  final files = {...pack.files};
  for (final e in changes.entries) {
    if (e.value == null) {
      files.remove(e.key);
    } else {
      files[e.key] = e.value!.asUnmodifiableView();
    }
  }
  return KPack._checked(pack.id, files, owned: true, historical: true);
}

Uint8List _retier(KPack pack, Set<String> ids, Rarity next) {
  // Retain even unknown fields and optional JSON defaults from older files.
  final cards = readJson(pack.files[_cards]!) as List;
  for (final item in cards) {
    final card = asJson(item);
    if (ids.contains(card['id'])) card['rarity'] = next.name;
  }
  return jsonBytes(cards);
}

/// 旧卡包先校验原摘要，再降级专属盟国的精英。保留卡牌编号和效果。
KPack _upgradeAllyElites(KPack pack) {
  final retired = {
    for (final card in pack.rules.cards.values)
      if (card.rarity == Rarity.elite &&
          pack.rules.factions[card.faction]?.allyOnly == true)
        card.id,
  };
  if (retired.isEmpty) return pack;
  return pack.change({
    _cards: _retier(pack, retired, Rarity.special),
    _oldRarity: jsonBytes({
      'prior': pack.rulesHash,
      'converted': retired.toList(),
    }),
  });
}

/// A replay may use the previous rarity table only when reconstructing that
/// exact change produces the original rules hash. No stats or abilities move.
KPack? _historicalRarity(KPack pack) {
  final bytes = pack.files[_oldRarity];
  if (bytes == null) return null;
  try {
    final patch = asJson(readJson(bytes, limit: 128 * 1024));
    final converted = strings(patch['converted']).toSet();
    if (converted.isEmpty || converted.length > CardLinter.cardLimit) {
      return null;
    }
    for (final id in converted) {
      final card = pack.rules[id];
      if (card.rarity != Rarity.special ||
          pack.rules.factions[card.faction]?.allyOnly != true) {
        return null;
      }
    }
    final old = _archiveVersion(pack, {
      _oldRarity: null,
      _cards: _retier(pack, converted, Rarity.elite),
    });
    return old.rulesHash == patch['prior'] ? old : null;
  } catch (_) {
    return null;
  }
}
