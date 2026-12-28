import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../../core/widgets/user_avatar.dart';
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
    HapticFeedback.heavyImpact();
    final service = ref.read(cinemaServiceProvider);
    await service.startMovie(widget.roomId);
  }

  void _leaveRoom() async {
    HapticFeedback.lightImpact();
    final service = ref.read(cinemaServiceProvider);
    await service.leaveRoom(widget.roomId);
    if (mounted) Navigator.of(context).pop();
  }

  void _confirmDeleteRoom() {
    HapticFeedback.lightImpact();
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Live Screening?'),
        content: const Text(
          'Are you sure you want to end and delete this screening room? All viewers on all devices will be disconnected.',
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
              await ref.read(cinemaServiceProvider).deleteRoom(widget.roomId);
              if (mounted) Navigator.of(context).pop();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _sendChat() {
    final text = _chatInputController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.selectionClick();
    ref.read(cinemaServiceProvider).sendChatMessage(widget.roomId, text);
    _chatInputController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final roomAsync = ref.watch(singleRoomProvider(widget.roomId));
    final chatAsync = ref.watch(roomChatProvider(widget.roomId));
    final currentUser = ref.watch(cinemaServiceProvider).currentUser;

    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        title: const Text('Screening Room'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.xmark_circle_fill, color: GKColors.textSecondary, size: 24),
          onPressed: _leaveRoom,
        ),
        actions: [
          IconButton(
            tooltip: 'Share Invite',
            icon: const Icon(CupertinoIcons.share, color: GKColors.accent, size: 20),
            onPressed: () {
              final room = roomAsync.value;
              if (room != null) {
                SharePlus.instance.share(
                  ShareParams(
                    text: room.shareInvitationText,
                    subject: 'iSync Room Invite: ${room.roomName}',
                  ),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'Delete Screening',
            icon: const Icon(CupertinoIcons.trash, color: GKColors.error, size: 20),
            onPressed: _confirmDeleteRoom,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: roomAsync.when(
        data: (room) {
          if (room == null || room.status == RoomStatus.ended) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(CupertinoIcons.exclamationmark_circle, size: 48, color: GKColors.error),
                    const SizedBox(height: 16),
                    const Text('This screening room has ended.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: GKColors.surfaceElevated,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Back to Home', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          // Auto navigate to theater when movie starts
          if (room.status == RoomStatus.playing && !_navigatedToTheater) {
            _navigatedToTheater = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  CupertinoPageRoute(builder: (_) => TheaterScreen(roomId: room.roomId)),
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
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Movie Presentation Hero Card (iOS Style)
                        Container(
                          decoration: BoxDecoration(
                            color: GKColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                                child: SizedBox(
                                  height: 120,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.network(
                                        room.video.thumbnail,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(color: GKColors.surfaceElevated),
                                      ),
                                      Container(
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [Colors.transparent, Color(0xCC1C1C1E)],
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        bottom: 12,
                                        left: 14,
                                        right: 14,
                                        child: Text(
                                          room.roomName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                            letterSpacing: -0.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        Clipboard.setData(ClipboardData(text: room.inviteLink));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Room code copied: ${room.roomId}'),
                                            behavior: SnackBarBehavior.floating,
                                            backgroundColor: GKColors.surfaceElevated,
                                          ),
                                        );
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: GKColors.surfaceElevated,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(CupertinoIcons.link, size: 13, color: GKColors.accent),
                                            const SizedBox(width: 6),
                                            Text(
                                              room.roomId,
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 1),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: GKColors.surfaceElevated,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        room.capacity == RoomCapacity.unlimited
                                            ? 'Capacity: Unlimited'
                                            : '${room.memberCount}/${room.capacity.maxCount} Viewers',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GKColors.accentGold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Section 1: Audience in Waiting Room
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'VIEWERS CONNECTED (${room.memberCount})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: GKColors.textSecondary,
                                ),
                              ),
                              if (isHost && !room.isFull)
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    ref.read(cinemaServiceProvider).addCloudBotParticipants(room.roomId, count: 2);
                                  },
                                  child: const Text(
                                    '+ Add Bots',
                                    style: TextStyle(fontSize: 12, color: GKColors.accent, fontWeight: FontWeight.w600),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        Container(
                          decoration: BoxDecoration(
                            color: GKColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: room.members.length,
                            separatorBuilder: (_, _) => const Padding(
                              padding: EdgeInsets.only(left: 64),
                              child: Divider(color: GKColors.separator, height: 1),
                            ),
                            itemBuilder: (context, idx) {
                              final member = room.members[idx];
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    UserAvatar(name: member.name, photoUrl: member.photoUrl, radius: 18),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        member.name,
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: member.isHost ? GKColors.primary.withValues(alpha: 0.15) : GKColors.surfaceElevated,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        member.isHost ? 'Host' : 'Viewer',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: member.isHost ? GKColors.primary : GKColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Section 2: In-Room Pre-Show Chat
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'PRE-SHOW CHAT',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: GKColors.textSecondary,
                            ),
                          ),
                        ),

                        Container(
                          height: 180,
                          decoration: BoxDecoration(
                            color: GKColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                          ),
                          child: chatAsync.when(
                            data: (messages) {
                              if (messages.isEmpty) {
                                return const Center(
                                  child: Text('Say hello before screening begins 👋', style: TextStyle(color: GKColors.textSecondary, fontSize: 13)),
                                );
                              }
                              return ListView.builder(
                                reverse: true,
                                padding: const EdgeInsets.all(12),
                                itemCount: messages.length,
                                itemBuilder: (context, index) {
                                  final msg = messages[messages.length - 1 - index];
                                  final isMe = msg.senderId == currentUser.id;

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 3),
                                    child: Row(
                                      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                                      children: [
                                        if (!isMe) ...[
                                          Text('${msg.senderName}: ', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: GKColors.accentGold)),
                                        ],
                                        Flexible(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: isMe ? GKColors.primary : GKColors.surfaceElevated,
                                              borderRadius: BorderRadius.circular(14),
                                            ),
                                            child: Text(
                                              msg.message,
                                              style: const TextStyle(fontSize: 13, color: Colors.white),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                            loading: () => const Center(child: CupertinoActivityIndicator()),
                            error: (_, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Chat Input Bar (iOS Capsule)
                        Container(
                          decoration: BoxDecoration(
                            color: GKColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _chatInputController,
                                  style: const TextStyle(fontSize: 14, color: Colors.white),
                                  decoration: const InputDecoration(
                                    hintText: 'iMessage party chat...',
                                    hintStyle: TextStyle(fontSize: 13, color: GKColors.textSecondary),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                    fillColor: Colors.transparent,
                                    filled: false,
                                  ),
                                  onSubmitted: (_) => _sendChat(),
                                ),
                              ),
                              GestureDetector(
                                onTap: _sendChat,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: GKColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(CupertinoIcons.arrow_up, size: 14, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // Bottom Action Bar: Host "Start Cinema" or Viewer "Waiting"
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: const BoxDecoration(
                    color: GKColors.surface,
                    border: Border(top: BorderSide(color: Color(0x33545458), width: 0.5)),
                  ),
                  child: isHost
                      ? SizedBox(
                          height: 50,
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: GKColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _startMovie,
                            icon: const Icon(CupertinoIcons.play_arrow_solid, size: 18),
                            label: const Text(
                              'Start Movie Screening',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                            ),
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: GKColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CupertinoActivityIndicator(color: GKColors.accentGold),
                              SizedBox(width: 10),
                              Text(
                                'Waiting for host to start screening...',
                                style: TextStyle(fontWeight: FontWeight.w600, color: GKColors.accentGold, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CupertinoActivityIndicator(color: GKColors.primary)),
        error: (err, _) => Center(child: Text('Error: $err', style: const TextStyle(color: GKColors.error))),
      ),
    );
  }
}
