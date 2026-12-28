import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../upload/screens/upload_screen.dart';
import '../../rooms/screens/create_room_screen.dart';
import '../../rooms/screens/join_room_screen.dart';
import '../../rooms/screens/waiting_room_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../youtube/screens/youtube_party_screen.dart';

class HomeDashboard extends ConsumerWidget {
  const HomeDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final userAsync = ref.watch(authUserProvider);
    final allRoomsAsync = ref.watch(allRoomsProvider);
    final uploadedVideosAsync = ref.watch(uploadedVideosProvider);

    return Scaffold(
      backgroundColor: GKColors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: GKColors.primary,
          backgroundColor: GKColors.surface,
          onRefresh: () async {
            HapticFeedback.lightImpact();
            await ref.read(cinemaServiceProvider).refreshActiveRooms();
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // iOS Large Navigation Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'STREAM TOGETHER',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: GKColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'iSync',
                          style: theme.textTheme.displayMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ],
                    ),
                    userAsync.when(
                      data: (user) => GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).push(
                            CupertinoPageRoute(builder: (_) => const ProfileScreen()),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: GKColors.primary.withValues(alpha: 0.6), width: 1.5),
                          ),
                          child: UserAvatar(name: user.name, photoUrl: user.photoUrl, radius: 19),
                        ),
                      ),
                      loading: () => const CircleAvatar(radius: 19, backgroundColor: GKColors.surfaceElevated),
                      error: (_, _) => const CircleAvatar(radius: 19, backgroundColor: GKColors.surfaceElevated),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Apple Quick Actions (2-Column Squircle Cards)
                Row(
                  children: [
                    // Create Room Action
                    Expanded(
                      child: _buildActionTile(
                        context: context,
                        icon: CupertinoIcons.plus_app_fill,
                        iconColor: GKColors.primary,
                        title: 'Host Party',
                        subtitle: 'Create a room',
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).push(
                            CupertinoPageRoute(builder: (_) => const UploadScreen()),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Join via Link Action
                    Expanded(
                      child: _buildActionTile(
                        context: context,
                        icon: CupertinoIcons.link,
                        iconColor: GKColors.accent,
                        title: 'Join Room',
                        subtitle: 'Paste code or link',
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).push(
                            CupertinoPageRoute(builder: (_) => const JoinRoomScreen()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Full-Width Apple-Style YouTube Button
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF0000),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).push(
                        CupertinoPageRoute(builder: (_) => const YouTubePartyScreen()),
                      );
                    },
                    icon: const Icon(CupertinoIcons.play_rectangle_fill, size: 22, color: Colors.white),
                    label: const Text(
                      'YouTube',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // 🍿 Active Cinema Rooms Section
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: GKColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'YOUR LIVE SCREENINGS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: GKColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(CupertinoIcons.arrow_2_circlepath, color: GKColors.accent, size: 18),
                          tooltip: 'Sync Active Rooms',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            ref.read(cinemaServiceProvider).refreshActiveRooms();
                          },
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              CupertinoPageRoute(builder: (_) => const JoinRoomScreen()),
                            );
                          },
                          child: const Text(
                            'See All',
                            style: TextStyle(color: GKColors.accent, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Active Rooms Content
                allRoomsAsync.when(
                  data: (rooms) {
                    final activeRooms = rooms.where((r) {
                      final isDemo = r.roomId == 'GKZQ6P' ||
                          r.roomName.toLowerCase().contains('test') ||
                          r.roomName.toLowerCase().contains('community premiere') ||
                          r.video.title.toLowerCase().contains('bunny') ||
                          r.video.title.toLowerCase().contains('oceans');
                      return r.status != RoomStatus.ended && !isDemo;
                    }).toList();
                    if (activeRooms.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                        decoration: BoxDecoration(
                          color: GKColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: GKColors.surfaceElevated,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(CupertinoIcons.film, size: 28, color: GKColors.textSecondary),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No Active Parties',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Create a party with friends or join with an invite code.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: GKColors.textSecondary),
                            ),
                          ],
                        ),
                      );
                    }

                    return Container(
                      decoration: BoxDecoration(
                        color: GKColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: activeRooms.length,
                        separatorBuilder: (_, _) => const Padding(
                          padding: EdgeInsets.only(left: 88),
                          child: Divider(color: GKColors.separator, height: 1),
                        ),
                        itemBuilder: (context, index) {
                          final room = activeRooms[index];
                          final isFull = room.isFull;

                          return InkWell(
                            onTap: () async {
                              HapticFeedback.selectionClick();
                              try {
                                final service = ref.read(cinemaServiceProvider);
                                final joined = await service.joinRoom(room.roomId);
                                if (!context.mounted) return;
                                Navigator.of(context).push(
                                  CupertinoPageRoute(builder: (_) => WaitingRoomScreen(roomId: joined.roomId)),
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(e.toString().replaceAll('Exception: ', '')),
                                    backgroundColor: GKColors.error,
                                  ),
                                );
                              }
                            },
                            borderRadius: BorderRadius.vertical(
                              top: index == 0 ? const Radius.circular(16) : Radius.zero,
                              bottom: index == activeRooms.length - 1 ? const Radius.circular(16) : Radius.zero,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  // Video Thumbnail
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 68,
                                      height: 48,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Image.network(
                                            room.video.thumbnail,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Container(color: GKColors.surfaceElevated),
                                          ),
                                          Container(
                                            color: Colors.black26,
                                            child: const Center(
                                              child: Icon(CupertinoIcons.play_circle_fill, color: Colors.white, size: 20),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),

                                  // Room Info
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          room.roomName,
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Host: ${room.hostName}',
                                          style: const TextStyle(color: GKColors.textSecondary, fontSize: 12),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),

                                  // Capacity Pill + Join Button + Delete Button
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isFull ? GKColors.error.withValues(alpha: 0.15) : GKColors.surfaceElevated,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              room.capacity == RoomCapacity.unlimited
                                                  ? '${room.memberCount} watching'
                                                  : '${room.memberCount}/${room.capacity.maxCount}',
                                              style: TextStyle(
                                                color: isFull ? GKColors.error : GKColors.accentGold,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: isFull ? GKColors.surfaceElevated : GKColors.primary,
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              isFull ? 'Full' : 'Join',
                                              style: TextStyle(
                                                color: isFull ? GKColors.textSecondary : Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 6),
                                      IconButton(
                                        icon: const Icon(CupertinoIcons.trash, color: GKColors.textSecondary, size: 17),
                                        tooltip: 'Delete Screening',
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        onPressed: () => _confirmDeleteScreening(context, ref, room),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: CupertinoActivityIndicator(color: GKColors.primary),
                    ),
                  ),
                  error: (e, _) => Text('Error loading rooms: $e', style: const TextStyle(color: GKColors.error)),
                ),

                const SizedBox(height: 32),

                // 🎬 Uploaded Cinema Videos Section
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'SCREENING LIBRARY',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: GKColors.textSecondary,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).push(
                          CupertinoPageRoute(builder: (_) => const UploadScreen()),
                        );
                      },
                      icon: const Icon(CupertinoIcons.link, size: 14, color: GKColors.accent),
                      label: const Text(
                        'Add Stream',
                        style: TextStyle(color: GKColors.accent, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                uploadedVideosAsync.when(
                  data: (videos) {
                    final filteredVideos = videos.where((v) {
                      final isDemo = v.ownerId == 'gk_cinema_curated' ||
                          v.id.contains('oceans') ||
                          v.id.contains('bunny') ||
                          v.title.toLowerCase().contains('bunny') ||
                          v.title.toLowerCase().contains('oceans');
                      return !isDemo;
                    }).toList();

                    if (filteredVideos.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: GKColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: GKColors.surfaceElevated,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(CupertinoIcons.videocam, color: GKColors.textSecondary, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('No videos in library', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white)),
                                  const SizedBox(height: 2),
                                  const Text('Add a Google Drive link or video stream to start a cinema party.', style: TextStyle(fontSize: 12, color: GKColors.textSecondary)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return SizedBox(
                      height: 180,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: filteredVideos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final video = filteredVideos[index];
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(context).push(
                                CupertinoPageRoute(
                                  builder: (_) => CreateRoomScreen(selectedVideo: video),
                                ),
                              );
                            },
                            child: Container(
                              width: 190,
                              decoration: BoxDecoration(
                                color: GKColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                    child: SizedBox(
                                      height: 105,
                                      width: 190,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Image.network(
                                            video.thumbnail,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Container(color: GKColors.surfaceElevated),
                                          ),
                                          Positioned(
                                            bottom: 6,
                                            right: 6,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.75),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                video.formattedDuration,
                                                style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          video.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.white),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              video.formattedSize,
                                              style: const TextStyle(fontSize: 11, color: GKColors.textSecondary),
                                            ),
                                            const Text(
                                              'Host →',
                                              style: TextStyle(fontSize: 12, color: GKColors.primary, fontWeight: FontWeight.w700),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),

                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: GKColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GKColors.borderSubtle, width: 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white, letterSpacing: -0.2),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: GKColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteScreening(BuildContext context, WidgetRef ref, CinemaRoom room) {
    HapticFeedback.lightImpact();
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Live Screening?'),
        content: Text(
          'Are you sure you want to delete and end "${room.roomName}"? This will remove the screening for all participants on all devices.',
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.of(ctx).pop();
              HapticFeedback.heavyImpact();
              await ref.read(cinemaServiceProvider).deleteRoom(room.roomId);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Screening "${room.roomName}" deleted'),
                    backgroundColor: GKColors.surfaceElevated,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
