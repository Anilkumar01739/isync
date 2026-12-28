import 'dart:math';
import 'package:flutter/foundation.dart';

enum VideoSourceType { upload, stream, googleDrive, youtube }

enum RoomCapacity {
  two(2, '2 People'),
  three(3, '3 People'),
  five(5, '5 People'),
  unlimited(-1, 'Unlimited');

  final int maxCount;
  final String label;
  const RoomCapacity(this.maxCount, this.label);

  static RoomCapacity fromString(String val) {
    if (val == '2') return RoomCapacity.two;
    if (val == '3') return RoomCapacity.three;
    if (val == '5') return RoomCapacity.five;
    return RoomCapacity.unlimited;
  }

  String toStorageString() {
    switch (this) {
      case RoomCapacity.two:
        return '2';
      case RoomCapacity.three:
        return '3';
      case RoomCapacity.five:
        return '5';
      case RoomCapacity.unlimited:
        return 'unlimited';
    }
  }
}

enum RoomStatus { waiting, playing, ended }

enum PlaybackStatus { playing, paused }

@immutable
class UserModel {
  final String id;
  final String name;
  final String email;
  final String photoUrl;
  final DateTime createdAt;
  final int createdRoomsCount;
  final int joinedRoomsCount;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.createdAt,
    this.createdRoomsCount = 0,
    this.joinedRoomsCount = 0,
  });

  /// Public iSync member code, e.g. ISYNC-K7M2-9X4Q
  static String generateISyncMemberId() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random();
    String segment(int len) =>
        List.generate(len, (_) => chars[rand.nextInt(chars.length)]).join();
    return 'ISYNC-${segment(4)}-${segment(4)}';
  }

  String get isyncMemberId => id;

  /// Drops stock / placeholder avatars — user chooses their own photo in Profile.
  static String sanitizePhotoUrl(String url) {
    final t = url.trim();
    if (t.isEmpty) return '';
    if (t.contains('images.unsplash.com')) return '';
    return t;
  }

  /// Logged-out placeholder — not shown in profile; sign-in required to use the app.
  factory UserModel.unauthenticated() {
    return UserModel(
      id: '',
      name: '',
      email: '',
      photoUrl: '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
      createdRoomsCount: 0,
      joinedRoomsCount: 0,
    );
  }

  /// True when the user completed email / Google sign-in (not a legacy guest session).
  bool get isAuthenticated {
    if (id.isEmpty || email.trim().isEmpty) return false;
    return !isLegacyGuestAccount;
  }

  /// Older builds allowed anonymous guest preview accounts — treat as signed out.
  bool get isLegacyGuestAccount {
    if (id.startsWith('guest_') || id == 'user_cinema_guest') return true;
    if (name.startsWith('Guest ') || name == 'Cinema Guest') return true;
    final local = email.split('@').first;
    if (email.endsWith('@isync.app') && local == id) return true;
    return false;
  }

  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    String? photoUrl,
    DateTime? createdAt,
    int? createdRoomsCount,
    int? joinedRoomsCount,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      photoUrl: photoUrl ?? this.photoUrl,
      createdAt: createdAt ?? this.createdAt,
      createdRoomsCount: createdRoomsCount ?? this.createdRoomsCount,
      joinedRoomsCount: joinedRoomsCount ?? this.joinedRoomsCount,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'photoUrl': photoUrl,
      'createdAt': createdAt.toIso8601String(),
      'createdRoomsCount': createdRoomsCount,
      'joinedRoomsCount': joinedRoomsCount,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] ?? '',
      name: map['name'] ?? 'Viewer',
      email: map['email'] ?? '',
      photoUrl: sanitizePhotoUrl(map['photoUrl']?.toString() ?? ''),
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      createdRoomsCount: map['createdRoomsCount'] ?? 0,
      joinedRoomsCount: map['joinedRoomsCount'] ?? 0,
    );
  }
}

