import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/models.dart';
import 'firebase_config.dart';
import 'storage/local_store.dart';
import 'sync/cross_tab_sync.dart';
import 'sync/cloud_room_sync.dart';

class CinemaService {
  CinemaService._internal() {
    _ready = _initDefaults();
  }
  static final CinemaService instance = CinemaService._internal();

  late final Future<void> _ready;
  Future<void> ensureReady() => _ready;

  final LocalStore _store = getLocalStore();
  final CrossTabSync _sync = getCrossTabSync();
  final CloudRoomSync _cloudSync = CloudRoomSync.instance;
  final Set<String> _activeCloudRooms = {};

  UserModel _currentUser = UserModel.unauthenticated();
  final _userController = StreamController<UserModel>.broadcast();
  Stream<UserModel> get userStream => _userController.stream;
  UserModel get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser.isAuthenticated;

  /// True when this device user created the room.
  bool isRoomHostedByCurrentUser(CinemaRoom room) => room.hostId == _currentUser.id;

  /// True when user hosts the room or has joined as a member (invite / code).
  bool isRoomRelevantToCurrentUser(CinemaRoom room) {
    if (room.hostId == _currentUser.id) return true;
    return room.members.any((m) => m.userId == _currentUser.id);
  }

  /// Keep a joined member even when a cloud snapshot was published before they were added.
  /// Membership updates must not rewind playback or pause a movie that is already running.
  void _acceptRoomState(CinemaRoom incoming, {bool membershipOnly = false}) {
    final local = findRoom(incoming.roomId);
    final listening = _activeCloudRooms.contains(incoming.roomId.trim().toUpperCase());
    final relevant = isRoomRelevantToCurrentUser(incoming) ||
        (local != null && isRoomRelevantToCurrentUser(local)) ||
        (listening &&
            (incoming.status == RoomStatus.playing || incoming.status == RoomStatus.ended));
    if (!relevant) return;

    final localHasMe = local?.members.any((m) => m.userId == _currentUser.id) ?? false;
    final incomingHasMe = incoming.members.any((m) => m.userId == _currentUser.id);
    var members = incoming.members;
    if (local != null && !membershipOnly) {
      members = _mergeMembers(local.members, incoming.members);
    } else if (membershipOnly && localHasMe && !incomingHasMe) {
      members = _mergeMembers(local!.members, incoming.members);
    }
    if (!members.any((m) => m.userId == _currentUser.id) &&
        local == null &&
        listening &&
        incoming.status == RoomStatus.playing) {
      members = [
        ...members,
        RoomMember(
          userId: _currentUser.id,
          name: _currentUser.name,
          photoUrl: _currentUser.photoUrl,
          isHost: incoming.hostId == _currentUser.id,
          joinedAt: DateTime.now(),
        ),
      ];
    }

    var status = incoming.status;
    var playbackState = incoming.playbackState;
    var position = incoming.playbackPositionSeconds;
    if (local != null) {
      final incomingBehind = incoming.playbackPositionSeconds + 2 < local.playbackPositionSeconds;
      final startingNow = local.playbackState != PlaybackStatus.playing &&
          incoming.playbackState == PlaybackStatus.playing &&
          local.playbackPositionSeconds < 2;
      if ((membershipOnly || incomingBehind) && !startingNow) {
        playbackState = local.playbackState;
        position = local.playbackPositionSeconds;
      }
      if (local.status == RoomStatus.playing && incoming.status == RoomStatus.waiting) {
        status = RoomStatus.playing;
      }
    }

    final next = incoming.copyWith(
      status: status,
      playbackState: playbackState,
      playbackPositionSeconds: position,
      members: members,
    );
    _rooms[next.roomId] = next;
    _notifyRoomUpdate(next.roomId);
    _notifyAllRooms();
  }

  List<RoomMember> _mergeMembers(List<RoomMember> local, List<RoomMember> incoming) {
    final byId = <String, RoomMember>{};
    for (final member in local) {
      byId[member.userId] = member;
    }
    for (final member in incoming) {
      byId.putIfAbsent(member.userId, () => member);
    }
    return byId.values.toList();
  }

  void _applyPlaybackSync(
    String roomId, {
    required bool? isPlaying,
    required double? position,
    required int? sentAtMs,
  }) {
    final found = findRoom(roomId);
    if (found == null) return;
    final key = found.roomId;
    final stamp = sentAtMs ?? DateTime.now().millisecondsSinceEpoch;
    final last = _lastPlaybackEventMs[key] ?? 0;
    if (stamp < last) return;
    _lastPlaybackEventMs[key] = stamp;

    final current = _rooms[key] ?? found;
    final nextPlayback = isPlaying == null
        ? current.playbackState
        : (isPlaying ? PlaybackStatus.playing : PlaybackStatus.paused);
    final updated = current.copyWith(
      playbackState: nextPlayback,
      playbackPositionSeconds: position ?? current.playbackPositionSeconds,
      updatedAt: DateTime.now(),
    );
    _rooms[key] = updated;
    _rooms[roomId] = updated;
    _notifyRoomUpdate(key);
    if (roomId != key) _notifyRoomUpdate(roomId);
  }

  /// Live screenings list: only rooms this user hosts.
  List<CinemaRoom> getMyHostedRooms() {
    return _rooms.values
        .where((r) => isRoomHostedByCurrentUser(r) && r.status != RoomStatus.ended)
        .toList();
  }

  // Uploaded videos
  final List<VideoItem> _uploadedVideos = [];
  final _uploadedVideosController = StreamController<List<VideoItem>>.broadcast();
  Stream<List<VideoItem>> get uploadedVideosStream => _uploadedVideosController.stream;
  List<VideoItem> get uploadedVideos => List.unmodifiable(_uploadedVideos);

