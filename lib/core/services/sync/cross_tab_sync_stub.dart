import 'dart:async';

abstract class CrossTabSync {
  void broadcast(Map<String, dynamic> message);
  Stream<Map<String, dynamic>> get messages;
}

CrossTabSync getCrossTabSync() => throw UnsupportedError('CrossTabSync not supported');
