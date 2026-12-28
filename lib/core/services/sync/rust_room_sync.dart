import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Real-time WebSocket sync client for the GK Cinema Rust backend on Render.
///
/// Uses Dart's built-in `WebSocket` (no extra pub dependencies required).
/// Once deployed to Render, update [defaultBaseUrl] to your live service URL,
/// e.g. `https://gk-cinema-backend.onrender.com`.
class RustRoomSync {
  RustRoomSync._internal();
  static final RustRoomSync instance = RustRoomSync._internal();

  /// Replace with your deployed Render URL (or pass via `--dart-define=BACKEND_URL=...`).
  static const String defaultBaseUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'http://localhost:8080',
  );

  String _baseUrl = defaultBaseUrl;
  String get baseUrl => _baseUrl;

  void configure(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    _baseUrl = trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  String _wsUrl(String roomId) {
    final cleanId = roomId.trim().toUpperCase();
    final wsBase = _baseUrl.startsWith('https://')
        ? _baseUrl.replaceFirst('https://', 'wss://')
        : _baseUrl.startsWith('http://')
            ? _baseUrl.replaceFirst('http://', 'ws://')
            : _baseUrl;
    return '$wsBase/ws/$cleanId';
  }

  WebSocket? _socket;
  String? _connectedRoomId;
  int _lastAppliedSeq = 0;
  bool _manualClose = false;
  Timer? _reconnectTimer;

  final _eventController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _eventController.stream;

  bool get isConnected => _socket != null && _socket!.readyState == WebSocket.open;

  Future<void> connect(String roomId) async {
    final cleanId = roomId.trim().toUpperCase();
    if (_connectedRoomId == cleanId && isConnected) return;

    await disconnect();
    _manualClose = false;
    _connectedRoomId = cleanId;
    _lastAppliedSeq = 0;
    await _openSocket(cleanId);
  }

  Future<void> _openSocket(String roomId) async {
    try {
      final url = _wsUrl(roomId);
      final ws = await WebSocket.connect(url).timeout(const Duration(seconds: 6));
      _socket = ws;
      if (kDebugMode) debugPrint('RustRoomSync connected: $url');

      ws.listen(
        (raw) {
          if (raw is! String) return;
          try {
            final data = jsonDecode(raw) as Map<String, dynamic>;
            final type = data['type']?.toString();
            final seq = (data['seq'] as num?)?.toInt();

            // Monotonic sequence guard: eliminates stale backward jumps forever.
            if (seq != null &&
                (type == 'playback_sync' || type == 'snapshot' || type == 'video_change')) {
              if (type != 'snapshot' && seq < _lastAppliedSeq) return;
              _lastAppliedSeq = seq;
            }

            if (!_eventController.isClosed) {
              _eventController.add(data);
            }
          } catch (e) {
            if (kDebugMode) debugPrint('RustRoomSync parse error: $e');
          }
        },
        onDone: () {
          _socket = null;
          if (!_manualClose && _connectedRoomId == roomId) {
            _scheduleReconnect(roomId);
          }
        },
        onError: (e) {
          if (kDebugMode) debugPrint('RustRoomSync socket error: $e');
          _socket = null;
          if (!_manualClose && _connectedRoomId == roomId) {
            _scheduleReconnect(roomId);
          }
        },
      );
    } catch (e) {
      if (kDebugMode) debugPrint('RustRoomSync connect failed: $e');
      if (!_manualClose && _connectedRoomId == roomId) {
        _scheduleReconnect(roomId);
      }
    }
  }

  void _scheduleReconnect(String roomId) {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 2), () {
      if (!_manualClose && _connectedRoomId == roomId) {
        _openSocket(roomId);
      }
    });
  }

  void send(Map<String, dynamic> event) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(event));
    } catch (e) {
      if (kDebugMode) debugPrint('RustRoomSync send error: $e');
    }
  }

  void sendPlaybackSync({
    required bool isPlaying,
    required double positionSeconds,
    String? actorId,
  }) {
    send({
      'type': 'playback_sync',
      'isPlaying': isPlaying,
      'position': positionSeconds,
      'actorId': ?actorId,
    });
  }

  void sendVideoChange(Map<String, dynamic> video) {
    send({
      'type': 'video_change',
      'video': video,
    });
  }

  void sendChat(Map<String, dynamic> chat) {
    send({
      'type': 'chat_message',
      'chat': chat,
    });
  }

  void sendReaction(Map<String, dynamic> reaction) {
    send({
      'type': 'reaction',
      'reaction': reaction,
    });
  }

  Future<void> disconnect() async {
    _manualClose = true;
    _reconnectTimer?.cancel();
    _connectedRoomId = null;
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
  }
}