  // Active rooms in memory & persistent store
  final Map<String, CinemaRoom> _rooms = {};
  final Map<String, StreamController<CinemaRoom>> _roomControllers = {};
  final _allRoomsController = StreamController<List<CinemaRoom>>.broadcast();
  Stream<List<CinemaRoom>> get allRoomsStream => _allRoomsController.stream;

  // In-room chat messages: roomId -> list
  final Map<String, List<ChatMessage>> _roomChats = {};
  final Map<String, int> _lastPlaybackEventMs = {};
  final Map<String, StreamController<List<ChatMessage>>> _roomChatControllers = {};

  // In-room live reactions: roomId -> stream
  final Map<String, StreamController<ReactionItem>> _roomReactionControllers = {};

  // Watch history
  final List<WatchHistoryItem> _watchHistory = [];
  final _watchHistoryController = StreamController<List<WatchHistoryItem>>.broadcast();
  Stream<List<WatchHistoryItem>> get watchHistoryStream => _watchHistoryController.stream;
  List<WatchHistoryItem> get watchHistory => List.unmodifiable(_watchHistory);

  // Persistent set of deleted room IDs so they never resurrect on sync/refresh
  final Set<String> _deletedRoomIds = {};

  Timer? _cloudDirectoryTimer;

  Future<void> _initDefaults() async {
    await _loadPersistedData();
    await _restoreFirebaseSessionIfNeeded();
    _sync.messages.listen(_handleCrossTabMessage);
    _startCloudDirectorySync();
  }

  /// Local JSON is source of truth; Firebase fills in if app data was cleared but auth token remains.
  Future<void> _restoreFirebaseSessionIfNeeded() async {
    if (_currentUser.isAuthenticated) return;
    if (!FirebaseConfig.isFirebaseInitialized) return;
    try {
      final fbUser = FirebaseAuth.instance.currentUser;
      if (fbUser == null) return;

      final email = fbUser.email?.trim() ?? '';
      if (email.isEmpty) return;

      var name = fbUser.displayName?.trim() ?? '';
      if (name.isEmpty) {
        final local = email.split('@').first;
        name = local.isNotEmpty ? '${local[0].toUpperCase()}${local.substring(1)}' : 'Cinema Viewer';
      }

      final user = await _mergeAuthUser(
        email: email,
        name: name,
        photoUrl: fbUser.photoURL ?? '',
        createdRoomsCount: 0,
        joinedRoomsCount: 0,
      );
      setUser(user);
    } catch (_) {}
  }

