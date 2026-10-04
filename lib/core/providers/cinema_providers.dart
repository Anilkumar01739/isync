import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../services/cinema_service.dart';
import '../services/sample_data.dart';

final cinemaServiceProvider = Provider<CinemaService>((ref) {
  return CinemaService.instance;
});

// Auth Provider
final authUserProvider = StreamProvider<UserModel>((ref) {
  final service = ref.watch(cinemaServiceProvider);
  return Stream.value(service.currentUser).concatWith(service.userStream);
});

extension _StreamConcat<T> on Stream<T> {
  Stream<T> concatWith(Stream<T> other) async* {
    yield* this;
    yield* other;
  }
}

// Uploaded Videos Provider
final uploadedVideosProvider = StreamProvider<List<VideoItem>>((ref) {
  final service = ref.watch(cinemaServiceProvider);
  return Stream.value(service.uploadedVideos).concatWith(service.uploadedVideosStream);
});

// All Active Rooms Provider
final allRoomsProvider = StreamProvider<List<CinemaRoom>>((ref) {
  final service = ref.watch(cinemaServiceProvider);
  return Stream.value(service.getAllRooms()).concatWith(service.allRoomsStream);
});

// Single Room Stream Provider
final singleRoomProvider = StreamProvider.family<CinemaRoom?, String>((ref, roomId) {
  final service = ref.watch(cinemaServiceProvider);
  return service.getRoomStream(roomId);
});

// Room Chat Messages Provider
final roomChatProvider = StreamProvider.family<List<ChatMessage>, String>((ref, roomId) {
  final service = ref.watch(cinemaServiceProvider);
  return service.getRoomChatStream(roomId);
});

// Room Live Reaction Stream Provider
final roomReactionProvider = StreamProvider.family<ReactionItem, String>((ref, roomId) {
  final service = ref.watch(cinemaServiceProvider);
  return service.getRoomReactionStream(roomId);
});

// Watch History Provider
final watchHistoryProvider = StreamProvider<List<WatchHistoryItem>>((ref) {
  final service = ref.watch(cinemaServiceProvider);
  return Stream.value(service.watchHistory).concatWith(service.watchHistoryStream);
});

// YouTube Category Filter & Search State
class YouTubeFilterState {
  final String category; // 'All', 'Movies', 'Music', 'Trailers'
  final String searchQuery;

  const YouTubeFilterState({
    this.category = 'All',
    this.searchQuery = '',
  });

  YouTubeFilterState copyWith({String? category, String? searchQuery}) {
    return YouTubeFilterState(
      category: category ?? this.category,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class YouTubeFilterNotifier extends Notifier<YouTubeFilterState> {
  @override
  YouTubeFilterState build() => const YouTubeFilterState();

  void updateState(YouTubeFilterState Function(YouTubeFilterState) cb) {
    state = cb(state);
  }
}

final youtubeFilterProvider = NotifierProvider<YouTubeFilterNotifier, YouTubeFilterState>(
  YouTubeFilterNotifier.new,
);

final youtubeVideosProvider = Provider<List<VideoItem>>((ref) {
  final filter = ref.watch(youtubeFilterProvider);
  final query = filter.searchQuery.trim().toLowerCase();
  final category = filter.category.toLowerCase();

  return SampleData.curatedYouTubeVideos.where((video) {
    final matchesQuery = query.isEmpty ||
        video.title.toLowerCase().contains(query) ||
        video.channelName.toLowerCase().contains(query);

    if (!matchesQuery) return false;

    if (category == 'all') return true;
    if (category == 'trailers') {
      return video.title.toLowerCase().contains('trailer') ||
          video.title.toLowerCase().contains('teaser');
    }
    if (category == 'movies') {
      return video.title.toLowerCase().contains('anniversary') ||
          video.title.toLowerCase().contains('movie') ||
          video.title.toLowerCase().contains('cut');
    }
    if (category == 'music') {
      return video.title.toLowerCase().contains('music') ||
          video.title.toLowerCase().contains('soundtrack');
    }
    return true;
  }).toList();
});