@immutable
class VideoItem {
  final String id;
  final String ownerId;
  final String title;
  final String thumbnail;
  final Duration duration;
  final VideoSourceType sourceType;
  final String? storagePath;
  final String? videoUrl;
  final String channelName;
  final int? fileSizeBytes;
  final DateTime createdAt;
  final String category;
  final String qualityTag;

  const VideoItem({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.thumbnail,
    required this.duration,
    required this.sourceType,
    this.storagePath,
    this.videoUrl,
    this.channelName = 'iSync',
    this.fileSizeBytes,
    required this.createdAt,
    this.category = 'General',
    this.qualityTag = 'HD',
  });

  String get formattedDuration {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedSize {
    if (fileSizeBytes == null || fileSizeBytes == 0) return 'Online Stream';
    final mb = fileSizeBytes! / (1024 * 1024);
    if (mb >= 1000) {
      return '${(mb / 1024).toStringAsFixed(1)} GB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'ownerId': ownerId,
      'title': title,
      'thumbnail': thumbnail,
      'durationMs': duration.inMilliseconds,
      'sourceType': sourceType.name,
      'storagePath': storagePath,
      'videoUrl': videoUrl,
      'channelName': channelName,
      'fileSizeBytes': fileSizeBytes,
      'createdAt': createdAt.toIso8601String(),
      'category': category,
      'qualityTag': qualityTag,
    };
  }

  VideoItem copyWith({
    String? id,
    String? ownerId,
    String? title,
    String? thumbnail,
    Duration? duration,
    VideoSourceType? sourceType,
    String? storagePath,
    String? videoUrl,
    String? channelName,
    int? fileSizeBytes,
    DateTime? createdAt,
    String? category,
    String? qualityTag,
  }) {
    return VideoItem(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      title: title ?? this.title,
      thumbnail: thumbnail ?? this.thumbnail,
      duration: duration ?? this.duration,
      sourceType: sourceType ?? this.sourceType,
      storagePath: storagePath ?? this.storagePath,
      videoUrl: videoUrl ?? this.videoUrl,
      channelName: channelName ?? this.channelName,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      createdAt: createdAt ?? this.createdAt,
      category: category ?? this.category,
      qualityTag: qualityTag ?? this.qualityTag,
    );
  }

  factory VideoItem.fromMap(Map<String, dynamic> map) {
    return VideoItem(
      id: map['id']?.toString() ?? '',
      ownerId: map['ownerId']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Untitled Video',
      thumbnail: map['thumbnail']?.toString() ?? '',
      duration: Duration(milliseconds: (map['durationMs'] as num?)?.toInt() ?? 0),
      sourceType: map['sourceType'] == 'youtube'
          ? VideoSourceType.youtube
          : (map['sourceType'] == 'googleDrive'
              ? VideoSourceType.googleDrive
              : (map['sourceType'] == 'stream' ? VideoSourceType.stream : VideoSourceType.upload)),
      storagePath: map['storagePath']?.toString(),
      videoUrl: map['videoUrl']?.toString(),
      channelName: map['channelName']?.toString() ?? 'iSync',
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt(),
      createdAt: _parseDateTime(map['createdAt']),
      category: map['category']?.toString() ?? 'General',
      qualityTag: map['qualityTag']?.toString() ?? 'HD',
    );
  }
}

DateTime _parseDateTime(dynamic val) {
  if (val == null) return DateTime.now();
  if (val is DateTime) return val;
  if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
  if (val is num) return DateTime.fromMillisecondsSinceEpoch(val.toInt());
  if (val is String) {
    final asInt = int.tryParse(val);
    if (asInt != null && val.length >= 10 && !val.contains('-')) {
      return DateTime.fromMillisecondsSinceEpoch(asInt);
    }
    return DateTime.tryParse(val) ?? DateTime.now();
  }
  return DateTime.now();
}

@immutable
class RoomMember {
  final String userId;
  final String name;
  final String photoUrl;
  final bool isHost;
  final DateTime joinedAt;
  final bool isOnline;

