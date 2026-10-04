import 'dart:async';
import 'dart:math';
import '../models/models.dart';
import 'sample_data.dart';

class CinemaService {
  CinemaService._internal() {
    _initDefaults();
  }
  static final CinemaService instance = CinemaService._internal();

  // Current logged in user
  UserModel _currentUser = SampleData.defaultHostUser;
  final _userController = StreamController<UserModel>.broadcast();
  Stream<UserModel> get userStream => _userController.stream;
  UserModel get currentUser => _currentUser;

  // Uploaded videos
  final List<VideoItem> _uploadedVideos = [];
  final _uploadedVideosController = StreamController<List<VideoItem>>.broadcast();
  Stream<List<VideoItem>> get uploadedVideosStream => _uploadedVideosController.stream;
  List<VideoItem> get uploadedVideos => List.unmodifiable(_uploadedVideos);

  // Active rooms in memory
  final Map<String, CinemaRoom> _rooms = {};
  final Map<String, StreamController<CinemaRoom>> _roomControllers = {};
  final _allRoomsController = StreamController<List<CinemaRoom>>.broadcast();
  Stream<List<CinemaRoom>> get allRoomsStream => _allRoomsController.stream;

  // In-room chat messages: roomId -> list
  final Map<String, List<ChatMessage>> _roomChats = {};
  final Map<String, StreamController<List<ChatMessage>>> _roomChatControllers = {};

  // In-room live reactions: roomId -> stream
  final Map<String, StreamController<ReactionItem>> _roomReactionControllers = {};

  // Watch history
  final List<WatchHistoryItem> _watchHistory = [];
  final _watchHistoryController = StreamController<List<WatchHistoryItem>>.broadcast();
  Stream<List<WatchHistoryItem>> get watchHistoryStream => _watchHistoryController.stream;
  List<WatchHistoryItem> get watchHistory => List.unmodifiable(_watchHistory);

  void _initDefaults() {
    _uploadedVideos.addAll(SampleData.initialUploadedVideos);

    // Create an initial sample active room for demonstration
    final sampleRoom = CinemaRoom(
      roomId: 'GK8X29',
      roomName: 'Sci-Fi Friday Premiere',
      hostId: SampleData.defaultHostUser.id,
      hostName: SampleData.defaultHostUser.name,
      video: SampleData.initialUploadedVideos[1],
      capacity: RoomCapacity.three,
      status: RoomStatus.waiting,
      playbackState: PlaybackStatus.paused,
      playbackPositionSeconds: 0,
      updatedAt: DateTime.now(),
      createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
      members: [
        RoomMember(
          userId: SampleData.defaultHostUser.id,
          name: SampleData.defaultHostUser.name,
          photoUrl: SampleData.defaultHostUser.photoUrl,
          isHost: true,
          joinedAt: DateTime.now().subtract(const Duration(minutes: 10)),
        ),
        RoomMember(
          userId: 'user_alex_99',
          name: 'Alex Rivera',
          photoUrl: 'https://images.unsplash.com/photo-1570295999919-56ceb5ecca61?w=200&auto=format&fit=crop&q=80',
          isHost: false,
          joinedAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      ],
    );

    _rooms[sampleRoom.roomId] = sampleRoom;

    _roomChats[sampleRoom.roomId] = [
      ChatMessage(
        id: 'msg_1',
        senderId: 'user_alex_99',
        senderName: 'Alex Rivera',
        senderAvatar: 'https://images.unsplash.com/photo-1570295999919-56ceb5ecca61?w=200&auto=format&fit=crop&q=80',
        message: 'Excited for the sci-fi night! 🍿',
        createdAt: DateTime.now().subtract(const Duration(minutes: 4)),
      ),
      ChatMessage(
        id: 'msg_2',
        senderId: SampleData.defaultHostUser.id,
        senderName: SampleData.defaultHostUser.name,
        senderAvatar: SampleData.defaultHostUser.photoUrl,
        message: 'Welcome Alex! Waiting for 1 more viewer or starting soon.',
        createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
      ),
    ];

    // Seed watch history
    _watchHistory.add(
      WatchHistoryItem(
        id: 'hist_1',
        userId: _currentUser.id,
        roomName: 'Weekend Chill Theater',
        roomId: 'GK99AA',
        video: SampleData.curatedYouTubeVideos[0],
        stoppedPositionSeconds: 114.0,
        watchedAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    );
  }

  // --- Auth Methods ---
  void setUser(UserModel user) {
    _currentUser = user;
    _userController.add(_currentUser);
  }

  void switchDemoUser(bool toGuest) {
    if (toGuest) {
      setUser(SampleData.demoGuestUser);
    } else {
      setUser(SampleData.defaultHostUser);
    }
  }

  Future<void> loginWithEmail(String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 600));
    final name = email.split('@').first;
    final formattedName = name.isEmpty ? 'Cinema Fan' : '${name[0].toUpperCase()}${name.substring(1)}';
    final user = UserModel(
      id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: formattedName,
      email: email,
      photoUrl: 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=200&auto=format&fit=crop&q=80',
      createdAt: DateTime.now(),
      createdRoomsCount: 1,
      joinedRoomsCount: 3,
    );
    setUser(user);
  }

