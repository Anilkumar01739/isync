import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../rooms/screens/create_room_screen.dart';
import 'upload_screen.dart';

class MyVideosScreen extends ConsumerWidget {
  const MyVideosScreen({super.key});

  void _showActionSheet(BuildContext context, WidgetRef ref, VideoItem video) {
    HapticFeedback.lightImpact();
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext ctx) => CupertinoActionSheet(
        title: Text(video.title, style: const TextStyle(fontWeight: FontWeight.bold)),
        message: Text('${video.formattedDuration} • ${video.formattedSize}'),
        actions: <CupertinoActionSheetAction>[
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => CreateRoomScreen(selectedVideo: video),
                ),
              );
            },
            child: const Text('Host Cinema Screening', style: TextStyle(color: GKColors.accent)),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(cinemaServiceProvider).deleteUploadedVideo(video.id);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Video removed from library'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Delete Video'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final videosAsync = ref.watch(uploadedVideosProvider);

    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            icon: const Icon(CupertinoIcons.plus, color: GKColors.primary, size: 22),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                CupertinoPageRoute(builder: (_) => const UploadScreen()),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: videosAsync.when(
        data: (videos) {
          if (videos.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: GKColors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(CupertinoIcons.play_rectangle, size: 48, color: GKColors.textSecondary),
                    ),
                    const SizedBox(height: 18),
                    const Text('No Videos in Library', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 6),
                    const Text(
                      'Paste your Google Drive link or video URL to host cinema screenings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: GKColors.textSecondary),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: GKColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).push(
                            CupertinoPageRoute(builder: (_) => const UploadScreen()),
                          );
                        },
                        icon: const Icon(CupertinoIcons.play_circle_fill, size: 16),
                        label: const Text('Stream Google Drive Video', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            itemCount: videos.length,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (context, index) {
              final video = videos[index];
              return Container(
                decoration: BoxDecoration(
                  color: GKColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Video Thumbnail
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Image.network(
                              video.thumbnail,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: GKColors.surfaceElevated,
                                child: const Icon(CupertinoIcons.film, size: 40, color: GKColors.textSecondary),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              video.formattedDuration,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  video.title,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.white),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${video.formattedSize} • ${DateFormat.yMMMd().format(video.createdAt)}',
                                  style: const TextStyle(fontSize: 12, color: GKColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Host Party Button
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(context).push(
                                CupertinoPageRoute(
                                  builder: (_) => CreateRoomScreen(selectedVideo: video),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: GKColors.primary,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Host Party',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // More options ellipsis button
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(CupertinoIcons.ellipsis, color: GKColors.textSecondary, size: 20),
                            onPressed: () => _showActionSheet(context, ref, video),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CupertinoActivityIndicator(color: GKColors.primary)),
        error: (err, _) => Center(child: Text('Error: $err', style: const TextStyle(color: GKColors.error))),
      ),
    );
  }
}
