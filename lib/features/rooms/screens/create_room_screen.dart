import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import 'room_created_screen.dart';

class CreateRoomScreen extends ConsumerStatefulWidget {
  final VideoItem selectedVideo;

  const CreateRoomScreen({super.key, required this.selectedVideo});

  @override
  ConsumerState<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends ConsumerState<CreateRoomScreen> {
  final _roomNameController = TextEditingController();
  RoomCapacity _selectedCapacity = RoomCapacity.three;
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _roomNameController.text = '${widget.selectedVideo.title.split('-').first.trim()} Watch Party';
  }

  @override
  void dispose() {
    _roomNameController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateRoom() async {
    setState(() => _isCreating = true);
    try {
      final service = ref.read(cinemaServiceProvider);
      final room = await service.createRoom(
        roomName: _roomNameController.text,
        video: widget.selectedVideo,
        capacity: _selectedCapacity,
      );

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => RoomCreatedScreen(room: room)),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create room: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  Widget _buildCapacityOption(RoomCapacity capacity, String subtitle, IconData icon) {
    final isSelected = _selectedCapacity == capacity;

    return InkWell(
      onTap: () => setState(() => _selectedCapacity = capacity),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surfaceElevated : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryRed : AppColors.borderSubtle,
            width: isSelected ? 1.8 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primaryRed.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primaryRed.withValues(alpha: 0.15) : AppColors.surfaceLight,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: isSelected ? AppColors.primaryRed : AppColors.textSecondary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    capacity.label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isSelected ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle_rounded, color: AppColors.primaryRed, size: 22),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Cinema Room'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Selected Video Summary Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 110,
                      height: 65,
                      child: Image.network(
                        widget.selectedVideo.thumbnail,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: AppColors.surfaceLight,
                          child: const Icon(Icons.movie, color: AppColors.textMuted),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: widget.selectedVideo.sourceType == VideoSourceType.youtube
                                ? const Color(0xFFFF0000).withValues(alpha: 0.2)
                                : AppColors.primaryRed.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            widget.selectedVideo.sourceType == VideoSourceType.youtube ? 'YOUTUBE' : 'UPLOADED VIDEO',
                            style: const TextStyle(
                              color: AppColors.primaryRed,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.selectedVideo.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Room Name Input
            Text('Room Name', style: theme.textTheme.titleSmall?.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _roomNameController,
              decoration: const InputDecoration(
                hintText: 'e.g. Movie Night, Sci-Fi Friday',
                prefixIcon: Icon(Icons.meeting_room_outlined, color: AppColors.textMuted),
              ),
            ),
            const SizedBox(height: 24),

            // Maximum People Selector (PRD Section 9 & 20)
            Row(
              children: [
                Text('Maximum People', style: theme.textTheme.titleSmall?.copyWith(color: AppColors.textSecondary)),
                const SizedBox(width: 6),
                const Tooltip(
                  message: 'Enforces room capacity limit strictly during join',
                  child: Icon(Icons.info_outline, size: 16, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildCapacityOption(
              RoomCapacity.two,
              'Intimate watch party (2 viewers max)',
              Icons.people_outline_rounded,
            ),
            const SizedBox(height: 10),
            _buildCapacityOption(
              RoomCapacity.three,
              'Small private group (3 viewers max)',
              Icons.group_outlined,
            ),
            const SizedBox(height: 10),
            _buildCapacityOption(
              RoomCapacity.unlimited,
              'Open watch room (No participant limit)',
              Icons.groups_rounded,
            ),
            const SizedBox(height: 24),

            // Privacy Setting
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_rounded, color: AppColors.accentGold, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Private Cinema Room', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        Text('Only users with the room code can join', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('Private', style: TextStyle(color: AppColors.accentGold, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Create Room CTA
            ElevatedButton(
              onPressed: _isCreating ? null : _handleCreateRoom,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isCreating
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('CREATE CINEMA ROOM', style: TextStyle(letterSpacing: 1)),
            ),
          ],
        ),
      ),
    );
  }
}
