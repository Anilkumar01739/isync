import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../../core/services/youtube_search_service.dart';
import '../../rooms/screens/room_created_screen.dart';

class YouTubePartyScreen extends ConsumerStatefulWidget {
  /// When true, shows the full YouTube browser to pick/switch a video.
  /// If [onVideoSelected] is provided, it is called directly (embedded mode).
  /// Otherwise, tapping a video pops and returns the selected [YouTubeVideoItem].
  final bool isPicker;

  /// Optional callback used when embedded inside [TheaterScreen] for a room
  /// that hasn't selected a YouTube video yet.
  final ValueChanged<YouTubeVideoItem>? onVideoSelected;

  /// Optional invite link shown as a quick Copy Link button when embedded.
  final String? inviteLink;

  /// Optional back action override when embedded inside [TheaterScreen].
  final VoidCallback? onBack;

  const YouTubePartyScreen({
    super.key,
    this.isPicker = false,
    this.onVideoSelected,
    this.inviteLink,
    this.onBack,
  });

  @override
  ConsumerState<YouTubePartyScreen> createState() => _YouTubePartyScreenState();
}

class _YouTubePartyScreenState extends ConsumerState<YouTubePartyScreen> {
  static const Color _youtubeRed = Color(0xFFFF0000);

  // Room-first creation state (when isPicker == false)
  final _roomNameController = TextEditingController();
  RoomCapacity _selectedCapacity = RoomCapacity.unlimited;
  bool _isCreatingRoom = false;

  // YouTube browser state (when isPicker == true)
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _selectedCategory = YouTubeSearchService.categories.first;
  String _activeQuery = '';
  List<YouTubeVideoItem> _videos = [];
  bool _isLoading = true;
  String? _errorMessage;
  int _requestToken = 0;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    if (widget.isPicker) {
      _loadCategory(_selectedCategory);
    } else {
      final user = ref.read(cinemaServiceProvider).currentUser;
      _roomNameController.text = user.name.isNotEmpty
          ? "${user.name}'s YouTube Room"
          : 'YouTube Watch Room';
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _roomNameController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _createRoomAndOpenYouTube() async {
    if (_isCreatingRoom) return;
    setState(() => _isCreatingRoom = true);
    HapticFeedback.lightImpact();

    try {
      final service = ref.read(cinemaServiceProvider);
      final user = service.currentUser;
      final roomName = _roomNameController.text.trim().isNotEmpty
          ? _roomNameController.text.trim()
          : 'YouTube Watch Room';

      final placeholderVideo = VideoItem(
        id: 'vid_yt_${const Uuid().v4().substring(0, 8)}',
        ownerId: user.id,
        title: roomName,
        thumbnail: '',
        duration: Duration.zero,
        sourceType: VideoSourceType.youtube,
        videoUrl: '',
        storagePath: null,
        fileSizeBytes: 0,
        channelName: 'YouTube',
        createdAt: DateTime.now(),
      );

      final room = await service.createRoom(
        roomName: roomName,
        video: placeholderVideo,
        capacity: _selectedCapacity,
      );

      if (!mounted) return;
      HapticFeedback.heavyImpact();
      Navigator.of(context).pushReplacement(
        CupertinoPageRoute(builder: (_) => RoomCreatedScreen(room: room)),
      );
    } catch (e) {
      debugPrint('Failed to create YouTube room: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to create room: $e'),
            backgroundColor: GKColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCreatingRoom = false);
    }
  }