  const RoomMember({
    required this.userId,
    required this.name,
    required this.photoUrl,
    required this.isHost,
    required this.joinedAt,
    this.isOnline = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name,
      'photoUrl': photoUrl,
      'isHost': isHost,
      'joinedAt': joinedAt.toIso8601String(),
      'isOnline': isOnline,
    };
  }

  factory RoomMember.fromMap(Map<String, dynamic> map) {
    return RoomMember(
      userId: map['userId']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Viewer',
      photoUrl: map['photoUrl']?.toString() ?? '',
      isHost: map['isHost'] == true || map['isHost']?.toString() == 'true',
      joinedAt: _parseDateTime(map['joinedAt']),
      isOnline: map['isOnline'] != false && map['isOnline']?.toString() != 'false',
    );
  }
}

@immutable
class CinemaRoom {
  final String roomId; // e.g. "GK8X29"
  final String roomName;
  final String hostId;
  final String hostName;
  final VideoItem video;
  final RoomCapacity capacity;
  final RoomStatus status;
  final PlaybackStatus playbackState;
  final double playbackPositionSeconds;
  final DateTime updatedAt;
  final DateTime createdAt;
  final List<RoomMember> members;

  const CinemaRoom({
    required this.roomId,
    required this.roomName,
    required this.hostId,
    required this.hostName,
    required this.video,
    required this.capacity,
    this.status = RoomStatus.waiting,
    this.playbackState = PlaybackStatus.paused,
    this.playbackPositionSeconds = 0.0,
    required this.updatedAt,
    required this.createdAt,
    this.members = const [],
  });

  int get memberCount => members.length;

  bool get isFull {
    if (capacity == RoomCapacity.unlimited) return false;
    return members.length >= capacity.maxCount;
  }

  /// Generates a professional sharable room joining link for web or mobile
  String get inviteLink {
    if (kIsWeb) {
      try {
        final origin = Uri.base.origin;
        if (origin.isNotEmpty && origin != 'null') {
          return '$origin/?room=$roomId';
        }
      } catch (_) {}
    }
    return 'https://isync.web.app/join?room=$roomId';
  }

  /// Professional VIP Cinema Invitation text
  String get shareInvitationText {
    return '🎬 iSync VIP WATCH PASS\n'
        'You are invited to join "$roomName" hosted by $hostName!\n'
        '🍿 Video: ${video.title}\n\n'
        '👉 Click to Join iSync Cinema Room Instantly:\n$inviteLink';
  }

  CinemaRoom copyWith({
    String? roomId,
    String? roomName,
    String? hostId,
    String? hostName,
    VideoItem? video,
    RoomCapacity? capacity,
    RoomStatus? status,
    PlaybackStatus? playbackState,
    double? playbackPositionSeconds,
    DateTime? updatedAt,
    DateTime? createdAt,
    List<RoomMember>? members,
  }) {
    return CinemaRoom(
      roomId: roomId ?? this.roomId,
      roomName: roomName ?? this.roomName,
      hostId: hostId ?? this.hostId,
      hostName: hostName ?? this.hostName,
      video: video ?? this.video,
      capacity: capacity ?? this.capacity,
      status: status ?? this.status,
      playbackState: playbackState ?? this.playbackState,
      playbackPositionSeconds:
          playbackPositionSeconds ?? this.playbackPositionSeconds,
      updatedAt: updatedAt ?? this.updatedAt,
      createdAt: createdAt ?? this.createdAt,
      members: members ?? this.members,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'roomId': roomId,
      'roomName': roomName,
      'hostId': hostId,
      'hostName': hostName,
      'video': video.toMap(),
      'capacity': capacity.name,
      'status': status.name,
      'playbackState': playbackState.name,
      'playbackPositionSeconds': playbackPositionSeconds,
      'updatedAt': updatedAt.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'members': members.map((m) => m.toMap()).toList(),
    };
  }

