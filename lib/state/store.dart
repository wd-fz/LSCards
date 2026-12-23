/// Local persistence boundary, deliberately independent of Flutter.
abstract interface class LocalStore {
  Future<String?> get(String key);
  Future<void> put(String key, String value);
  Future<void> remove(String key);
}

final class MemoryStore implements LocalStore {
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
}
