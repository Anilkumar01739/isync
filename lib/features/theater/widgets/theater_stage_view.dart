import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:video_player/video_player.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/media/gdrive_player_widget.dart';
import '../../../core/services/media/youtube_embed_player.dart';
import 'theater_floating_overlays.dart';

/// Full-screen theater stage: video frame + tap layer + optional overlays.
class TheaterStageView extends StatelessWidget {
  const TheaterStageView({
    super.key,
    required this.isLandscape,
    required this.showTransportDeck,
    required this.chromeOverlayOpacity,
    required this.chromeOverlayIgnoresPointers,
    required this.onToggleControls,
    required this.isPlaying,
    required this.videoController,
    this.youtubeController,
    required this.isGoogleDrive,
    required this.gDriveId,
    required this.gDrivePreviewUrl,
    required this.positionSeconds,
    required this.showControls,
    required this.syncToastText,
    required this.floatingMessages,
    required this.reactions,
    required this.onSeekBack10,
    required this.onSeekForward10,
    required this.onTogglePlayPause,
  });

  final bool isLandscape;
  final bool showTransportDeck;
  final double chromeOverlayOpacity;
  final bool chromeOverlayIgnoresPointers;
  final VoidCallback onToggleControls;

  final bool isPlaying;

  final VideoPlayerController? videoController;
  final YouTubeEmbedController? youtubeController;
  final bool isGoogleDrive;
  final String? gDriveId;
  final String? gDrivePreviewUrl;
  final double positionSeconds;

  final bool showControls;
  final String? syncToastText;
  final List<FloatingChatMessage> floatingMessages;
  final List<FloatingReaction> reactions;

  final VoidCallback onSeekBack10;
  final VoidCallback onSeekForward10;
  final VoidCallback onTogglePlayPause;

  static const _ratio = 16 / 9;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: _VideoFrame(
          isPlaying: isPlaying,
          videoController: videoController,
          youtubeController: youtubeController,
          isGoogleDrive: isGoogleDrive,
          gDriveId: gDriveId,
          gDrivePreviewUrl: gDrivePreviewUrl,
          positionSeconds: positionSeconds,
          showControls: showControls,
          syncToastText: syncToastText,
        )),
        Positioned.fill(
          child: PointerInterceptor(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onToggleControls,
              child: const SizedBox.expand(),
            ),
          ),
        ),
        if (floatingMessages.isNotEmpty)
          Positioned(
            left: 16,
            top: isLandscape ? 54 : 72,
            child: IgnorePointer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final m in floatingMessages)
                    FloatingChatMessageBubble(key: ValueKey(m.id), msg: m),
                ],
              ),
            ),
          ),
        if (reactions.isNotEmpty)
          IgnorePointer(
            child: Stack(
              children: [
                for (final r in reactions) ReactionBubble(key: ValueKey(r.id), reaction: r),
              ],
            ),
          ),
        if (showTransportDeck && isLandscape)
          Center(
            child: AnimatedOpacity(
              opacity: chromeOverlayOpacity,
              duration: const Duration(milliseconds: 250),
              child: IgnorePointer(
                ignoring: chromeOverlayIgnoresPointers,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: onSeekBack10,
                      icon: const Icon(CupertinoIcons.gobackward_10, color: Colors.white, size: 26),
                      style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    ),
                    const SizedBox(width: 20),
                    IconButton(
                      onPressed: onTogglePlayPause,
                      iconSize: 36,
                      icon: Icon(
                        isPlaying ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                        color: Colors.white,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: GKColors.primary.withValues(alpha: 0.88),
                        padding: const EdgeInsets.all(14),
                      ),
                    ),
                    const SizedBox(width: 20),
                    IconButton(
                      onPressed: onSeekForward10,
                      icon: const Icon(CupertinoIcons.goforward_10, color: Colors.white, size: 26),
                      style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VideoFrame extends StatelessWidget {
  const _VideoFrame({
    required this.isPlaying,
    required this.videoController,
    this.youtubeController,
    required this.isGoogleDrive,
    required this.gDriveId,
    required this.gDrivePreviewUrl,
    required this.positionSeconds,
    required this.showControls,
    required this.syncToastText,
  });

  final bool isPlaying;
  final VideoPlayerController? videoController;
  final YouTubeEmbedController? youtubeController;
  final bool isGoogleDrive;
  final String? gDriveId;
  final String? gDrivePreviewUrl;
  final double positionSeconds;
  final bool showControls;
  final String? syncToastText;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final maxH = constraints.maxHeight;
          if (maxW <= 0 || maxH <= 0 || !maxW.isFinite || !maxH.isFinite) {
            return const SizedBox.shrink();
          }
          var w = maxW;
          var h = w / TheaterStageView._ratio;
          if (h > maxH) {
            h = maxH;
            w = h * TheaterStageView._ratio;
          }

          return Center(
            child: SizedBox(
              width: w,
              height: h,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildCore(),
                  if (isGoogleDrive && showControls)
                    const Positioned(
                      top: 10,
                      left: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Text(
                            'Drive',
                            style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                  if (syncToastText != null)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.82),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          syncToastText!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  if (videoController != null &&
                      videoController!.value.isInitialized &&
                      videoController!.value.isBuffering)
                    const Center(
                      child: SizedBox(
                        width: 42,
                        height: 42,
                        child: CircularProgressIndicator(color: GKColors.primary, strokeWidth: 3),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCore() {
    if (youtubeController != null) {
      return YouTubeEmbedPlayer(controller: youtubeController!);
    }
    if (videoController != null && videoController!.value.isInitialized) {
      return VideoPlayer(videoController!);
    }
    if (isGoogleDrive && gDriveId != null && gDrivePreviewUrl != null) {
      return GDrivePlayerWidget(
        driveId: gDriveId!,
        previewUrl: gDrivePreviewUrl!,
        isPlaying: isPlaying,
        positionSeconds: positionSeconds,
      );
    }
    return const Center(
      child: SizedBox(
        width: 42,
        height: 42,
        child: CircularProgressIndicator(color: GKColors.primary, strokeWidth: 3),
      ),
    );
  }
}