  Future<void> loginWithGoogle() async {
    await Future.delayed(const Duration(milliseconds: 700));
    final user = UserModel(
      id: 'google_user_${DateTime.now().millisecondsSinceEpoch}',
      name: 'Google Cinema Fan',
      email: 'viewer.google@gkcinema.com',
      photoUrl: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=200&auto=format&fit=crop&q=80',
      createdAt: DateTime.now(),
      createdRoomsCount: 3,
      joinedRoomsCount: 8,
    );
    setUser(user);
  }

  void logout() {
    setUser(SampleData.defaultHostUser);
  }

  // --- Video Management ---
  Future<void> addUploadedVideo(VideoItem video) async {
    _uploadedVideos.insert(0, video);
    _uploadedVideosController.add(List.unmodifiable(_uploadedVideos));
  }

  Future<void> deleteUploadedVideo(String videoId) async {
    _uploadedVideos.removeWhere((v) => v.id == videoId);
    _uploadedVideosController.add(List.unmodifiable(_uploadedVideos));
  }

  // --- Room Code Generation ---
  String generateRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random();
    String code;
    do {
      final suffix = List.generate(4, (_) => chars[random.nextInt(chars.length)]).join();
      code = 'GK$suffix';
    } while (_rooms.containsKey(code));
    return code;
  }

  // --- Room Lifecycle ---
  Stream<CinemaRoom?> getRoomStream(String roomId) {
    if (!_roomControllers.containsKey(roomId)) {
      _roomControllers[roomId] = StreamController<CinemaRoom>.broadcast();
    }
    final current = _rooms[roomId];
    if (current != null) {
      Timer.run(() {
        if (_roomControllers[roomId]?.isClosed == false) {
          _roomControllers[roomId]?.add(current);
        }
      });
    }
    return _roomControllers[roomId]!.stream;
  }

  CinemaRoom? getRoom(String roomId) => _rooms[roomId];

  List<CinemaRoom> getAllRooms() => _rooms.values.toList();

  Future<CinemaRoom> createRoom({
    required String roomName,
    required VideoItem video,
    required RoomCapacity capacity,
  }) async {
    final code = generateRoomCode();
    final hostMember = RoomMember(
      userId: _currentUser.id,
      name: _currentUser.name,
      photoUrl: _currentUser.photoUrl,
      isHost: true,
      joinedAt: DateTime.now(),
    );

    final room = CinemaRoom(
      roomId: code,
      roomName: roomName.trim().isEmpty ? 'Cinema Room' : roomName.trim(),
      hostId: _currentUser.id,
      hostName: _currentUser.name,
      video: video,
      capacity: capacity,
      status: RoomStatus.waiting,
      playbackState: PlaybackStatus.paused,
      playbackPositionSeconds: 0.0,
      updatedAt: DateTime.now(),
      createdAt: DateTime.now(),
      members: [hostMember],
    );

    _rooms[code] = room;
    _roomChats[code] = [
      ChatMessage(
        id: 'msg_welcome_${DateTime.now().millisecondsSinceEpoch}',
        senderId: 'system',
        senderName: 'GK Cinema',
        senderAvatar: '',
        message: 'Welcome to ${room.roomName}! Waiting for viewers to join.',
        createdAt: DateTime.now(),
      ),
    ];

    _notifyRoomUpdate(code);
    _notifyAllRooms();
    return room;
  }

  /// PRD Section 11: Room Capacity Enforcement
  /// If the room is full:
  /// "Room is full. The maximum number of viewers has been reached."
  Future<CinemaRoom> joinRoom(String roomCode) async {
    final normalizedCode = roomCode.trim().toUpperCase();
    final room = _rooms[normalizedCode];

    if (room == null) {
      throw Exception('Cinema room "$normalizedCode" does not exist. Please check the code.');
    }

    if (room.status == RoomStatus.ended) {
      throw Exception('This cinema room has ended.');
    }

    // Check if user is already a member
    final alreadyMember = room.members.any((m) => m.userId == _currentUser.id);
    if (!alreadyMember) {
      if (room.isFull) {
        throw Exception('Room is full. The maximum number of viewers has been reached.');
      }

      final newMember = RoomMember(
        userId: _currentUser.id,
        name: _currentUser.name,
        photoUrl: _currentUser.photoUrl,
        isHost: false,
        joinedAt: DateTime.now(),
      );

      final updatedMembers = [...room.members, newMember];
      final updatedRoom = room.copyWith(
        members: updatedMembers,
        updatedAt: DateTime.now(),
      );

      _rooms[normalizedCode] = updatedRoom;

      // Add system message
      final chatList = _roomChats[normalizedCode] ?? [];
      chatList.add(ChatMessage(
        id: 'msg_join_${DateTime.now().millisecondsSinceEpoch}',
        senderId: 'system',
        senderName: 'GK Cinema',
        senderAvatar: '',
        message: '🍿 ${_currentUser.name} joined the cinema room.',
        createdAt: DateTime.now(),
      ));
      _notifyChatUpdate(normalizedCode);
      _notifyRoomUpdate(normalizedCode);
      _notifyAllRooms();
      return updatedRoom;
    }

    return room;
  }

  Future<void> leaveRoom(String roomId) async {
    final room = _rooms[roomId];
    if (room == null) return;

    final updatedMembers = room.members.where((m) => m.userId != _currentUser.id).toList();
    if (updatedMembers.isEmpty || room.hostId == _currentUser.id) {
      // Host leaves or empty -> end room
      _rooms[roomId] = room.copyWith(
        status: RoomStatus.ended,
        members: updatedMembers,
        updatedAt: DateTime.now(),
      );
    } else {
      _rooms[roomId] = room.copyWith(
        members: updatedMembers,
        updatedAt: DateTime.now(),
      );
    }

    _notifyRoomUpdate(roomId);
    _notifyAllRooms();
  }

  Future<void> startMovie(String roomId) async {
    final room = _rooms[roomId];
    if (room == null) return;

    _rooms[roomId] = room.copyWith(
      status: RoomStatus.playing,
      playbackState: PlaybackStatus.playing,
      updatedAt: DateTime.now(),
    );

    // Add to watch history
    addWatchHistory(
      WatchHistoryItem(
        id: 'hist_${DateTime.now().millisecondsSinceEpoch}',
        userId: _currentUser.id,
        roomName: room.roomName,
        roomId: room.roomId,
        video: room.video,
        stoppedPositionSeconds: room.playbackPositionSeconds,
        watchedAt: DateTime.now(),
      ),
    );

    _notifyRoomUpdate(roomId);
    _notifyAllRooms();
  }

  // --- Playback Sync ---
  Future<void> updatePlaybackState({
    required String roomId,
    required PlaybackStatus playbackState,
    required double positionSeconds,
  }) async {
    final room = _rooms[roomId];
    if (room == null) return;

    _rooms[roomId] = room.copyWith(
      playbackState: playbackState,
      playbackPositionSeconds: positionSeconds,
      updatedAt: DateTime.now(),
    );
    _notifyRoomUpdate(roomId);
  }

  // --- Chat ---
  Stream<List<ChatMessage>> getRoomChatStream(String roomId) {
    if (!_roomChatControllers.containsKey(roomId)) {
      _roomChatControllers[roomId] = StreamController<List<ChatMessage>>.broadcast();
    }
    final messages = _roomChats[roomId] ?? [];
    Timer.run(() {
      if (_roomChatControllers[roomId]?.isClosed == false) {
        _roomChatControllers[roomId]?.add(List.unmodifiable(messages));
      }
    });
    return _roomChatControllers[roomId]!.stream;
  }

  void sendChatMessage(String roomId, String text) {
    if (text.trim().isEmpty) return;
    final messages = _roomChats.putIfAbsent(roomId, () => []);
    messages.add(ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _currentUser.id,
      senderName: _currentUser.name,
      senderAvatar: _currentUser.photoUrl,
      message: text.trim(),
      createdAt: DateTime.now(),
    ));
    _notifyChatUpdate(roomId);
  }

  void deleteChatMessage(String roomId, String messageId) {
    final messages = _roomChats[roomId];
    if (messages != null) {
      messages.removeWhere((m) => m.id == messageId && m.senderId == _currentUser.id);
      _notifyChatUpdate(roomId);
    }
  }

  // --- Live Reactions ---
  Stream<ReactionItem> getRoomReactionStream(String roomId) {
    if (!_roomReactionControllers.containsKey(roomId)) {
      _roomReactionControllers[roomId] = StreamController<ReactionItem>.broadcast();
    }
    return _roomReactionControllers[roomId]!.stream;
  }

  void sendReaction(String roomId, String emoji) {
    final reaction = ReactionItem(
      id: 'rx_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUser.id,
      userName: _currentUser.name,
      emoji: emoji,
      createdAt: DateTime.now(),
    );

    if (!_roomReactionControllers.containsKey(roomId)) {
      _roomReactionControllers[roomId] = StreamController<ReactionItem>.broadcast();
    }
    _roomReactionControllers[roomId]?.add(reaction);
  }

  // --- Watch History ---
  void addWatchHistory(WatchHistoryItem item) {
    _watchHistory.removeWhere((h) => h.video.id == item.video.id);
    _watchHistory.insert(0, item);
    _watchHistoryController.add(List.unmodifiable(_watchHistory));
  }

  // Helper stream triggers
  void _notifyRoomUpdate(String roomId) {
    final room = _rooms[roomId];
    if (room != null && _roomControllers.containsKey(roomId)) {
      _roomControllers[roomId]?.add(room);
    }
  }

  void _notifyChatUpdate(String roomId) {
    final msgs = _roomChats[roomId] ?? [];
    if (_roomChatControllers.containsKey(roomId)) {
      _roomChatControllers[roomId]?.add(List.unmodifiable(msgs));
    }
  }

  void _notifyAllRooms() {
    _allRoomsController.add(_rooms.values.toList());
  }
}
