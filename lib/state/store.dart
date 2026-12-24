/// Local persistence boundary, deliberately independent of Flutter.
abstract interface class LocalStore {
  Future<String?> get(String key);
  Future<void> put(String key, String value);
  Future<void> remove(String key);
}

abstract interface class StoreCleanup {
  Future<void> removePrefix(String prefix);
}

/// A copied or re-imported mod keeps its own decks, checkpoint and battles,
/// even if both its package ID and rules hash are identical to another mod.
final class ModStore implements LocalStore {
  ModStore(this.store, String slot) : _prefix = 'mod.$slot.';
  final LocalStore store;
  final String _prefix;
  static LocalStore scope(LocalStore store, String? slot) =>
      slot == null ? store : ModStore(store, slot);

  @override
  Future<String?> get(String key) => store.get('$_prefix$key');
  @override
  Future<void> put(String key, String value) =>
      store.put('$_prefix$key', value);
  @override
  Future<void> remove(String key) => store.remove('$_prefix$key');

  Future<void> purge() async {
    final data = store;
    if (data is StoreCleanup) {
      await (data as StoreCleanup).removePrefix(_prefix);
    }
  }
}

final class MemoryStore implements LocalStore, StoreCleanup {
  final _items = <String, String>{};

  @override
  Future<String?> get(String key) async => _items[key];
  @override
  Future<void> put(String key, String value) async {
    _items[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _items.remove(key);
  }

  @override
  Future<void> removePrefix(String prefix) async {
    _items.removeWhere((key, _) => key.startsWith(prefix));
  }
}
