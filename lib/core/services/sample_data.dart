import '../models/models.dart';

class SampleData {
  // Reliable sample open-source stream videos for immediate testing
  static final List<VideoItem> initialUploadedVideos = [
    VideoItem(
      id: 'video_bbb_1',
      ownerId: 'user_gk_creator',
      title: 'Big Buck Bunny (Cinema Remaster 4K)',
      thumbnail: 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800&auto=format&fit=crop&q=80',
      duration: const Duration(minutes: 9, seconds: 56),
      sourceType: VideoSourceType.upload,
      videoUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
      channelName: 'Blender Open Movie',
      fileSizeBytes: 158000000,
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    VideoItem(
      id: 'video_tos_2',
      ownerId: 'user_gk_creator',
      title: 'Tears of Steel (Sci-Fi Theater Cut)',
      thumbnail: 'https://images.unsplash.com/photo-1485846234645-a62644f84728?w=800&auto=format&fit=crop&q=80',
      duration: const Duration(minutes: 12, seconds: 14),
      sourceType: VideoSourceType.upload,
      videoUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
      channelName: 'Mango Open Sci-Fi',
      fileSizeBytes: 210000000,
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    VideoItem(
      id: 'video_sintel_3',
      ownerId: 'user_gk_creator',
      title: 'Sintel - The Dragon Quest',
      thumbnail: 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=800&auto=format&fit=crop&q=80',
      duration: const Duration(minutes: 15, seconds: 22),
      sourceType: VideoSourceType.upload,
      videoUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
      channelName: 'Durian Studios',
      fileSizeBytes: 245000000,
      createdAt: DateTime.now().subtract(const Duration(hours: 14)),
    ),
    VideoItem(
      id: 'video_elephants_4',
      ownerId: 'user_gk_creator',
      title: 'Elephants Dream (Classic Cut)',
      thumbnail: 'https://images.unsplash.com/photo-1574375927938-d5a98e8ffe85?w=800&auto=format&fit=crop&q=80',
      duration: const Duration(minutes: 10, seconds: 53),
      sourceType: VideoSourceType.upload,
      videoUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
      channelName: 'Orange Animation',
      fileSizeBytes: 180000000,
      createdAt: DateTime.now().subtract(const Duration(hours: 4)),
    ),
  ];

  // Curated YouTube trailers and streams for official YouTube playback
  static final List<VideoItem> curatedYouTubeVideos = [
    VideoItem(
      id: 'yt_interstellar_1',
      ownerId: 'official_wb',
      title: 'Interstellar - Official 10th Anniversary Trailer',
      thumbnail: 'https://img.youtube.com/vi/zSWdZVtXT7E/hqdefault.jpg',
      duration: const Duration(minutes: 2, seconds: 32),
      sourceType: VideoSourceType.youtube,
      youtubeVideoId: 'zSWdZVtXT7E',
      channelName: 'Warner Bros. Pictures',
      createdAt: DateTime.now(),
    ),
    VideoItem(
      id: 'yt_dune2_2',
      ownerId: 'official_wb',
      title: 'Dune: Part Two - Official Movie Trailer 3',
      thumbnail: 'https://img.youtube.com/vi/Way9Dexny3w/hqdefault.jpg',
      duration: const Duration(minutes: 2, seconds: 54),
      sourceType: VideoSourceType.youtube,
      youtubeVideoId: 'Way9Dexny3w',
      channelName: 'Warner Bros. Pictures',
      createdAt: DateTime.now(),
    ),
    VideoItem(
      id: 'yt_oppenheimer_3',
      ownerId: 'official_universal',
      title: 'Oppenheimer - New Official Extended Cinema Trailer',
      thumbnail: 'https://img.youtube.com/vi/uYPbbksJxIg/hqdefault.jpg',
      duration: const Duration(minutes: 3, seconds: 07),
      sourceType: VideoSourceType.youtube,
      youtubeVideoId: 'uYPbbksJxIg',
      channelName: 'Universal Pictures',
      createdAt: DateTime.now(),
    ),
    VideoItem(
      id: 'yt_avatar_4',
      ownerId: 'official_20th',
      title: 'Avatar: The Way of Water - Official Teaser',
      thumbnail: 'https://img.youtube.com/vi/d9MyW72ELq0/hqdefault.jpg',
      duration: const Duration(minutes: 2, seconds: 28),
      sourceType: VideoSourceType.youtube,
      youtubeVideoId: 'd9MyW72ELq0',
      channelName: '20th Century Studios',
      createdAt: DateTime.now(),
    ),
    VideoItem(
      id: 'yt_batman_5',
      ownerId: 'official_wb',
      title: 'The Batman - Main Trailer',
      thumbnail: 'https://img.youtube.com/vi/mqqft2x_Aa4/hqdefault.jpg',
      duration: const Duration(minutes: 2, seconds: 38),
      sourceType: VideoSourceType.youtube,
      youtubeVideoId: 'mqqft2x_Aa4',
      channelName: 'DC / Warner Bros.',
      createdAt: DateTime.now(),
    ),
  ];

  static final UserModel defaultHostUser = UserModel(
    id: 'user_gk_creator',
    name: 'Anil Kumar (Host)',
    email: 'anil@gkcinema.com',
    photoUrl: 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=200&auto=format&fit=crop&q=80',
    createdAt: DateTime(2026, 1, 1),
    createdRoomsCount: 14,
    joinedRoomsCount: 28,
  );

  static final UserModel demoGuestUser = UserModel(
    id: 'user_gk_guest',
    name: 'Sarah Connor',
    email: 'sarah@gkcinema.com',
    photoUrl: 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=200&auto=format&fit=crop&q=80',
    createdAt: DateTime(2026, 2, 1),
    createdRoomsCount: 2,
    joinedRoomsCount: 12,
  );
}
