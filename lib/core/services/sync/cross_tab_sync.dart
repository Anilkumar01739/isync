export 'cross_tab_sync_stub.dart'
    if (dart.library.html) 'cross_tab_sync_web.dart'
    if (dart.library.io) 'cross_tab_sync_io.dart';
