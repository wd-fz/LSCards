import 'dart:convert';

import '../core/core.dart';
import '../state/store.dart';
import 'deck.dart';

/// Names are unique within a pack. Invalidated decks are retained so the user
/// can repair them after a rules update.
final class DeckLibrary {
  DeckLibrary(this.store, String packId, this.rules)
    : _key = 'decks.v1.$packId';
  final LocalStore store;
  final String _key;
  final RuleBook rules;

  Future<List<Deck>> load() async {
    final data = await store.get(_key);
    if (data == null) return [];
    final items = jsonDecode(data) as List<Object?>;
    return items
        .map((item) => Deck.fromJson(asJson(item)).upgrade(rules))
        .toList();
  }

  Future<void> _write(Iterable<Deck> decks) =>
      store.put(_key, canonicalJson(decks.map((d) => d.toJson()).toList()));

  Future<void> save(Deck deck, {String? replace}) async {
    deck.validate(rules);
    final items = await load();
    final duplicate = items.any(
      (d) => d.name == deck.name && d.name != replace,
    );
    if (duplicate) throw const FormatException('Duplicate deck name');
    final index = items.indexWhere((d) => d.name == replace);
    if (index == -1) {
      items.add(deck);
    } else {
      items[index] = deck;
    }
    await _write(items);
  }

  Future<void> remove(String name) async =>
      _write((await load()).where((d) => d.name != name));
}
