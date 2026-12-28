import 'package:flutter/material.dart';
import 'gdrive_player_stub.dart'
    if (dart.library.html) 'gdrive_player_web.dart' as platform_impl;

class GDrivePlayerWidget extends StatelessWidget {
  final String driveId;
  final String previewUrl;
  final bool isPlaying;
  final double positionSeconds;

  const GDrivePlayerWidget({
    super.key,
    required this.driveId,
    required this.previewUrl,
    required this.isPlaying,
    required this.positionSeconds,
  });

  @override
  Widget build(BuildContext context) {
    return platform_impl.buildPlatformGDrivePlayer(
      driveId: driveId,
      previewUrl: previewUrl,
      isPlaying: isPlaying,
      positionSeconds: positionSeconds,
    );
  }
}

void updateGDriveSync({
  required String driveId,
  required bool isPlaying,
  required double positionSeconds,
}) {
  platform_impl.updateGDriveSync(
    driveId: driveId,
    isPlaying: isPlaying,
    positionSeconds: positionSeconds,
  );
}
