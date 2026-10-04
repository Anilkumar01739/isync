import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../rooms/screens/create_room_screen.dart';

class YouTubeExploreScreen extends ConsumerStatefulWidget {
  const YouTubeExploreScreen({super.key});

  @override
  ConsumerState<YouTubeExploreScreen> createState() => _YouTubeExploreScreenState();
}

class _YouTubeExploreScreenState extends ConsumerState<YouTubeExploreScreen> {
  final _searchController = TextEditingController();
  final _directUrlController = TextEditingController();
  final List<String> _categories = ['All', 'Movies', 'Music', 'Trailers'];

  @override
  void dispose() {
    _searchController.dispose();
    _directUrlController.dispose();
    super.dispose();
  }

  void _onCategorySelected(String category) {
    ref.read(youtubeFilterProvider.notifier).updateState(
          (state) => state.copyWith(category: category),
        );
  }

  void _onSearchChanged(String query) {
    ref.read(youtubeFilterProvider.notifier).updateState(
          (state) => state.copyWith(searchQuery: query),
        );
  }

  String? _extractYouTubeId(String url) {
    final clean = url.trim();
    if (clean.length == 11 && !clean.contains('/')) return clean;
    final regExp = RegExp(
      r'(?:youtu\.be\/|youtube\.com\/(?:embed\/|v\/|watch\?v=|watch\?.+&v=))([\w-]{11})',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(clean);
    return match?.group(1);
  }

  void _handleCustomUrl() {
    final videoId = _extractYouTubeId(_directUrlController.text);
    if (videoId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid YouTube URL or Video ID'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final customVideo = VideoItem(
      id: 'yt_$videoId',
      ownerId: 'youtube_user',
      title: 'YouTube Stream ($videoId)',
      thumbnail: 'https://img.youtube.com/vi/$videoId/hqdefault.jpg',
      duration: const Duration(minutes: 5, seconds: 0),
      sourceType: VideoSourceType.youtube,
      youtubeVideoId: videoId,
      channelName: 'YouTube Official',
      createdAt: DateTime.now(),
    );

    _directUrlController.clear();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateRoomScreen(selectedVideo: customVideo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filterState = ref.watch(youtubeFilterProvider);
    final videos = ref.watch(youtubeVideosProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.play_circle_fill_rounded, color: AppColors.primaryRed, size: 28),
            SizedBox(width: 8),
            Text('YouTube Cinema'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Search & Paste Box
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search YouTube...',
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: AppColors.textMuted),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
          ),

          // Direct Link Option
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _directUrlController,
                    decoration: InputDecoration(
                      hintText: 'Or paste YouTube link / ID...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.borderSubtle),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onPressed: _handleCustomUrl,
                  child: const Text('Add'),
                ),
              ],
            ),
          ),

          // Categories Filter Tabs (PRD Section 8)
          SizedBox(
            height: 48,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final isSelected = filterState.category == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  onSelected: (_) => _onCategorySelected(cat),
                  selectedColor: AppColors.primaryRed,
                  backgroundColor: AppColors.surfaceElevated,
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : AppColors.textSecondary,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  side: BorderSide(
                    color: isSelected ? AppColors.primaryRed : AppColors.borderSubtle,
                  ),
                );
              },
            ),
          ),

          // Videos List
          Expanded(
            child: videos.isEmpty
                ? Center(
                    child: Text(
                      'No YouTube videos found matching "${filterState.searchQuery}"',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: videos.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      final video = videos[index];
                      return Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                  child: AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: Image.network(
                                      video.thumbnail,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        color: AppColors.surfaceLight,
                                        child: const Icon(Icons.movie, size: 48, color: AppColors.textMuted),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 8,
                                  right: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.8),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      video.formattedDuration,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 8,
                                  left: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF0000).withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 14),
                                        const SizedBox(width: 4),
                                        Text(
                                          'YOUTUBE',
                                          style: theme.textTheme.labelSmall?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    video.title,
                                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    video.channelName,
                                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                                  ),
                                  const SizedBox(height: 14),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => CreateRoomScreen(selectedVideo: video),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.meeting_room_rounded, size: 18),
                                      label: const Text('Create Cinema Room'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
