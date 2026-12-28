import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import 'waiting_room_screen.dart';

class JoinRoomScreen extends ConsumerStatefulWidget {
  final String? initialLink;

  const JoinRoomScreen({super.key, String? initialLink, String? initialCode})
      : initialLink = initialLink ?? initialCode;

  @override
  ConsumerState<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends ConsumerState<JoinRoomScreen> {
  late final TextEditingController _linkController;
  bool _isJoining = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _linkController = TextEditingController(text: widget.initialLink ?? '');
    if (widget.initialLink != null && widget.initialLink!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleJoin(widget.initialLink!);
      });
    }
  }

  @override
  void dispose() {
    _linkController.dispose();
    super.dispose();
  }

  Future<void> _handleJoin(String input) async {
    final cleanCode = ref.read(cinemaServiceProvider).extractRoomCode(input);
    final target = cleanCode.isNotEmpty ? cleanCode : input.trim();
    if (target.isEmpty) {
      setState(() => _errorMessage = 'Please enter a valid cinema room code or invite link');
      return;
    }

    HapticFeedback.lightImpact();
    setState(() {
      _isJoining = true;
      _errorMessage = null;
    });

    try {
      final service = ref.read(cinemaServiceProvider);
      final room = await service.joinRoom(target);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        CupertinoPageRoute(
          builder: (_) => WaitingRoomScreen(roomId: room.roomId),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  Future<void> _pasteFromClipboard() async {
    HapticFeedback.selectionClick();
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data != null && data.text != null && data.text!.isNotEmpty) {
        _linkController.text = data.text!;
        _handleJoin(data.text!);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final allRoomsAsync = ref.watch(allRoomsProvider);

    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        title: const Text('Join Cinema Party'),
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: const Icon(CupertinoIcons.chevron_back, color: GKColors.primary),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // iOS Inset Group: Invite Code Field
            Container(
              decoration: BoxDecoration(
                color: GKColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: GKColors.borderSubtle, width: 0.5),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.link, color: GKColors.textSecondary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _linkController,
                      style: const TextStyle(fontSize: 15, color: Colors.white),
                      decoration: const InputDecoration(
                        hintText: 'Enter room code or paste link...',
                        hintStyle: TextStyle(fontSize: 14, color: GKColors.textSecondary),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        fillColor: Colors.transparent,
                        filled: false,
                      ),
                      onSubmitted: (val) => _handleJoin(val),
                    ),
                  ),
                  GestureDetector(
                    onTap: _pasteFromClipboard,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: GKColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Paste',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: GKColors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Error Banner
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: GKColors.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GKColors.error.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.exclamationmark_circle_fill, color: GKColors.error, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: GKColors.error, fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Prominent iOS Action Button
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _isJoining ? null : () => _handleJoin(_linkController.text),
                style: ElevatedButton.styleFrom(
                  backgroundColor: GKColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isJoining
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : const Text(
                        'Connect to Screening',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
              ),
            ),
            const SizedBox(height: 32),

            // Live Active Cinema Rooms Section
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
                      'ACTIVE CINEMA PARTIES',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: GKColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.arrow_2_circlepath, color: GKColors.accent, size: 18),
                  tooltip: 'Sync Parties',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    ref.read(cinemaServiceProvider).refreshActiveRooms();
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),

            allRoomsAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24.0),
                  child: CupertinoActivityIndicator(color: GKColors.primary),
                ),
              ),
              error: (err, _) => Text('Error loading rooms: $err', style: const TextStyle(color: GKColors.error)),
              data: (rooms) {
                final openRooms = rooms.where((r) => r.status != RoomStatus.ended).toList();
                if (openRooms.isEmpty) {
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
                          child: const Icon(CupertinoIcons.person_2, size: 28, color: GKColors.textSecondary),
                        ),
                        const SizedBox(height: 12),
                        const Text('No rooms you host', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.white)),
                        const SizedBox(height: 4),
                        const Text(
                          'Create a party above or join with an invite code.',
                          style: TextStyle(color: GKColors.textSecondary, fontSize: 13),
                          textAlign: TextAlign.center,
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
                    itemCount: openRooms.length,
                    separatorBuilder: (_, _) => const Padding(
                      padding: EdgeInsets.only(left: 88),
                      child: Divider(color: GKColors.separator, height: 1),
                    ),
                    itemBuilder: (context, index) {
                      final room = openRooms[index];
                      final isFull = room.isFull;

                      return InkWell(
                        onTap: () => _handleJoin(room.roomId),
                        borderRadius: BorderRadius.vertical(
                          top: index == 0 ? const Radius.circular(16) : Radius.zero,
                          bottom: index == openRooms.length - 1 ? const Radius.circular(16) : Radius.zero,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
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
                                      'Host: ${room.hostName} • ${room.memberCount} watching',
                                      style: const TextStyle(fontSize: 12, color: GKColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
