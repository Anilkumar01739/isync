import 'gdrive_stream_resolver_stub.dart';

class GoogleDriveStreamResolver {
  static Future<GoogleDriveStreamResult?> resolve(String fileId) async {
    // On web, direct CORS-friendly usercontent endpoint
    return GoogleDriveStreamResult(
      streamUrl: 'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=t',
      headers: const {},
    );
  }
}
