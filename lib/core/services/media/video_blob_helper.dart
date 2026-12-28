import 'video_blob_stub.dart'
    if (dart.library.html) 'video_blob_web.dart'
    if (dart.library.io) 'video_blob_io.dart';

String? createVideoBlob(List<int> bytes) => createVideoBlobUrl(bytes);
void revokeVideoBlob(String url) => revokeVideoBlobUrl(url);
