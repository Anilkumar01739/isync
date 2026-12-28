export 'gdrive_stream_resolver_stub.dart'
    if (dart.library.html) 'gdrive_stream_resolver_web.dart'
    if (dart.library.io) 'gdrive_stream_resolver_io.dart';