  void _startCloudDirectorySync() {
    _cloudDirectoryTimer?.cancel();
    // Immediate initial sync
    refreshActiveRooms();
    // Continuous background sync every 2.5 seconds across all devices
    _cloudDirectoryTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      refreshActiveRooms();
    });
  }

  /// Polls cloud and Firebase RTDB for active rooms and updates local state
  Future<void> refreshActiveRooms() async {
    try {
      final cloudRooms = await _cloudSync.fetchActiveRooms();
      final cloudRoomIds = cloudRooms.map((r) => r.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '')).toSet();
      bool hasChanges = false;

      // Clean up local rooms that were ended or deleted from the cloud or locally deleted
      final keysToRemove = <String>[];
      for (final key in _rooms.keys) {
        final r = _rooms[key]!;
        final cleanKey = r.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
        final isDeleted = _deletedRoomIds.contains(cleanKey) || _deletedRoomIds.contains(r.roomId) || _deletedRoomIds.contains(key);
        final isVeryNew = DateTime.now().difference(r.createdAt).inSeconds < 4;
        if (isDeleted || (!isVeryNew && !cloudRoomIds.contains(cleanKey))) {
          keysToRemove.add(key);
        }
      }
      for (final k in keysToRemove) {
        final removed = _rooms.remove(k);
        if (removed != null) {
          _notifyRoomUpdate(k);
        }
        hasChanges = true;
      }

      for (final key in List<String>.from(_rooms.keys)) {
        final r = _rooms[key]!;
        if (!isRoomRelevantToCurrentUser(r)) {
          _rooms.remove(key);
          hasChanges = true;
        }
      }

      for (final cr in cloudRooms) {
        final cleanCrId = cr.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
        if (_deletedRoomIds.contains(cleanCrId) || _deletedRoomIds.contains(cr.roomId)) {
          continue;
        }

        // Public directory must not inject other users' screenings onto this device.
        if (!isRoomHostedByCurrentUser(cr)) {
          final tracked = _rooms[cr.roomId];
          if (tracked == null || !isRoomRelevantToCurrentUser(tracked)) {
            continue;
          }
        }

        final isDemo = cr.roomId == 'GKZQ6P' ||
            cr.roomName.toLowerCase().contains('test') ||
            cr.roomName.toLowerCase().contains('community premiere') ||
            cr.hostName.toLowerCase().contains('test') ||
            cr.video.title.toLowerCase().contains('bunny') ||
            cr.video.title.toLowerCase().contains('oceans');
        if (isDemo) continue;

        final existing = _rooms[cr.roomId];
        if (existing == null ||
            cr.updatedAt.isAfter(existing.updatedAt) ||
            cr.members.length != existing.members.length ||
            cr.status != existing.status) {
          _rooms[cr.roomId] = cr;
          hasChanges = true;
          _notifyRoomUpdate(cr.roomId);
        }
      }
      if (hasChanges) {
        _notifyAllRooms();
        await _persistRooms();
      }
    } catch (_) {}
  }

  void _handleCrossTabMessage(Map<String, dynamic> msg) {
    try {
      final type = msg['type'] as String?;
      if (type == null) return;

      switch (type) {
        case 'room_upsert':
          final roomData = msg['room'] as Map<String, dynamic>?;
          if (roomData != null) {
            _acceptRoomState(
              CinemaRoom.fromMap(roomData),
              membershipOnly: msg['membershipOnly'] == true,
            );
          }
          break;

        case 'room_ended':
        case 'room_removed':
          final roomId = msg['roomId'] as String?;
          if (roomId != null) {
            final r = findRoom(roomId);
            final key = r?.roomId ?? roomId;
            if (r != null) {
              _rooms[key] = r.copyWith(status: RoomStatus.ended);
              _notifyRoomUpdate(key);
            }
            _rooms.remove(key);
            _rooms.remove(roomId);
            _notifyAllRooms();
          }
          break;

        case 'chat_message':
          final roomId = msg['roomId'] as String?;
          final chatData = msg['chat'] as Map<String, dynamic>?;
          if (roomId != null && chatData != null) {
            final chat = ChatMessage.fromMap(chatData);
            final list = _roomChats.putIfAbsent(roomId, () => []);
            if (!list.any((m) => m.id == chat.id)) {
              list.add(chat);
              _notifyChatUpdate(roomId);
            }
          }
          break;

        case 'reaction':
          final roomId = msg['roomId'] as String?;
          final rxData = msg['reaction'] as Map<String, dynamic>?;
          if (roomId != null && rxData != null) {
            final rx = ReactionItem.fromMap(rxData);
            if (!_roomReactionControllers.containsKey(roomId)) {
              _roomReactionControllers[roomId] = StreamController<ReactionItem>.broadcast();
            }
            _roomReactionControllers[roomId]?.add(rx);
          }
          break;

        case 'playback_sync':
          final roomId = msg['roomId'] as String?;
          if (roomId != null) {
            _applyPlaybackSync(
              roomId,
              isPlaying: msg['isPlaying'] as bool?,
              position: (msg['position'] as num?)?.toDouble(),
              sentAtMs: (msg['sentAt'] as num?)?.toInt(),
            );
          }
          break;

        case 'video_update':
          final roomId = msg['roomId'] as String?;
          final videoData = msg['video'] as Map<String, dynamic>?;
          if (roomId != null && videoData != null && _rooms.containsKey(roomId)) {
            final vid = VideoItem.fromMap(videoData);
            _rooms[roomId] = _rooms[roomId]!.copyWith(
              video: vid,
              updatedAt: DateTime.now(),
            );
            _notifyRoomUpdate(roomId);
            _notifyAllRooms();
          }
          break;
      }
    } catch (_) {}
  }

  void _listenToCloudRoom(String roomId) {
    final cleanId = roomId.trim().toUpperCase();
    if (_activeCloudRooms.contains(cleanId)) return;
    _activeCloudRooms.add(cleanId);

    _cloudSync.subscribeToRoom(cleanId).listen((event) {
      _handleCloudEvent(cleanId, event);
    });
  }

  void _handleCloudEvent(String roomId, Map<String, dynamic> event) {
    try {
      final type = event['type'] as String?;
      if (type == null) return;

      switch (type) {
        case 'room_state':
          final roomData = event['room'] as Map<String, dynamic>?;
          if (roomData != null) {
            _acceptRoomState(
              CinemaRoom.fromMap(roomData),
              membershipOnly: event['membershipOnly'] == true,
            );
          }
          break;

        case 'chat_message':
          final chatData = event['chat'] as Map<String, dynamic>?;
          if (chatData != null) {
            final chat = ChatMessage.fromMap(chatData);
            final list = _roomChats.putIfAbsent(roomId, () => []);
            if (!list.any((m) => m.id == chat.id)) {
              list.add(chat);
              _notifyChatUpdate(roomId);
            }
          }
          break;

        case 'reaction':
          final rxData = event['reaction'] as Map<String, dynamic>?;
          if (rxData != null) {
            final rx = ReactionItem.fromMap(rxData);
            if (!_roomReactionControllers.containsKey(roomId)) {
              _roomReactionControllers[roomId] = StreamController<ReactionItem>.broadcast();
            }
            _roomReactionControllers[roomId]?.add(rx);
          }
          break;

        case 'playback_sync':
          _applyPlaybackSync(
            roomId,
            isPlaying: event['isPlaying'] as bool?,
            position: (event['position'] as num?)?.toDouble(),
            sentAtMs: (event['sentAt'] as num?)?.toInt(),
          );
          break;
        case 'room_removed':
          final r = findRoom(roomId);
          final key = r?.roomId ?? roomId;
          if (r != null) {
            _rooms[key] = r.copyWith(status: RoomStatus.ended);
            _notifyRoomUpdate(key);
          }
          _rooms.remove(key);
          _rooms.remove(roomId);
          _notifyAllRooms();
          break;
      }
    } catch (_) {}
  }

  Future<void> _loadPersistedData() async {
    try {
      final savedUser = await _loadPersistedUser();
      if (savedUser != null) {
        if (savedUser.isAuthenticated) {
          _currentUser = savedUser;
          _userController.add(_currentUser);
        } else {
          await _clearPersistedUser();
        }
      }

      // 1. Load uploaded videos (Filter out all demo/sample videos)
      final videosJson = await _store.getString('gk_cinema_uploaded_videos');
      _uploadedVideos.clear();
      if (videosJson != null && videosJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(videosJson);
        for (final item in list) {
          final vid = VideoItem.fromMap(Map<String, dynamic>.from(item));
          final isDemo = vid.ownerId == 'gk_cinema_studio' ||
              vid.ownerId == 'gk_cinema_curated' ||
              vid.id.contains('oceans') ||
              vid.id.contains('bunny') ||
              vid.title.toLowerCase().contains('bunny') ||
              vid.title.toLowerCase().contains('oceans') ||
              vid.videoUrl?.contains('BigBuckBunny') == true ||
              vid.videoUrl?.contains('oceans.mp4') == true;
          if (!isDemo) {
            _uploadedVideos.add(vid);
          }
        }
      }
      _uploadedVideosController.add(List.unmodifiable(_uploadedVideos));
      await _persistUploadedVideos();

      // 2. Load deleted rooms blacklist
      final deletedJson = await _store.getString('gk_cinema_deleted_rooms');
      if (deletedJson != null && deletedJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(deletedJson);
        for (final item in list) {
          _deletedRoomIds.add(item.toString().toUpperCase().replaceAll('-', '').replaceAll(' ', ''));
        }
      }

      // 3. Load rooms (Filter out demo/sample rooms and deleted rooms)
      final roomsJson = await _store.getString('gk_cinema_rooms');
      if (roomsJson != null && roomsJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(roomsJson);
        for (final item in list) {
          final room = CinemaRoom.fromMap(Map<String, dynamic>.from(item));
          final cleanId = room.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
          final isDemoRoom = room.roomId == 'GKZQ6P' ||
              room.roomName.toLowerCase().contains('test') ||
              room.hostName.toLowerCase().contains('test') ||
              room.video.title.toLowerCase().contains('bunny') ||
              room.video.title.toLowerCase().contains('oceans');
          final isDeleted = _deletedRoomIds.contains(cleanId) || _deletedRoomIds.contains(room.roomId);
          if (room.status != RoomStatus.ended &&
              !isDemoRoom &&
              !isDeleted &&
              isRoomRelevantToCurrentUser(room)) {
            _rooms[room.roomId] = room;
          }
        }
        _notifyAllRooms();
      }
    } catch (_) {}
  }

  Future<void> _persistRooms() async {
    try {
      final data = _rooms.values
          .where(isRoomRelevantToCurrentUser)
          .map((r) => r.toMap())
          .toList();
      await _store.setString('gk_cinema_rooms', jsonEncode(data));
    } catch (_) {}
  }

  Future<void> _persistDeletedRooms() async {
    try {
      await _store.setString('gk_cinema_deleted_rooms', jsonEncode(_deletedRoomIds.toList()));
    } catch (_) {}
  }

  Future<void> _persistUploadedVideos() async {
    try {
      final data = _uploadedVideos.map((v) => v.toMap()).toList();
      await _store.setString('gk_cinema_uploaded_videos', jsonEncode(data));
    } catch (_) {}
  }

  // --- Auth Methods ---
  void setUser(UserModel user) {
    _currentUser = user.copyWith(photoUrl: UserModel.sanitizePhotoUrl(user.photoUrl));
    _userController.add(_currentUser);
    if (user.isAuthenticated) {
      unawaited(_persistUser());
    } else {
      unawaited(_clearPersistedUser());
    }
  }

  Future<void> _persistUser() async {
    if (!_currentUser.isAuthenticated) return;
    try {
      await _store.setString('gk_cinema_user', jsonEncode(_currentUser.toMap()));
    } catch (_) {}
  }

  Future<void> _clearPersistedUser() async {
    try {
      await _store.setString('gk_cinema_user', '');
    } catch (_) {}
  }

  Future<UserModel?> _loadPersistedUser() async {
    try {
      final raw = await _store.getString('gk_cinema_user');
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        final user = UserModel.fromMap(map);
        if (user.isAuthenticated) return user;
        await _clearPersistedUser();
      }
    } catch (_) {}
    return null;
  }


  Future<UserModel> _mergeAuthUser({
    required String email,
    required String name,
    required String photoUrl,
    required int createdRoomsCount,
    required int joinedRoomsCount,
  }) async {
    final saved = await _loadPersistedUser();
    final normalizedEmail = email.trim().toLowerCase();
    final sameAccount = saved != null && saved.email.trim().toLowerCase() == normalizedEmail;
    final incomingPhoto = UserModel.sanitizePhotoUrl(photoUrl);
    final prior = sameAccount ? saved : null;
    final savedPhoto = prior != null ? UserModel.sanitizePhotoUrl(prior.photoUrl) : '';
    final resolvedPhoto = savedPhoto.isNotEmpty ? savedPhoto : incomingPhoto;

    return UserModel(
      id: prior?.id ?? UserModel.generateISyncMemberId(),
      name: name,
      email: email.trim(),
      photoUrl: resolvedPhoto,
      createdAt: prior?.createdAt ?? DateTime.now(),
      createdRoomsCount: prior?.createdRoomsCount ?? createdRoomsCount,
      joinedRoomsCount: prior?.joinedRoomsCount ?? joinedRoomsCount,
    );
  }

  void updateProfilePhoto(String photoUrl) {
    if (!_currentUser.isAuthenticated) return;
    setUser(_currentUser.copyWith(photoUrl: UserModel.sanitizePhotoUrl(photoUrl)));
  }

  void clearProfilePhoto() => updateProfilePhoto('');

  String _firebasePhotoUrl() {
    if (!FirebaseConfig.isFirebaseInitialized) return '';
    try {
      return UserModel.sanitizePhotoUrl(FirebaseAuth.instance.currentUser?.photoURL ?? '');
    } catch (_) {
      return '';
    }
  }

  Future<void> loginWithEmail(String email, String password) async {
    String userName = email.split('@').first;
    if (userName.isNotEmpty) {
      userName = '${userName[0].toUpperCase()}${userName.substring(1)}';
    } else {
      userName = 'Cinema Viewer';
    }

    if (FirebaseConfig.isFirebaseInitialized) {
      try {
        final auth = FirebaseAuth.instance;
        try {
          await auth.signInWithEmailAndPassword(email: email, password: password);
        } catch (_) {
          await auth.createUserWithEmailAndPassword(email: email, password: password);
        }
      } catch (_) {}
    } else {
      await Future.delayed(const Duration(milliseconds: 300));
    }

    final user = await _mergeAuthUser(
      email: email,
      name: userName,
      photoUrl: _firebasePhotoUrl(),
      createdRoomsCount: _currentUser.createdRoomsCount,
      joinedRoomsCount: _currentUser.joinedRoomsCount,
    );
    setUser(user);
  }

  Future<void> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    String cleanName = name.trim().isNotEmpty ? name.trim() : email.split('@').first;
    if (cleanName.isNotEmpty) {
      cleanName = '${cleanName[0].toUpperCase()}${cleanName.substring(1)}';
    }

    if (FirebaseConfig.isFirebaseInitialized) {
      try {
        final auth = FirebaseAuth.instance;
        try {
          final credential = await auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
          try {
            await credential.user?.updateDisplayName(cleanName);
          } catch (_) {}
        } catch (_) {
          await auth.signInWithEmailAndPassword(email: email.trim(), password: password);
        }
      } catch (_) {}
    } else {
      await Future.delayed(const Duration(milliseconds: 300));
    }

    final user = await _mergeAuthUser(
      email: email,
      name: cleanName,
      photoUrl: _firebasePhotoUrl(),
      createdRoomsCount: 0,
      joinedRoomsCount: 0,
    );
    setUser(user);
  }

  Future<void> loginWithGoogle() async {
    String userName = 'Google Cinema Fan';
    String email = 'user.google@isync.app';

    if (FirebaseConfig.isFirebaseInitialized) {
      try {
        final auth = FirebaseAuth.instance;
        final current = auth.currentUser;
        if (current != null) {
          userName = current.displayName ?? userName;
          email = current.email ?? email;
        }
      } catch (_) {}
    } else {
      await Future.delayed(const Duration(milliseconds: 400));
    }

    final user = await _mergeAuthUser(
      email: email,
      name: userName,
      photoUrl: _firebasePhotoUrl(),
      createdRoomsCount: _currentUser.createdRoomsCount,
      joinedRoomsCount: _currentUser.joinedRoomsCount,
    );
    setUser(user);
  }

  void logout() {
    if (FirebaseConfig.isFirebaseInitialized) {
      try {
        FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    setUser(UserModel.unauthenticated());
  }


  // --- Video Management ---
  Future<void> addUploadedVideo(VideoItem video) async {
    _uploadedVideos.removeWhere((v) => v.id == video.id);
    _uploadedVideos.insert(0, video);
    _uploadedVideosController.add(List.unmodifiable(_uploadedVideos));
    await _persistUploadedVideos();
  }

  Future<void> deleteUploadedVideo(String videoId) async {
    _uploadedVideos.removeWhere((v) => v.id == videoId);
    _uploadedVideosController.add(List.unmodifiable(_uploadedVideos));
    await _persistUploadedVideos();
  }

  // --- Room Code Generation ---
  String generateRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random();
    String code;
    do {
      final suffix = List.generate(4, (_) => chars[random.nextInt(chars.length)]).join();
      code = 'IS$suffix';
    } while (_rooms.containsKey(code));
    return code;
  }

  // --- Room Lifecycle ---
  Stream<CinemaRoom?> getRoomStream(String roomId) {
    _listenToCloudRoom(roomId);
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

  List<CinemaRoom> getAllRooms() => getMyHostedRooms();

  Future<CinemaRoom> createRoom({
    required String roomName,
    required VideoItem video,
    required RoomCapacity capacity,
  }) async {
    final code = generateRoomCode();
    final cleanCode = code.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
    _deletedRoomIds.remove(cleanCode);
    _deletedRoomIds.remove(code);
    unawaited(_persistDeletedRooms());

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
        senderName: 'iSync',
        senderAvatar: '',
        message: 'Welcome to ${room.roomName}! Share the link with friends to watch together.',
        createdAt: DateTime.now(),
      ),
    ];

    await _persistRooms();
    _notifyRoomUpdate(code);
    _notifyAllRooms();

    _sync.broadcast({
      'type': 'room_upsert',
      'roomId': code,
      'room': room.toMap(),
    });

    // Room must exist in the cloud before anyone else can join with the code.
    await _cloudSync.publishRoomState(room);
    _listenToCloudRoom(code);

    return room;
  }

  /// Adds realistic cloud bot participants to join the watch party
  Future<void> addCloudBotParticipants(String roomId, {int count = 2}) async {
    final room = _rooms[roomId];
    if (room == null) return;

    final botPool = [
      {
        'id': 'bot_cinema_ai',
        'name': 'CinemaBot AI 🤖',
        'greeting': 'CinemaBot AI joined via Cloud! Ready for the show 🍿🎬',
      },
      {
        'id': 'bot_movie_buff',
        'name': 'MovieBuff Max 🍿',
        'greeting': 'Hey team! Grabbed my popcorn and soda. Let\'s go! 🔥',
      },
      {
        'id': 'bot_aria_cloud',
        'name': 'Aria Cloud 💫',
        'greeting': 'Audio and video stream synced in 4K! Super hyped 🎉',
      },
      {
        'id': 'bot_elena_star',
        'name': 'Elena Star 🌟',
        'greeting': 'VIP seat reserved! Thanks for hosting this room! ❤️',
      },
    ];

    final updatedMembers = List<RoomMember>.from(room.members);
    int allowedCount = count;
    if (room.capacity == RoomCapacity.two) {
      allowedCount = (2 - updatedMembers.length).clamp(0, count);
    }
    if (allowedCount <= 0) return;

    final botsToAdd = botPool
        .where((b) => !updatedMembers.any((m) => m.userId == b['id']))
        .take(allowedCount)
        .toList();

    for (final b in botsToAdd) {
      updatedMembers.add(
        RoomMember(
          userId: b['id']!,
          name: b['name']!,
          photoUrl: '',
          isHost: false,
          joinedAt: DateTime.now(),
        ),
      );

      _roomChats[roomId]?.add(
        ChatMessage(
          id: 'msg_bot_${DateTime.now().millisecondsSinceEpoch}_${b['id']}',
          senderId: b['id']!,
          senderName: b['name']!,
          senderAvatar: '',
          message: b['greeting']!,
          createdAt: DateTime.now(),
        ),
      );
    }

    _rooms[roomId] = room.copyWith(
      members: updatedMembers,
      updatedAt: DateTime.now(),
    );

    await _persistRooms();
    _notifyRoomUpdate(roomId);
    _notifyAllRooms();
  }

  /// Extracts room code from either a bare code, full invite URL, or full invitation text
  String extractRoomCode(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';

    // 1. Search for ?room=XYZ or &room=XYZ (query parameters in URL, fragment, or pasted invite text)
    final queryMatch = RegExp(r'[?&]room=([A-Za-z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (queryMatch != null) {
      return queryMatch.group(1)!.trim().toUpperCase();
    }

    // 2. Search for path segments like /join/XYZ or /room/XYZ
    final pathMatch = RegExp(r'/(?:join|room)/([A-Za-z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (pathMatch != null) {
      return pathMatch.group(1)!.trim().toUpperCase();
    }

    // 3. Search for room code formatted as IS... or GK... (4 to 8 alphanumeric characters), avoiding app names
    final codeMatches = RegExp(r'\b((?:IS|GK)-?[A-Z0-9]{4,8})\b', caseSensitive: false).allMatches(trimmed);
    for (final m in codeMatches) {
      final code = m.group(1)!.toUpperCase().replaceAll('-', '');
      if (code != 'GKCINEMA' && code != 'ISYNC') {
        return code;
      }
    }

    // 4. Fallback: strip spaces and non-alphanumeric chars
    final clean = trimmed.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    return clean;
  }

  /// Finds a room by code (fuzzy match with or without IS/GK prefix, with or without dashes)
  CinemaRoom? findRoom(String rawRoomCode) {
    final clean = rawRoomCode.trim().toUpperCase().replaceAll(' ', '').replaceAll('-', '');
    if (_rooms.containsKey(clean)) return _rooms[clean];

    // Try with or without IS / GK prefix
    if (clean.startsWith('IS') || clean.startsWith('GK')) {
      for (final r in _rooms.values) {
        final rId = r.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
        if (rId == clean) {
          return r;
        }
      }
      final stripped = clean.substring(2);
      for (final r in _rooms.values) {
        final rId = r.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
        if (rId == stripped || (rId.length > 2 && rId.substring(2) == stripped)) {
          return r;
        }
      }
    } else {
      final withIs = 'IS$clean';
      final withGk = 'GK$clean';
      if (_rooms.containsKey(withIs)) return _rooms[withIs];
      if (_rooms.containsKey(withGk)) return _rooms[withGk];
      for (final r in _rooms.values) {
        final rId = r.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
        if (rId == withIs || rId == withGk || rId == clean) {
          return r;
        }
      }
    }

    // Try matching exact room IDs or room names
    for (final r in _rooms.values) {
      if (r.roomId.toUpperCase() == clean || r.roomName.toUpperCase() == clean) {
        return r;
      }
    }
    return null;
  }

  void resetForTesting() {
    _rooms.clear();
    _roomChats.clear();
  }

  /// PRD Section 11: Room Capacity Enforcement
  /// If the room is full:
  /// "Room is full. The maximum number of viewers has been reached."
  Future<CinemaRoom> joinRoom(String rawRoomCode) async {
    final cleanCode = extractRoomCode(rawRoomCode);
    String targetCode = cleanCode.isNotEmpty ? cleanCode : rawRoomCode.trim().toUpperCase();
    targetCode = targetCode.replaceAll(' ', '').replaceAll('-', '');
    if (!targetCode.startsWith('IS') && !targetCode.startsWith('GK') && targetCode.length <= 6 && targetCode.isNotEmpty) {
      targetCode = 'IS$targetCode';
    }

    // Refresh from local storage in case another tab or window created it
    await _loadPersistedData();

    // 1. Fetch latest state from Cloud and Firebase first (so user always gets current members and status)
    CinemaRoom? room;
    if (targetCode.isNotEmpty) {
      final cloudRoom = await _cloudSync.fetchRoomState(targetCode);
      if (cloudRoom != null) {
        final localRoom = _rooms[cloudRoom.roomId];
        if (localRoom != null && localRoom.memberCount > cloudRoom.memberCount) {
          room = localRoom;
        } else {
          room = cloudRoom;
          _rooms[room.roomId] = room;
          await _persistRooms();
          _notifyRoomUpdate(room.roomId);
          _notifyAllRooms();
        }
      }
    }

    if (room == null && cleanCode.isNotEmpty && cleanCode != targetCode) {
      final cloudRoom = await _cloudSync.fetchRoomState(cleanCode);
      if (cloudRoom != null) {
        room = cloudRoom;
        _rooms[room.roomId] = room;
        await _persistRooms();
        _notifyRoomUpdate(room.roomId);
        _notifyAllRooms();
      }
    }

    // 2. Fallback to local store / memory
    if (room == null && cleanCode.isNotEmpty) {
      room = findRoom(cleanCode);
    }
    room ??= findRoom(targetCode);
    room ??= findRoom(rawRoomCode);

    // 3. Fallback: refresh all active rooms from Firebase directory in case newly posted
    if (room == null) {
      await refreshActiveRooms();
      room = findRoom(targetCode);
      if (room == null && cleanCode.isNotEmpty) {
        room = findRoom(cleanCode);
      }
      room ??= findRoom(rawRoomCode);
    }

    if (room == null) {
      final display = cleanCode.isNotEmpty ? cleanCode : (targetCode.isNotEmpty ? targetCode : rawRoomCode.trim());
      throw Exception('Cinema room "$display" does not exist. Please check your invite link.');
    }

    final code = room.roomId;
    _listenToCloudRoom(code);

    if (room.status == RoomStatus.ended) {
      if (room.hostId == _currentUser.id) {
        // Host is reopening their own room
        room = room.copyWith(status: RoomStatus.waiting, updatedAt: DateTime.now());
        _rooms[code] = room;
        await _persistRooms();
        await _cloudSync.publishRoomState(room);
        _notifyRoomUpdate(code);
        _notifyAllRooms();
      } else {
        throw Exception('This cinema room has ended.');
      }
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
        isHost: room.hostId == _currentUser.id,
        joinedAt: DateTime.now(),
      );

      final updatedMembers = [...room.members, newMember];
      final updatedRoom = room.copyWith(
        members: updatedMembers,
        updatedAt: DateTime.now(),
      );

      _rooms[code] = updatedRoom;
      await _persistRooms();

      // Add system message
      final chatList = _roomChats[code] ?? [];
      final joinMsg = ChatMessage(
        id: 'msg_join_${DateTime.now().millisecondsSinceEpoch}_${_currentUser.id}',
        senderId: 'system',
        senderName: 'iSync',
        senderAvatar: '',
        message: '🍿 ${_currentUser.name} joined the cinema room.',
        createdAt: DateTime.now(),
      );
      chatList.add(joinMsg);

      _notifyChatUpdate(code);
      _notifyRoomUpdate(code);
      _notifyAllRooms();

      // Broadcast room update and join message to all other tabs
      _sync.broadcast({
        'type': 'room_upsert',
        'roomId': code,
        'membershipOnly': true,
        'room': updatedRoom.toMap(),
      });
      _sync.broadcast({
        'type': 'chat_message',
        'roomId': code,
        'chat': joinMsg.toMap(),
      });

      // Members only — a stale join copy must not rewind playback.
      await _cloudSync.publishMembership(updatedRoom);
      unawaited(_cloudSync.broadcastEvent(code, {
        'type': 'chat_message',
        'chat': joinMsg.toMap(),
      }));

      return updatedRoom;
    }

    return room;
  }

  Future<void> leaveRoom(String roomId) async {
    final room = _rooms[roomId];
    if (room == null) return;

    final updatedMembers = room.members.where((m) => m.userId != _currentUser.id).toList();
    // Do not end the room prematurely if other members are watching or host temporarily switches screens
    final isEnded = updatedMembers.isEmpty;
    final updatedRoom = room.copyWith(
      status: isEnded ? RoomStatus.ended : room.status,
      members: updatedMembers,
      updatedAt: DateTime.now(),
    );

    _rooms[roomId] = updatedRoom;
    await _persistRooms();
    _notifyRoomUpdate(roomId);
    _notifyAllRooms();

    _sync.broadcast({
      'type': isEnded ? 'room_ended' : 'room_upsert',
      'roomId': roomId,
      'membershipOnly': !isEnded,
      'room': updatedRoom.toMap(),
    });

    if (isEnded) {
      unawaited(_cloudSync.publishRoomState(updatedRoom));
    } else {
      unawaited(_cloudSync.publishMembership(updatedRoom));
    }
  }

  /// Permanently deletes an active screening room and notifies all participants and dashboards
  Future<void> deleteRoom(String roomId) async {
    final room = findRoom(roomId) ?? _rooms[roomId];
    final key = room?.roomId ?? roomId;
    final cleanId = key.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
    final altCleanId = roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');

    // Add to persistent deleted blacklist
    _deletedRoomIds.add(cleanId);
    _deletedRoomIds.add(altCleanId);
    _deletedRoomIds.add(key);
    _deletedRoomIds.add(roomId);
    if (cleanId.startsWith('GK')) {
      _deletedRoomIds.add(cleanId.substring(2));
    }
    await _persistDeletedRooms();

    if (room != null) {
      final ended = room.copyWith(status: RoomStatus.ended);
      _rooms[key] = ended;
      _rooms[roomId] = ended;
      _notifyRoomUpdate(key);
      if (roomId != key) _notifyRoomUpdate(roomId);
    }

    _rooms.remove(key);
    _rooms.remove(roomId);
    _rooms.remove(cleanId);
    _roomChats.remove(key);
    _roomChats.remove(roomId);

    await _persistRooms();
    _notifyAllRooms();

    _sync.broadcast({
      'type': 'room_removed',
      'roomId': key,
    });

    await _cloudSync.deleteRoom(key);
  }

  Future<void> startMovie(String roomId) async {
    final room = findRoom(roomId) ?? _rooms[roomId];
    if (room == null) return;
    final key = room.roomId;

    final updatedRoom = room.copyWith(
      status: RoomStatus.playing,
      playbackState: PlaybackStatus.playing,
      updatedAt: DateTime.now(),
    );

    _rooms[key] = updatedRoom;
    _rooms[roomId] = updatedRoom;
    await _persistRooms();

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

    _notifyRoomUpdate(key);
    if (roomId != key) _notifyRoomUpdate(roomId);
    _notifyAllRooms();

    _sync.broadcast({
      'type': 'room_upsert',
      'roomId': key,
      'room': updatedRoom.toMap(),
    });

    await _cloudSync.publishRoomState(updatedRoom);
    unawaited(_cloudSync.broadcastEvent(key, {
      'type': 'room_state',
      'room': updatedRoom.toMap(),
    }));
    unawaited(_cloudSync.broadcastEvent(key, {
      'type': 'playback_sync',
      'isPlaying': true,
      'position': updatedRoom.playbackPositionSeconds,
      'sentAt': DateTime.now().millisecondsSinceEpoch,
    }));
  }

  // --- Playback Sync ---
  Future<void> updatePlaybackState({
    required String roomId,
    required PlaybackStatus playbackState,
    required double positionSeconds,
  }) async {
    final room = findRoom(roomId) ?? _rooms[roomId];
    if (room == null) return;
    final key = room.roomId;

    final updatedRoom = room.copyWith(
      playbackState: playbackState,
      playbackPositionSeconds: positionSeconds,
      updatedAt: DateTime.now(),
    );

    _rooms[key] = updatedRoom;
    _rooms[roomId] = updatedRoom;
    _notifyRoomUpdate(key);
    if (roomId != key) _notifyRoomUpdate(roomId);

    final sentAt = DateTime.now().millisecondsSinceEpoch;
    _lastPlaybackEventMs[key] = sentAt;
    _sync.broadcast({
      'type': 'playback_sync',
      'roomId': key,
      'isPlaying': playbackState == PlaybackStatus.playing,
      'position': positionSeconds,
      'sentAt': sentAt,
    });

    unawaited(_cloudSync.broadcastEvent(key, {
      'type': 'playback_sync',
      'isPlaying': playbackState == PlaybackStatus.playing,
      'position': positionSeconds,
      'sentAt': sentAt,
    }));
  }

  Future<void> updateRoomVideo({
    required String roomId,
    required VideoItem video,
  }) async {
    final room = findRoom(roomId) ?? _rooms[roomId];
    if (room == null) return;
    final key = room.roomId;

    final updatedRoom = room.copyWith(
      video: video,
      playbackPositionSeconds: 0.0,
      playbackState: PlaybackStatus.playing,
      updatedAt: DateTime.now(),
    );
    _rooms[key] = updatedRoom;
    _rooms[roomId] = updatedRoom;
    _notifyRoomUpdate(key);
    if (roomId != key) _notifyRoomUpdate(roomId);
    _notifyAllRooms();
    await _persistRooms();

    _sync.broadcast({
      'type': 'video_update',
      'roomId': key,
      'video': video.toMap(),
    });

    unawaited(_cloudSync.publishRoomState(updatedRoom));
    unawaited(_cloudSync.broadcastEvent(key, {
      'type': 'room_state',
      'room': updatedRoom.toMap(),
    }));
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

  List<ChatMessage> getRoomChat(String roomId) => List.unmodifiable(_roomChats[roomId] ?? []);

  void sendChatMessage(
    String roomId,
    String text, {
    String? replyToMessageId,
    String? replyToSenderName,
    String? replyToText,
  }) {
    if (text.trim().isEmpty) return;
    final messages = _roomChats.putIfAbsent(roomId, () => []);
    final msg = ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}_${_currentUser.id}',
      senderId: _currentUser.id,
      senderName: _currentUser.name,
      senderAvatar: _currentUser.photoUrl,
      message: text.trim(),
      createdAt: DateTime.now(),
      replyToMessageId: replyToMessageId,
      replyToSenderName: replyToSenderName,
      replyToText: replyToText,
    );
    messages.add(msg);
    _notifyChatUpdate(roomId);

    _sync.broadcast({
      'type': 'chat_message',
      'roomId': roomId,
      'chat': msg.toMap(),
    });

    unawaited(_cloudSync.broadcastEvent(roomId, {
      'type': 'chat_message',
      'chat': msg.toMap(),
    }));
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
      id: 'rx_${DateTime.now().millisecondsSinceEpoch}_${_currentUser.id}',
      userId: _currentUser.id,
      userName: _currentUser.name,
      emoji: emoji,
      createdAt: DateTime.now(),
    );

    if (!_roomReactionControllers.containsKey(roomId)) {
      _roomReactionControllers[roomId] = StreamController<ReactionItem>.broadcast();
    }
    _roomReactionControllers[roomId]?.add(reaction);

    _sync.broadcast({
      'type': 'reaction',
      'roomId': roomId,
      'reaction': reaction.toMap(),
    });

    unawaited(_cloudSync.broadcastEvent(roomId, {
      'type': 'reaction',
      'reaction': reaction.toMap(),
    }));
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
    _allRoomsController.add(getMyHostedRooms());
  }
}
