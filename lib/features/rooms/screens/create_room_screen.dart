import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    HapticFeedback.lightImpact();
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
        CupertinoPageRoute(builder: (_) => RoomCreatedScreen(room: room)),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create room: $e'), backgroundColor: GKColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        title: const Text('New Screening'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_back, color: GKColors.primary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Selected Video Preview Card (iOS Style)
            Container(
              decoration: BoxDecoration(
                color: GKColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: GKColors.borderSubtle, width: 0.5),
              ),
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 80,
                      height: 56,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (widget.selectedVideo.thumbnail.isNotEmpty)
                            Image.network(
                              widget.selectedVideo.thumbnail,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(color: GKColors.surfaceElevated),
                            )
                          else
                            Container(
                              color: const Color(0xFF0F9D58).withValues(alpha: 0.2),
                              child: const Center(
                                child: Icon(CupertinoIcons.cloud_fill, color: Color(0xFF34A853), size: 24),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.selectedVideo.title,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.selectedVideo.formattedDuration} • ${widget.selectedVideo.formattedSize}',
                          style: const TextStyle(fontSize: 12, color: GKColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Section 1: Room Title
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'SCREENING TITLE',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: GKColors.textSecondary,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: GKColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: GKColors.borderSubtle, width: 0.5),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: TextField(
                controller: _roomNameController,
                style: const TextStyle(fontSize: 15, color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Cinema Room Name',
                  hintStyle: const TextStyle(fontSize: 14, color: GKColors.textSecondary),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  fillColor: Colors.transparent,
                  filled: false,
                  suffixIcon: _roomNameController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(CupertinoIcons.clear_circled_solid, color: GKColors.textSecondary, size: 18),
                          onPressed: () => setState(() => _roomNameController.clear()),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 24),

            // Section 2: Viewer Capacity
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'VIEWER CAPACITY',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: GKColors.textSecondary,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: GKColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: GKColors.borderSubtle, width: 0.5),
              ),
              child: Column(
                children: [
                  _buildCapacityRow(
                    capacity: RoomCapacity.two,
                    title: '2 Viewers',
                    subtitle: 'Private Couple Screening',
                    icon: CupertinoIcons.heart_fill,
                    isFirst: true,
                  ),
                  const Divider(color: GKColors.separator, height: 1, indent: 56),
                  _buildCapacityRow(
                    capacity: RoomCapacity.three,
                    title: '3 Viewers',
                    subtitle: 'Trio Watch Party',
                    icon: CupertinoIcons.person_3_fill,
                  ),
                  const Divider(color: GKColors.separator, height: 1, indent: 56),
                  _buildCapacityRow(
                    capacity: RoomCapacity.five,
                    title: '5 Viewers',
                    subtitle: 'Friends Squad',
                    icon: CupertinoIcons.person_2_alt,
                  ),
                  const Divider(color: GKColors.separator, height: 1, indent: 56),
                  _buildCapacityRow(
                    capacity: RoomCapacity.unlimited,
                    title: 'Unlimited',
                    subtitle: 'Open Screening Party',
                    icon: CupertinoIcons.infinite,
                    isLast: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Submit Button
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: _isCreating ? null : _handleCreateRoom,
                style: ElevatedButton.styleFrom(
                  backgroundColor: GKColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isCreating
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : const Text(
                        'Create Cinema Room',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildCapacityRow({
    required RoomCapacity capacity,
    required String title,
    required String subtitle,
    required IconData icon,
    bool isFirst = false,
    bool isLast = false,
  }) {
    final isSelected = _selectedCapacity == capacity;

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedCapacity = capacity);
      },
      borderRadius: BorderRadius.vertical(
        top: isFirst ? const Radius.circular(16) : Radius.zero,
        bottom: isLast ? const Radius.circular(16) : Radius.zero,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSelected ? GKColors.primary.withValues(alpha: 0.15) : GKColors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                color: isSelected ? GKColors.primary : GKColors.textSecondary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : GKColors.textSecondary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: GKColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(CupertinoIcons.checkmark_alt_circle_fill, color: GKColors.primary, size: 22)
            else
              const Icon(CupertinoIcons.circle, color: GKColors.textSecondary, size: 20),
          ],
        ),
      ),
    );
  }
}
