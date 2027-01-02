import '../core/core.dart';
import '../pack/kpack.dart';
import 'deck.dart';

/// Optional curated lists. A workshop change may invalidate one template
/// without preventing unrelated decks or cards from being used.
List<Deck> presets(KPack pack, {bool strict = false}) {
  final bytes = pack.files['assets/presets.json'];
  if (bytes == null) return const [];
  final result = <Deck>[];
  try {
    for (final raw in (readJson(bytes) as List).take(256)) {
      try {
        final item = asJson(raw);
        final counts = asJson(item['copies']);
        final list = <String>[];
        for (final entry in counts.entries) {
          final count = entry.value as int;
          if (count < 1 ||
              count > Rarity.standard.copies ||
              list.length + count > deckSize) {
            throw const FormatException('Invalid preset count');
          }
          list.addAll(List.filled(count, entry.key));
        }
        final name = pack.lookup(item['name'] as String);
        final deck = Deck(
          name ?? '',
          item['faction'] as String,
          list,
          ally: item['ally'] as String?,
        );
        deck.validate(pack.rules);
        result.add(deck);
      } on Object {
        if (strict) rethrow;
      }
    }
  } on Object {
    if (strict) rethrow;
  }
  return List.unmodifiable(result);
}
