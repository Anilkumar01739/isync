// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
export 'cross_tab_sync_stub.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'cross_tab_sync_stub.dart';

class WebCrossTabSync implements CrossTabSync {
  html.BroadcastChannel? _channel;
  final _controller = StreamController<Map<String, dynamic>>.broadcast();

  WebCrossTabSync() {
    // 1. Web BroadcastChannel (instant messaging across tabs of same origin)
    try {
      _channel = html.BroadcastChannel('gk_cinema_sync_channel');
      _channel?.onMessage.listen((event) {
        try {
          final data = event.data;
          if (data is Map) {
            _controller.add(Map<String, dynamic>.from(data));
          } else if (data is String) {
            final decoded = jsonDecode(data);
            if (decoded is Map) {
              _controller.add(Map<String, dynamic>.from(decoded));
            }
          }
        } catch (_) {}
      });
    } catch (_) {}

    // 2. Storage event fallback (triggers in all other tabs when localStorage key is updated)
    try {
      html.window.onStorage.listen((event) {
        try {
          if (event.key == 'gk_cinema_sync_event' && event.newValue != null) {
            final decoded = jsonDecode(event.newValue!);
            if (decoded is Map) {
              _controller.add(Map<String, dynamic>.from(decoded));
            }
          }
        } catch (_) {}
      });
    } catch (_) {}
  }

  @override
  void broadcast(Map<String, dynamic> message) {
    // Send to other tabs via BroadcastChannel
    try {
      _channel?.postMessage(message);
    } catch (_) {}

    // Also persist sync event for storage event listening tabs
    try {
      final payload = {
        ...message,
        '_ts': DateTime.now().microsecondsSinceEpoch,
      };
      html.window.localStorage['gk_cinema_sync_event'] = jsonEncode(payload);
    } catch (_) {}
  }

  @override
  Stream<Map<String, dynamic>> get messages => _controller.stream;
}

CrossTabSync getCrossTabSync() => WebCrossTabSync();
