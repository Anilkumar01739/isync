import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Direct audio+video URL for the native player. No YouTube iframe / WebView.
class YoutubeNativeStream {
  static const headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Referer': 'https://www.youtube.com/',
  };

  static Future<String> resolveUrl(String videoId) async {
    final yt = YoutubeExplode();
    try {
      final manifest = await yt.videos.streamsClient.getManifest(videoId);
      if (manifest.muxed.isNotEmpty) {
        return manifest.muxed.withHighestBitrate().url.toString();
      }
      if (manifest.hls.isNotEmpty) {
        return manifest.hls.withHighestBitrate().url.toString();
      }
      throw StateError('No playable YouTube stream for $videoId');
    } finally {
      yt.close();
    }
  }
}
