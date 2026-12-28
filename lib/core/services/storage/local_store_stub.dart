abstract class LocalStore {
  Future<void> setString(String key, String value);
  Future<String?> getString(String key);
}

LocalStore getLocalStore() => throw UnsupportedError('Platform not supported');
