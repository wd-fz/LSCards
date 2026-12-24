import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';

final class Preferences implements LocalStore, StoreCleanup {
  final _preferences = SharedPreferencesAsync();
  @override
  Future<String?> get(String key) => _preferences.getString('lscards.$key');
  @override
  Future<void> put(String key, String value) =>
      _preferences.setString('lscards.$key', value);
  @override
  Future<void> removePrefix(String prefix) async {
    final keys = await _preferences.getKeys();
    for (final key in keys.where((key) => key.startsWith('lscards.$prefix'))) {
      await _preferences.remove(key);
    }
  }

  @override
  Future<void> remove(String key) => _preferences.remove('lscards.$key');
}
