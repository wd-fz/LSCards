import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';

final class Preferences implements LocalStore {
  final _preferences = SharedPreferencesAsync();
  @override
  Future<String?> get(String key) => _preferences.getString('lscards.$key');
  @override
  Future<void> put(String key, String value) =>
      _preferences.setString('lscards.$key', value);
  @override
  Future<void> remove(String key) => _preferences.remove('lscards.$key');
}
