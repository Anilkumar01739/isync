export 'local_store_stub.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'local_store_stub.dart';

class IoLocalStore implements LocalStore {
  Directory? _dir;

  Future<Directory> _storageDir() async {
    if (_dir != null) return _dir!;
    final support = await getApplicationSupportDirectory();
    _dir = Directory('${support.path}/isync_store');
    if (!await _dir!.exists()) {
      await _dir!.create(recursive: true);
    }
    return _dir!;
  }

  String _sanitizeKey(String key) => key.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');

  Future<File> _getFile(String key) async {
    final dir = await _storageDir();
    return File('${dir.path}/${_sanitizeKey(key)}.json');
  }

  File _legacyFile(String key) {
    return File('${Directory.systemTemp.path}/gk_cinema_${_sanitizeKey(key)}.json');
  }

  @override
  Future<void> setString(String key, String value) async {
    try {
      await (await _getFile(key)).writeAsString(value);
    } catch (_) {}
  }

  @override
  Future<String?> getString(String key) async {
    try {
      final file = await _getFile(key);
      if (await file.exists()) {
        return await file.readAsString();
      }

      // One-time migration from older builds that used system temp (wiped on app close).
      final legacy = _legacyFile(key);
      if (await legacy.exists()) {
        final value = await legacy.readAsString();
        await file.writeAsString(value);
        try {
          await legacy.delete();
        } catch (_) {}
        return value;
      }
    } catch (_) {}
    return null;
  }
}

LocalStore getLocalStore() => IoLocalStore();