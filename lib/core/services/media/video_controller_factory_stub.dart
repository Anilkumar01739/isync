import 'package:video_player/video_player.dart';

VideoPlayerController createPlatformVideoController(String url, {Map<String, String>? httpHeaders}) {
  return VideoPlayerController.networkUrl(
    Uri.parse(url),
    httpHeaders: httpHeaders ?? const {},
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
  );
}
