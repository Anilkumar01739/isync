import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class YouTubeVideoItem {
  final String id;
  final String title;
  final String channelName;
  final String thumbnailUrl;
  final Duration duration;
  final int viewCount;
  final bool isLive;

  const YouTubeVideoItem({
    required this.id,
    required this.title,
    required this.channelName,
    required this.thumbnailUrl,
    required this.duration,
    required this.viewCount,
    this.isLive = false,
  });

  String get watchUrl => 'https://www.youtube.com/watch?v=$id';

  String get formattedDuration {
    if (isLive) return 'LIVE';
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedViews {
    if (viewCount <= 0) return '';
    if (viewCount >= 1000000000) {
      return '${(viewCount / 1000000000).toStringAsFixed(1)}B views';
    }
    if (viewCount >= 1000000) {
      return '${(viewCount / 1000000).toStringAsFixed(1)}M views';
    }
    if (viewCount >= 1000) {
      return '${(viewCount / 1000).toStringAsFixed(1)}K views';
    }
    return '$viewCount views';
  }

  factory YouTubeVideoItem.fromVideo(Video v) {
    final thumb = v.thumbnails.highResUrl.isNotEmpty
        ? v.thumbnails.highResUrl
        : v.thumbnails.mediumResUrl.isNotEmpty
            ? v.thumbnails.mediumResUrl
            : 'https://img.youtube.com/vi/${v.id.value}/hqdefault.jpg';

    return YouTubeVideoItem(
      id: v.id.value,
      title: v.title,
      channelName: v.author,
      thumbnailUrl: thumb,
      duration: v.duration ?? Duration.zero,
      viewCount: v.engagement.viewCount,
      isLive: v.isLive,
    );
  }
}

class YouTubeSearchService {
  static const List<String> categories = [
    'Trending',
    'Music',
    'Movies',
    'Gaming',
    'Comedy',
    'Tech',
    'Sports',
  ];

  static const Map<String, String> _categoryQueries = {
    'Trending': 'trending india latest video 2026',
    'Music': 'latest hindi punjabi hit songs official video',
    'Movies': 'latest movie trailer official 4k hindi',
    'Gaming': 'trending gaming highlights live india',
    'Comedy': 'stand up comedy best moments india',
    'Tech': 'latest tech review unboxing india',
    'Sports': 'cricket football highlights best moments',
  };

  /// Search YouTube videos by keyword.
  static Future<List<YouTubeVideoItem>> search(String query, {int limit = 20}) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final yt = YoutubeExplode();
    try {
      final results = await yt.search.search(cleanQuery).timeout(
            const Duration(seconds: 15),
          );
      return results
          .take(limit)
          .map(YouTubeVideoItem.fromVideo)
          .toList(growable: false);
    } finally {
      yt.close();
    }
  }

  /// Fetch curated feed for a category tab.
  static Future<List<YouTubeVideoItem>> getCategoryFeed(String category) async {
    final query = _categoryQueries[category] ?? category;
    return search(query, limit: 20);
  }

  /// Fetch related videos for a currently playing YouTube video ID.
  static Future<List<YouTubeVideoItem>> getRelatedVideos(String videoId, {int limit = 12}) async {
    final yt = YoutubeExplode();
    try {
      final video = await yt.videos.get(videoId).timeout(
            const Duration(seconds: 12),
          );
      final related = await yt.videos.getRelatedVideos(video);
      if (related == null) return [];
      return related
          .take(limit)
          .map(YouTubeVideoItem.fromVideo)
          .toList(growable: false);
    } finally {
      yt.close();
    }
  }
}
