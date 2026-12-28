class GoogleDriveStreamResult {
  final String streamUrl;
  final Map<String, String> headers;

  GoogleDriveStreamResult({
    required this.streamUrl,
    required this.headers,
  });
}

class GoogleDriveStreamResolver {
  static Future<GoogleDriveStreamResult?> resolve(String fileId) async {
    return GoogleDriveStreamResult(
      streamUrl: 'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=t',
      headers: const {},
    );
  }
}