  void _onSearchTextChanged(String value) {
    setState(() {});
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _searchDebounce = Timer(const Duration(milliseconds: 300), () {
        if (mounted) _loadCategory(_selectedCategory);
      });
      return;
    }
    if (trimmed.length < 2) return;
    _searchDebounce = Timer(const Duration(milliseconds: 550), () {
      if (mounted) _performSearch(trimmed, unfocus: false);
    });
  }

  Future<void> _loadCategory(String category) async {
    final token = ++_requestToken;
    setState(() {
      _selectedCategory = category;
      _activeQuery = '';
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await YouTubeSearchService.getCategoryFeed(category);
      if (!mounted || token != _requestToken) return;
      setState(() {
        _videos = results;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('YouTube category load failed ($category): $e');
      if (!mounted || token != _requestToken) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Could not load YouTube videos. Check your internet and try again.';
      });
    }
  }

  Future<void> _performSearch(String rawQuery, {bool unfocus = true}) async {
    _searchDebounce?.cancel();
    final query = rawQuery.trim();
    if (query.isEmpty) {
      _loadCategory(_selectedCategory);
      return;
    }

    if (unfocus) _searchFocusNode.unfocus();
    final token = ++_requestToken;
    setState(() {
      _activeQuery = query;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await YouTubeSearchService.search(query);
      if (!mounted || token != _requestToken) return;
      setState(() {
        _videos = results;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('YouTube search failed ($query): $e');
      if (!mounted || token != _requestToken) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Search failed. Please try again.';
      });
    }
  }

  void _onVideoTapped(YouTubeVideoItem video) {
    HapticFeedback.selectionClick();
    if (widget.onVideoSelected != null) {
      widget.onVideoSelected!(video);
      return;
    }
    Navigator.of(context).pop(video);
  }

  Widget _buildDurationBadge(YouTubeVideoItem video) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: video.isLive
            ? _youtubeRed
            : Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        video.formattedDuration,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPicker) {
      return _buildCreateRoomView();
    }
    return _buildYouTubeBrowserView();
  }

  Widget _buildCreateRoomView() {
    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        backgroundColor: GKColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            CupertinoIcons.chevron_back,
            color: GKColors.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: _youtubeRed,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                CupertinoIcons.play_fill,
                color: Colors.white,
                size: 13,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'Create YouTube Room',
              style: TextStyle(
                color: GKColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero Banner
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _youtubeRed.withValues(alpha: 0.22),
                      GKColors.surface,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _youtubeRed.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: _youtubeRed.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        CupertinoIcons.play_rectangle_fill,
                        color: _youtubeRed,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'YouTube Watch Room',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: GKColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Room Name Input
              const Text(
                'ROOM NAME',
                style: TextStyle(
                  color: GKColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _roomNameController,
                style: const TextStyle(
                  color: GKColors.textPrimary,
                  fontSize: 15,
                ),
                decoration: InputDecoration(
                  hintText: 'Enter room name...',
                  hintStyle: const TextStyle(color: GKColors.textSecondary),
                  filled: true,
                  fillColor: GKColors.surface,
                  prefixIcon: const Icon(
                    CupertinoIcons.sparkles,
                    color: _youtubeRed,
                    size: 20,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: GKColors.borderSubtle),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: GKColors.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: _youtubeRed,
                      width: 1.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Room Capacity
              const Text(
                'ROOM SIZE',
                style: TextStyle(
                  color: GKColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: RoomCapacity.values.map((cap) {
                  final isSelected = _selectedCapacity == cap;
                  return ChoiceChip(
                    label: Text(cap.label),
                    selected: isSelected,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedCapacity = cap);
                    },
                    selectedColor: _youtubeRed.withValues(alpha: 0.2),
                    backgroundColor: GKColors.surface,
                    side: BorderSide(
                      color: isSelected ? _youtubeRed : GKColors.borderSubtle,
                    ),
                    labelStyle: TextStyle(
                      color: isSelected ? _youtubeRed : GKColors.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 30),

              // Primary CTA
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _youtubeRed,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  onPressed: _isCreatingRoom ? null : _createRoomAndOpenYouTube,
                  icon: _isCreatingRoom
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          CupertinoIcons.play_rectangle_fill,
                          size: 20,
                        ),
                  label: Text(
                    _isCreatingRoom
                        ? 'Creating Room...'
                        : 'Create Room & Open YouTube',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildYouTubeBrowserView() {
    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        backgroundColor: GKColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            CupertinoIcons.chevron_back,
            color: GKColors.textPrimary,
          ),
          onPressed: widget.onBack ?? () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: _youtubeRed,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                CupertinoIcons.play_fill,
                color: Colors.white,
                size: 13,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'YouTube',
              style: TextStyle(
                color: GKColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            if (widget.inviteLink != null && widget.inviteLink!.isNotEmpty) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: widget.inviteLink!));
                  HapticFeedback.lightImpact();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Invite link copied!'),
                      duration: Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: GKColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: GKColors.borderSubtle),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.link,
                        color: GKColors.primary,
                        size: 13,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Copy Link',
                        style: TextStyle(
                          color: GKColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: GKColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: GKColors.borderSubtle, width: 0.8),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(
                    CupertinoIcons.search,
                    color: GKColors.textSecondary,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(
                        color: GKColors.textPrimary,
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Search YouTube videos, songs, movies...',
                        hintStyle: TextStyle(
                          color: GKColors.textSecondary,
                          fontSize: 13.5,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onSubmitted: (q) => _performSearch(q, unfocus: true),
                      onChanged: _onSearchTextChanged,
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(
                        CupertinoIcons.xmark_circle_fill,
                        color: GKColors.textSecondary,
                        size: 18,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        _loadCategory(_selectedCategory);
                      },
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: _youtubeRed.withValues(alpha: 0.16),
                        foregroundColor: _youtubeRed,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _performSearch(_searchController.text),
                      child: const Text(
                        'Go',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Category Chips
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: YouTubeSearchService.categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = YouTubeSearchService.categories[index];
                final isSelected =
                    _activeQuery.isEmpty && _selectedCategory == category;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _searchController.clear();
                    _loadCategory(category);
                  },
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white : GKColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected
                            ? Colors.white
                            : GKColors.borderSubtle,
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        color: isSelected ? Colors.black : GKColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          if (_activeQuery.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  const Icon(
                    CupertinoIcons.search,
                    size: 13,
                    color: GKColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Results for "$_activeQuery"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GKColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Feed List
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: _youtubeRed,
                      strokeWidth: 2.5,
                    ),
                  )
                : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            CupertinoIcons.wifi_exclamationmark,
                            color: GKColors.textSecondary,
                            size: 42,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: GKColors.textSecondary,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _youtubeRed,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => _activeQuery.isNotEmpty
                                ? _performSearch(_activeQuery)
                                : _loadCategory(_selectedCategory),
                            icon: const Icon(CupertinoIcons.refresh, size: 16),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _videos.isEmpty
                ? const Center(
                    child: Text(
                      'No videos found. Try another search.',
                      style: TextStyle(
                        color: GKColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    color: _youtubeRed,
                    backgroundColor: GKColors.surface,
                    onRefresh: () => _activeQuery.isNotEmpty
                        ? _performSearch(_activeQuery)
                        : _loadCategory(_selectedCategory),
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      itemCount: _videos.length,
                      itemBuilder: (context, index) =>
                          _buildVideoCard(_videos[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoCard(YouTubeVideoItem video) {
    return GestureDetector(
      onTap: () => _onVideoTapped(video),
      child: Container(
        margin: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(
          color: GKColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GKColors.borderSubtle, width: 0.6),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    video.thumbnailUrl,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return Container(color: GKColors.surfaceElevated);
                    },
                    errorBuilder: (_, _, _) => Container(
                      color: GKColors.surfaceElevated,
                      child: const Center(
                        child: Icon(
                          CupertinoIcons.play_rectangle_fill,
                          color: _youtubeRed,
                          size: 38,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: _buildDurationBadge(video),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _youtubeRed.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      CupertinoIcons.play_fill,
                      color: _youtubeRed,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          video.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: GKColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            video.channelName,
                            if (video.formattedViews.isNotEmpty)
                              video.formattedViews,
                          ].join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: GKColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _youtubeRed.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Play',
                      style: TextStyle(
                        color: _youtubeRed,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
