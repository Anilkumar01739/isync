// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
export 'local_store_stub.dart';
import 'dart:html' as html;
import 'local_store_stub.dart';

class WebLocalStore implements LocalStore {
  @override
  Future<void> setString(String key, String value) async {
    try {
      html.window.localStorage[key] = value;
    } catch (_) {}
  }

  @override
  Future<String?> getString(String key) async {
    try {
      return html.window.localStorage[key];
    } catch (_) {
      return null;
    }
  }
}

LocalStore getLocalStore() => WebLocalStore();
