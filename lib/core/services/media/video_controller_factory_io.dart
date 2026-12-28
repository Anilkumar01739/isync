import 'dart:io';
import 'package:video_player/video_player.dart';

VideoPlayerController createPlatformVideoController(String url, {Map<String, String>? httpHeaders}) {
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: httpHeaders ?? const {},
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
  } else if (url.startsWith('content://')) {
    return VideoPlayerController.contentUri(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
  } else {
    return VideoPlayerController.file(
      File(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
  }
}
