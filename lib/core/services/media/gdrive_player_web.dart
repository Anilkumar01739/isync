// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

final Map<String, html.VideoElement> _activeVideos = {};
final Set<String> _registeredViews = {};

class _GDriveSyncState {
  bool isPlaying;
  double positionSeconds;

  _GDriveSyncState({required this.isPlaying, required this.positionSeconds});
}

final Map<String, _GDriveSyncState> _lastGDriveSyncApplied = {};

String _streamUrlFor(String driveId) {
  return 'https://drive.usercontent.google.com/download?id=$driveId&export=download&confirm=t';
}

void _applyVideoSync(html.VideoElement video, {required bool isPlaying, required double positionSeconds}) {
  final target = positionSeconds.isFinite ? positionSeconds : 0.0;
  if ((video.currentTime - target).abs() > 2.2) {
    try {
      video.currentTime = target;
    } catch (_) {}
  }
  if (isPlaying) {
    video.play().catchError((_) {});
  } else {
    video.pause();
  }
}

Widget buildPlatformGDrivePlayer({
  required String driveId,
  required String previewUrl,
  required bool isPlaying,
  required double positionSeconds,
}) {
  final viewType = 'gdrive-stream-$driveId';

  if (!_registeredViews.contains(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(
      viewType,
      (int viewId) {
        final video = html.VideoElement()
          ..id = 'gdrive-video-$driveId'
          ..src = _streamUrlFor(driveId)
          ..controls = false
          ..autoplay = false
          ..preload = 'auto'
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.objectFit = 'contain'
          ..style.backgroundColor = 'black';
        _activeVideos[driveId] = video;
        video.onLoadedData.first.then((_) {
          _applyVideoSync(video, isPlaying: isPlaying, positionSeconds: positionSeconds);
        });
        return video;
      },
    );
    _registeredViews.add(viewType);
  } else {
    final video = _activeVideos[driveId];
    if (video != null) {
      _applyVideoSync(video, isPlaying: isPlaying, positionSeconds: positionSeconds);
    }
  }

  return HtmlElementView(viewType: viewType);
}

void updateGDriveSync({
  required String driveId,
  required bool isPlaying,
  required double positionSeconds,
}) {
  final last = _lastGDriveSyncApplied[driveId];
  if (last != null &&
      last.isPlaying == isPlaying &&
      (last.positionSeconds - positionSeconds).abs() < 0.75) {
    return;
  }
  _lastGDriveSyncApplied[driveId] = _GDriveSyncState(isPlaying: isPlaying, positionSeconds: positionSeconds);

  final video = _activeVideos[driveId];
  if (video == null) return;
  _applyVideoSync(video, isPlaying: isPlaying, positionSeconds: positionSeconds);
}