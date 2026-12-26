import 'dart:convert';

import '../core/core.dart';
import '../state/store.dart';
import 'deck.dart';

typedef DeckDraft = ({String id, Deck deck, String? original});

/// A partial deck (including exactly 24 cards) is never a legacy deck.
/// Serialize writes, including removal after "Done", in edit order.
final class DraftLibrary {
  DraftLibrary(this.store, String packId) : _key = 'deckDrafts.v1.$packId';
  final LocalStore store;
  final String _key;
  Future<void> _pending = Future.value();

  Future<List<DeckDraft>> _read() async {
    final json = jsonDecode(await store.get(_key) ?? '[]') as List;
    return [
      for (final j in json.map(asJson))
        (
          id: j['id'] as String,
          deck: Deck.fromJson(asJson(j['deck'])),
          original: j['original'] as String?,
        ),
    ];
  }

  Future<List<DeckDraft>> load() async {
    await _pending;
    return _read();
  }

  Future<void> put(DeckDraft value) => _write(value.id, value);
  Future<void> remove(String id) => _write(id, null);
  Future<void> _write(String id, DeckDraft? value) {
    final change = _pending.then((_) async {
      final all = await _read();
      all.removeWhere((d) => d.id == id);
      if (value != null) all.insert(0, value);
      await store.put(
        _key,
        jsonEncode([
          for (final d in all)
            {'id': d.id, 'deck': d.deck.toJson(), 'original': d.original},
        ]),
      );
    });
    _pending = change.catchError((Object _) {});
    return change;
  }
}