  factory CinemaRoom.fromMap(Map<String, dynamic> map) {
    return CinemaRoom(
      roomId: map['roomId']?.toString() ?? '',
      roomName: map['roomName']?.toString() ?? 'Cinema Room',
      hostId: map['hostId']?.toString() ?? '',
      hostName: map['hostName']?.toString() ?? 'Host',
      video: map['video'] != null && map['video'] is Map
          ? VideoItem.fromMap(Map<String, dynamic>.from(map['video'] as Map))
          : VideoItem(
              id: 'vid_default',
              ownerId: 'system',
              title: 'Cinema Stream',
              thumbnail: '',
              duration: const Duration(minutes: 10),
              sourceType: VideoSourceType.upload,
              videoUrl: null,
              createdAt: DateTime.now(),
            ),
      capacity: RoomCapacity.values.firstWhere(
        (c) => c.name == map['capacity'],
        orElse: () => RoomCapacity.unlimited,
      ),
      status: RoomStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => RoomStatus.waiting,
      ),
      playbackState: PlaybackStatus.values.firstWhere(
        (p) => p.name == map['playbackState'],
        orElse: () => PlaybackStatus.paused,
      ),
      playbackPositionSeconds:
          (map['playbackPositionSeconds'] as num?)?.toDouble() ?? 0.0,
      updatedAt: _parseDateTime(map['updatedAt']),
      createdAt: _parseDateTime(map['createdAt']),
      members: () {
        final raw = map['members'];
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((m) => RoomMember.fromMap(Map<String, dynamic>.from(m)))
              .toList();
        } else if (raw is Map) {
          return raw.values
              .whereType<Map>()
              .map((m) => RoomMember.fromMap(Map<String, dynamic>.from(m)))
              .toList();
        }
        return <RoomMember>[];
      }(),
    );
  }
}

@immutable
class ChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String senderAvatar;
  final String message;
  final DateTime createdAt;
  final String? replyToMessageId;
  final String? replyToSenderName;
  final String? replyToText;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderAvatar,
    required this.message,
    required this.createdAt,
    this.replyToMessageId,
    this.replyToSenderName,
    this.replyToText,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'senderId': senderId,
      'senderName': senderName,
      'senderAvatar': senderAvatar,
      'message': message,
      'createdAt': createdAt.toIso8601String(),
      if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
      if (replyToSenderName != null) 'replyToSenderName': replyToSenderName,
      if (replyToText != null) 'replyToText': replyToText,
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id']?.toString() ?? '',
      senderId: map['senderId']?.toString() ?? '',
      senderName: map['senderName']?.toString() ?? 'Viewer',
      senderAvatar: map['senderAvatar']?.toString() ?? '',
      message: map['message']?.toString() ?? '',
      createdAt: _parseDateTime(map['createdAt']),
      replyToMessageId: map['replyToMessageId']?.toString(),
      replyToSenderName: map['replyToSenderName']?.toString(),
      replyToText: map['replyToText']?.toString(),
    );
  }
}

@immutable
class ReactionItem {
  final String id;
  final String userId;
  final String userName;
  final String emoji;
  final DateTime createdAt;

  const ReactionItem({
    required this.id,
    required this.userId,
    required this.userName,
    required this.emoji,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'userName': userName,
      'emoji': emoji,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory ReactionItem.fromMap(Map<String, dynamic> map) {
    return ReactionItem(
      id: map['id']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      userName: map['userName']?.toString() ?? 'Viewer',
      emoji: map['emoji']?.toString() ?? '🍿',
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}

@immutable
class WatchHistoryItem {
  final String id;
  final String userId;
  final String roomName;
  final String roomId;
  final VideoItem video;
  final double stoppedPositionSeconds;
  final DateTime watchedAt;

  const WatchHistoryItem({
    required this.id,
    required this.userId,
    required this.roomName,
    required this.roomId,
    required this.video,
    required this.stoppedPositionSeconds,
    required this.watchedAt,
  });
}
