import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../upload/screens/upload_screen.dart';
import '../../youtube/screens/youtube_explore_screen.dart';
import '../../rooms/screens/create_room_screen.dart';
import '../../rooms/screens/join_room_screen.dart';
import '../../rooms/screens/waiting_room_screen.dart';
import '../../profile/screens/profile_screen.dart';

class HomeDashboard extends ConsumerWidget {
  const HomeDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final userAsync = ref.watch(authUserProvider);
    final allRoomsAsync = ref.watch(allRoomsProvider);
    final uploadedVideosAsync = ref.watch(uploadedVideosProvider);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Brand & Profile
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.local_movies_rounded, color: AppColors.primaryRed, size: 28),
                          const SizedBox(width: 8),
                          Text(
                            'GK CINEMA',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              letterSpacing: 2,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Your Private Cinema',
                        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  userAsync.when(
                    data: (user) => GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const ProfileScreen()),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primaryRed, width: 2),
                        ),
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: AppColors.surfaceElevated,
                          backgroundImage: NetworkImage(user.photoUrl),
                          onBackgroundImageError: (_, _) {},
                          child: user.photoUrl.isEmpty ? Text(user.name[0]) : null,
                        ),
                      ),
                    ),
                    loading: () => const CircleAvatar(radius: 20),
                    error: (_, _) => const CircleAvatar(radius: 20),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // PRD Section 6: "What do you want to watch?"
              Text(
                'What do you want to watch?',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 19,
                ),
              ),
              const SizedBox(height: 16),

              // The 2 Major Video Options (Upload & YouTube)
              Row(
                children: [
                  // 📁 Upload Video Card
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const UploadScreen()),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        height: 135,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: AppColors.darkCardGradient,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderSubtle),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryRed.withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.primaryRed.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.folder_open_rounded, color: AppColors.primaryRed, size: 28),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Upload Video',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'MP4, MKV, MOV',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // ▶️ YouTube Card
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const YouTubeExploreScreen()),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        height: 135,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: AppColors.darkCardGradient,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderSubtle),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFF0000).withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF0000).withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFFF0000), size: 28),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'YouTube',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Trailers & Movies',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Quick Actions: + Create Room and 🔑 Join Room (PRD Section 6)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        // Quick default video if not picked
                        uploadedVideosAsync.whenData((videos) {
                          final video = videos.isNotEmpty ? videos.first : null;
                          if (video != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => CreateRoomScreen(selectedVideo: video)),
                            );
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const UploadScreen()),
                            );
                          }
                        });
                      },
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('+ Create Room'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const JoinRoomScreen()),
                        );
                      },
                      icon: const Icon(Icons.vpn_key_rounded, size: 18, color: AppColors.accentGold),
                      label: const Text('🔑 Join Room'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // 🍿 Active Cinema Rooms Section (PRD Section 6 & 20)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '🍿 Active Cinema Rooms',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const JoinRoomScreen()),
                      );
                    },
                    child: const Text('View All', style: TextStyle(color: AppColors.primaryRed, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              allRoomsAsync.when(
                data: (rooms) {
                  final activeRooms = rooms.where((r) => r.status != RoomStatus.ended).toList();
                  if (activeRooms.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: const Center(
                        child: Text(
                          'No active cinema rooms right now. Create one and invite friends!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: activeRooms.map((room) {
                      final isFull = room.isFull;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => WaitingRoomScreen(roomId: room.roomId)),
                            );
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 80,
                                    height: 52,
                                    child: Image.network(
                                      room.video.thumbnail,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(color: AppColors.surfaceLight),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        room.roomName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Code: ${room.roomId} • Host: ${room.hostName}',
                                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isFull ? AppColors.error.withValues(alpha: 0.2) : AppColors.surfaceElevated,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: isFull ? AppColors.error.withValues(alpha: 0.5) : AppColors.borderSubtle,
                                        ),
                                      ),
                                      child: Text(
                                        room.capacity == RoomCapacity.unlimited
                                            ? '${room.memberCount} / ∞'
                                            : '${room.memberCount} / ${room.capacity.maxCount}',
                                        style: TextStyle(
                                          color: isFull ? AppColors.error : AppColors.accentGold,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isFull ? 'Full' : 'Join',
                                      style: TextStyle(
                                        color: isFull ? AppColors.textMuted : AppColors.primaryRed,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('Error loading rooms: $e'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
