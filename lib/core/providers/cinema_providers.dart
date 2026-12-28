import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../services/cinema_service.dart';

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

// Live screenings: only rooms hosted by the current user (not global public directory).
final allRoomsProvider = StreamProvider<List<CinemaRoom>>((ref) {
  final service = ref.watch(cinemaServiceProvider);
  return Stream.value(service.getMyHostedRooms()).concatWith(service.allRoomsStream);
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
