import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../theater/screens/theater_screen.dart';

class WaitingRoomScreen extends ConsumerStatefulWidget {
  final String roomId;

  const WaitingRoomScreen({super.key, required this.roomId});

  @override
  ConsumerState<WaitingRoomScreen> createState() => _WaitingRoomScreenState();
}

class _WaitingRoomScreenState extends ConsumerState<WaitingRoomScreen> {
  final _chatInputController = TextEditingController();
  bool _navigatedToTheater = false;

  @override
  void dispose() {
    _chatInputController.dispose();
    super.dispose();
  }

  void _startMovie() async {
    final service = ref.read(cinemaServiceProvider);
    await service.startMovie(widget.roomId);
  }

  void _leaveRoom() async {
    final service = ref.read(cinemaServiceProvider);
    await service.leaveRoom(widget.roomId);
    if (mounted) Navigator.of(context).pop();
  }

  void _sendChat() {
    final text = _chatInputController.text.trim();
    if (text.isEmpty) return;
    ref.read(cinemaServiceProvider).sendChatMessage(widget.roomId, text);
    _chatInputController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roomAsync = ref.watch(singleRoomProvider(widget.roomId));
    final chatAsync = ref.watch(roomChatProvider(widget.roomId));
    final currentUser = ref.watch(cinemaServiceProvider).currentUser;

    return Scaffold(
      appBar: AppBar(
        title: Text('Waiting Room • ${widget.roomId}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              SharePlus.instance.share(
                ShareParams(text: '🎬 Join my cinema room: ${widget.roomId} on GK Cinema!'),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.exit_to_app_rounded, color: AppColors.error),
            onPressed: _leaveRoom,
          ),
        ],
      ),
      body: roomAsync.when(
        data: (room) {
          if (room == null || room.status == RoomStatus.ended) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.error),
                  const SizedBox(height: 16),
                  const Text('This room is closed or ended.'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Back to Home'),
                  ),
                ],
              ),
            );
          }

          // Auto navigate to theater when movie starts
          if (room.status == RoomStatus.playing && !_navigatedToTheater) {
            _navigatedToTheater = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => TheaterScreen(roomId: room.roomId)),
                );
              }
            });
          }

          final isHost = room.hostId == currentUser.id;

          return SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Room Code & Status Header
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                          decoration: BoxDecoration(
                            gradient: AppColors.darkCardGradient,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.primaryRed.withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            children: [
                              Text(
                                room.roomId,
                                style: theme.textTheme.displayMedium?.copyWith(
                                  letterSpacing: 6,
                                  color: AppColors.primaryRed,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                room.roomName,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  room.capacity == RoomCapacity.unlimited
                                      ? 'Capacity: Unlimited'
                                      : 'Capacity: ${room.capacity.maxCount} Viewers',
                                  style: const TextStyle(fontSize: 12, color: AppColors.accentGold, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Viewers Connected Representation (PRD Section 12)
                        Text('Audience In Waiting Room', style: theme.textTheme.titleSmall?.copyWith(color: AppColors.textSecondary)),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: Column(
                            children: [
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 20,
                                runSpacing: 16,
                                children: room.members.map((member) {
                                  return Column(
                                    children: [
                                      Stack(
                                        children: [
                                          CircleAvatar(
                                            radius: 26,
                                            backgroundColor: AppColors.surfaceLight,
                                            backgroundImage: NetworkImage(member.photoUrl),
                                            onBackgroundImageError: (_, _) {},
                                            child: member.photoUrl.isEmpty
                                                ? Text(member.name[0], style: const TextStyle(color: Colors.white))
                                                : null,
                                          ),
                                          Positioned(
                                            bottom: 0,
                                            right: 0,
                                            child: Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: AppColors.success,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: AppColors.surface, width: 2),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        member.name.split(' ').first,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: member.isHost ? AppColors.primaryRed.withValues(alpha: 0.2) : AppColors.surfaceLight,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          member.isHost ? 'Host' : 'Guest',
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: member.isHost ? AppColors.primaryRed : AppColors.textMuted,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 16),
                              const Divider(color: AppColors.borderSubtle),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.people_alt_rounded, size: 16, color: AppColors.accentGold),
                                  const SizedBox(width: 6),
                                  Text(
                                    room.capacity == RoomCapacity.unlimited
                                        ? '${room.memberCount} viewers connected'
                                        : '${room.memberCount} of ${room.capacity.maxCount} viewers connected',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Selected Movie Card
                        Text('Selected Presentation', style: theme.textTheme.titleSmall?.copyWith(color: AppColors.textSecondary)),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 90,
                                  height: 55,
                                  child: Image.network(
                                    room.video.thumbnail,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(color: AppColors.surfaceLight),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      room.video.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${room.video.formattedDuration} • ${room.video.sourceType.name.toUpperCase()}',
                                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // In-room Pre-show Chat
                        Text('Pre-show Chat', style: theme.textTheme.titleSmall?.copyWith(color: AppColors.textSecondary)),
                        const SizedBox(height: 8),
                        Container(
                          height: 180,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: chatAsync.when(
                            data: (messages) {
                              if (messages.isEmpty) {
                                return const Center(
                                  child: Text('Say hello before the show begins! 👋', style: TextStyle(color: AppColors.textMuted)),
                                );
                              }
                              return ListView.builder(
                                reverse: true,
                                itemCount: messages.length,
                                itemBuilder: (context, index) {
                                  final msg = messages[messages.length - 1 - index];
                                  final isMe = msg.senderId == currentUser.id;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(
                                      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                                      children: [
                                        if (!isMe)
                                          Text(
                                            '${msg.senderName}: ',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.accentGold),
                                          ),
                                        Flexible(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: isMe ? AppColors.primaryRed : AppColors.surfaceElevated,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(msg.message, style: const TextStyle(fontSize: 13, color: Colors.white)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                            loading: () => const Center(child: CircularProgressIndicator()),
                            error: (_, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _chatInputController,
                                onSubmitted: (_) => _sendChat(),
                                decoration: InputDecoration(
                                  hintText: 'Type a message...',
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: _sendChat,
                              style: IconButton.styleFrom(backgroundColor: AppColors.primaryRed),
                              icon: const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom Action: START button for host, or status for guest
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: AppColors.borderSubtle)),
                  ),
                  child: isHost
                      ? ElevatedButton(
                          onPressed: _startMovie,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: AppColors.primaryRed,
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.play_arrow_rounded, size: 28),
                              SizedBox(width: 8),
                              Text('START CINEMA', style: TextStyle(fontSize: 16, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accentGold),
                              ),
                              SizedBox(width: 12),
                              Text(
                                'Waiting for host to start the movie...',
                                style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.accentGold),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
      ),
    );
  }
}
