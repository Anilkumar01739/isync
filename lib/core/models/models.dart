import 'package:flutter/foundation.dart';

enum VideoSourceType { upload, youtube }

enum RoomCapacity {
  two(2, '2 People'),
  three(3, '3 People'),
  unlimited(-1, 'Unlimited');

  final int maxCount;
  final String label;
  const RoomCapacity(this.maxCount, this.label);

  static RoomCapacity fromString(String val) {
    if (val == '2') return RoomCapacity.two;
    if (val == '3') return RoomCapacity.three;
    return RoomCapacity.unlimited;
  }

  String toStorageString() {
    switch (this) {
      case RoomCapacity.two:
        return '2';
      case RoomCapacity.three:
        return '3';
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
      photoUrl: map['photoUrl'] ?? '',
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
  final String? youtubeVideoId;
  final String channelName;
  final int? fileSizeBytes;
  final DateTime createdAt;

  const VideoItem({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.thumbnail,
    required this.duration,
    required this.sourceType,
    this.storagePath,
    this.videoUrl,
    this.youtubeVideoId,
    this.channelName = 'GK Cinema',
    this.fileSizeBytes,
    required this.createdAt,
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
      'youtubeVideoId': youtubeVideoId,
      'channelName': channelName,
      'fileSizeBytes': fileSizeBytes,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory VideoItem.fromMap(Map<String, dynamic> map) {
    return VideoItem(
      id: map['id'] ?? '',
      ownerId: map['ownerId'] ?? '',
      title: map['title'] ?? 'Untitled Video',
      thumbnail: map['thumbnail'] ?? '',
      duration: Duration(milliseconds: map['durationMs'] ?? 0),
      sourceType: map['sourceType'] == 'youtube'
          ? VideoSourceType.youtube
          : VideoSourceType.upload,
      storagePath: map['storagePath'],
      videoUrl: map['videoUrl'],
      youtubeVideoId: map['youtubeVideoId'],
      channelName: map['channelName'] ?? 'GK Cinema',
      fileSizeBytes: map['fileSizeBytes'],
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
    );
  }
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
      userId: map['userId'] ?? '',
      name: map['name'] ?? 'Viewer',
      photoUrl: map['photoUrl'] ?? '',
      isHost: map['isHost'] ?? false,
      joinedAt: map['joinedAt'] != null
          ? DateTime.tryParse(map['joinedAt']) ?? DateTime.now()
          : DateTime.now(),
      isOnline: map['isOnline'] ?? true,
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
}

@immutable
class ChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String senderAvatar;
  final String message;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderAvatar,
    required this.message,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'senderId': senderId,
      'senderName': senderName,
      'senderAvatar': senderAvatar,
      'message': message,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] ?? '',
      senderId: map['senderId'] ?? '',
      senderName: map['senderName'] ?? 'Viewer',
      senderAvatar: map['senderAvatar'] ?? '',
      message: map['message'] ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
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
