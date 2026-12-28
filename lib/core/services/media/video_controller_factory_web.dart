import 'package:video_player/video_player.dart';

VideoPlayerController createPlatformVideoController(String url, {Map<String, String>? httpHeaders}) {
  // On web, both network URLs (http/https) and blob: URLs work with networkUrl
  return VideoPlayerController.networkUrl(
    Uri.parse(url),
    httpHeaders: httpHeaders ?? const {},
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
  );
}
