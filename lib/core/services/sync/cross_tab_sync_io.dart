export 'cross_tab_sync_stub.dart';
import 'dart:async';
import 'cross_tab_sync_stub.dart';

class IoCrossTabSync implements CrossTabSync {
  final _controller = StreamController<Map<String, dynamic>>.broadcast();

  @override
  void broadcast(Map<String, dynamic> message) {
    _controller.add(message);
  }

  @override
  Stream<Map<String, dynamic>> get messages => _controller.stream;
}

CrossTabSync getCrossTabSync() => IoCrossTabSync();
