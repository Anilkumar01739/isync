import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../models/models.dart';
import '../../../firebase_options.dart';

class CloudRoomSync {
  CloudRoomSync._internal();
  static final CloudRoomSync instance = CloudRoomSync._internal();

  static const String _ntfyBase = 'https://ntfy.sh';
  static const String _topicPrefix = 'gk_cinema_room_';
  static const String _directoryTopic = 'gk_cinema_public_active_rooms';

  // Firebase Realtime Database URL
  String get _firebaseDbUrl {
    try {
      final dbUrl = DefaultFirebaseOptions.currentPlatform.databaseURL;
      if (dbUrl != null && dbUrl.isNotEmpty) {
        return dbUrl.endsWith('/') ? dbUrl.substring(0, dbUrl.length - 1) : dbUrl;
      }
    } catch (_) {}
    return 'https://insightflow-rj011-default-rtdb.firebaseio.com';
  }

  final Map<String, StreamController<Map<String, dynamic>>> _roomEventControllers = {};
  final Map<String, Set<String>> _processedMessageIds = {};
  final Map<String, Timer> _pollingTimers = {};

  String _roomTopic(String roomId) => '$_topicPrefix${roomId.trim().toLowerCase()}';

  // ---------------------------------------------------------------------------
  // 1. PUBLISH ROOM STATE
  // ---------------------------------------------------------------------------
  // ---------------------------------------------------------------------------
  /// Publishes room state to Firebase RTDB and the global Cloud Pub/Sub
  Future<void> publishRoomState(CinemaRoom room) async {
    final cleanId = room.roomId.trim().toUpperCase();
    final topic = _roomTopic(cleanId);
    final roomMap = room.toMap();
    final now = DateTime.now().millisecondsSinceEpoch;

    // 1. PRIMARY & INSTANT: Direct write to Firebase Realtime Database FIRST
    try {
      final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId.json');
      await http.patch(
        rtdbUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(roomMap),
      ).timeout(const Duration(seconds: 4));
    } catch (e) {
      if (kDebugMode) print('Firebase room sync error: $e');
    }

    // 2. Secondary fallback / relay to ntfy (backgrounded with 1.5s timeout, NEVER block Firebase)
    unawaited(() async {
      try {
        final eventPayload = jsonEncode({
          'type': 'room_state',
          'roomId': cleanId,
          'room': roomMap,
          'timestamp': now,
        });
        await http.post(
          Uri.parse('$_ntfyBase/$topic'),
          headers: {
            'Title': 'iSync Room State',
            'Content-Type': 'application/json',
            'Priority': 'default',
          },
          body: eventPayload,
        ).timeout(const Duration(milliseconds: 1500));

        final directoryPayload = jsonEncode({
          'type': room.status == RoomStatus.ended ? 'room_removed' : 'room_state',
          'roomId': cleanId,
          'room': roomMap,
          'timestamp': now,
        });
        await http.post(
          Uri.parse('$_ntfyBase/$_directoryTopic'),
          headers: {
            'Title': 'iSync Active Room',
            'Content-Type': 'application/json',
          },
          body: directoryPayload,
        ).timeout(const Duration(milliseconds: 1500));
      } catch (_) {}
    }());
  }

  /// Member join/leave only. Does not write playback position or play/pause,
  /// so a late join cannot rewind everyone else's movie.
  Future<void> publishMembership(CinemaRoom room) async {
    final cleanId = room.roomId.trim().toUpperCase();
    final topic = _roomTopic(cleanId);
    final now = DateTime.now();
    final patch = {
      'members': room.members.map((m) => m.toMap()).toList(),
      'updatedAt': now.toIso8601String(),
      'status': room.status.name,
    };

    try {
      final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId.json');
      await http.patch(
        rtdbUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(patch),
      ).timeout(const Duration(seconds: 4));
    } catch (e) {
      if (kDebugMode) print('Firebase membership sync error: $e');
    }

    unawaited(() async {
      try {
        final eventPayload = jsonEncode({
          'type': 'room_state',
          'membershipOnly': true,
          'roomId': cleanId,
          'room': room.toMap(),
          'timestamp': now.millisecondsSinceEpoch,
        });
        await http.post(
          Uri.parse('$_ntfyBase/$topic'),
          headers: {
            'Title': 'iSync Room Members',
            'Content-Type': 'application/json',
          },
          body: eventPayload,
        ).timeout(const Duration(milliseconds: 1500));
      } catch (_) {}
    }());
  }

  /// Permanently ends and deletes a room from Firebase Realtime Database and Cloud directory
  Future<void> deleteRoom(String roomId) async {
    final cleanId = roomId.trim().toUpperCase().replaceAll(' ', '').replaceAll('-', '');
    final rawId = roomId.trim();
    final topic = _roomTopic(cleanId);
    final now = DateTime.now().millisecondsSinceEpoch;

    // 1. Mark status as ended and delete from Firebase Realtime Database across all possible keys
    try {
      final keysToDelete = <String>{
        rawId,
        cleanId,
        if (cleanId.startsWith('GK')) cleanId.substring(2),
        if (cleanId.length > 2) '${cleanId.substring(0, 2)}-${cleanId.substring(2)}',
      };

      for (final key in keysToDelete) {
        if (key.isEmpty) continue;
        final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms/$key.json');
        try {
          await http.patch(
            rtdbUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'status': 'ended',
              'updatedAt': DateTime.now().toIso8601String(),
            }),
          ).timeout(const Duration(seconds: 2));

          await http.delete(rtdbUri).timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
    } catch (e) {
      if (kDebugMode) print('Firebase room delete error: $e');
    }

    // 2. Broadcast room_removed event to ntfy / global directory
    unawaited(() async {
      try {
        final payload = jsonEncode({
          'type': 'room_removed',
          'roomId': cleanId,
          'room': {
            'roomId': cleanId,
            'status': 'ended',
          },
          'timestamp': now,
        });
        await http.post(
          Uri.parse('$_ntfyBase/$topic'),
          headers: {'Content-Type': 'application/json'},
          body: payload,
        ).timeout(const Duration(milliseconds: 1500));

        await http.post(
          Uri.parse('$_ntfyBase/$_directoryTopic'),
          headers: {'Content-Type': 'application/json'},
          body: payload,
        ).timeout(const Duration(milliseconds: 1500));
      } catch (_) {}
    }());

    // 3. Notify local subscriber stream
    if (_roomEventControllers.containsKey(cleanId)) {
      _roomEventControllers[cleanId]?.add({
        'type': 'room_removed',
        'roomId': cleanId,
      });
    }
    if (_roomEventControllers.containsKey(rawId)) {
      _roomEventControllers[rawId]?.add({
        'type': 'room_removed',
        'roomId': rawId,
      });
    }
  }

  // ---------------------------------------------------------------------------
  // 2. BROADCAST IN-ROOM EVENT (chat, reactions, playback sync, etc.)
  // ---------------------------------------------------------------------------
  Future<void> broadcastEvent(String roomId, Map<String, dynamic> event) async {
    final cleanId = roomId.trim().toUpperCase();
    final now = DateTime.now().millisecondsSinceEpoch;

    // 1. Primary write to Firebase Realtime Database
    try {
      final type = event['type'] as String?;
      if (type == 'chat_message' && event['chat'] != null) {
        final chatUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId/chats.json');
        await http.post(
          chatUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(event['chat']),
        ).timeout(const Duration(seconds: 3));
      } else if (type == 'playback_sync') {
        final pbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId/playback.json');
        await http.patch(
          pbUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'isPlaying': event['isPlaying'],
            'position': event['position'],
            'updatedAt': now,
          }),
        ).timeout(const Duration(seconds: 3));

        final roomPbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId.json');
        await http.patch(
          roomPbUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'playbackState': event['isPlaying'] == true ? 'playing' : 'paused',
            'playbackPositionSeconds': event['position'],
            'updatedAt': DateTime.now().toIso8601String(),
          }),
        ).timeout(const Duration(seconds: 3));
      } else if (type == 'reaction' && event['reaction'] != null) {
        final rxUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId/reactions.json');
        await http.post(
          rxUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(event['reaction']),
        ).timeout(const Duration(seconds: 3));
      } else if (type == 'room_state' && event['room'] != null) {
        final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId.json');
        await http.patch(
          rtdbUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(event['room']),
        ).timeout(const Duration(seconds: 3));
      }
    } catch (_) {}

    // 2. Secondary relay (backgrounded with 1.5s timeout)
    unawaited(() async {
      try {
        final topic = _roomTopic(cleanId);
        final payload = jsonEncode({
          ...event,
          'roomId': cleanId,
          'timestamp': now,
        });
        await http.post(
          Uri.parse('$_ntfyBase/$topic'),
          headers: {
            'Title': 'iSync Event',
            'Content-Type': 'application/json',
          },
          body: payload,
        ).timeout(const Duration(milliseconds: 1500));
      } catch (_) {}
    }());
  }

  // ---------------------------------------------------------------------------
  // 3. FETCH SINGLE ROOM STATE
  // ---------------------------------------------------------------------------
  Future<CinemaRoom?> fetchRoomState(String roomId) async {
    String cleanId = roomId.trim().toUpperCase().replaceAll(' ', '').replaceAll('-', '');
    if (!cleanId.startsWith('IS') && !cleanId.startsWith('GK') && cleanId.length <= 6 && cleanId.isNotEmpty) {
      cleanId = 'IS$cleanId';
    }

    // 1. Try Firebase Realtime Database first (robust, fast)
    try {
      final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId.json');
      final res = await http.get(rtdbUri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200 && res.body.isNotEmpty && res.body != 'null') {
        final data = jsonDecode(res.body);
        if (data is Map) {
          final mapData = Map<String, dynamic>.from(data);
          if (mapData['roomId'] == null || (mapData['roomId'] as String).isEmpty) {
            mapData['roomId'] = cleanId;
          }
          if (mapData['roomName'] != null || mapData['hostId'] != null) {
            return CinemaRoom.fromMap(mapData);
          }
        }
      }
    } catch (e) {
      if (kDebugMode) print('fetchRoomState error: $e');
    }

    // 2. Try alternate key without IS / GK prefix in Firebase
    if (cleanId.startsWith('IS') || cleanId.startsWith('GK')) {
      final altCode = cleanId.substring(2);
      if (altCode.isNotEmpty) {
        try {
          final altUri = Uri.parse('$_firebaseDbUrl/rooms/$altCode.json');
          final res = await http.get(altUri).timeout(const Duration(seconds: 3));
          if (res.statusCode == 200 && res.body.isNotEmpty && res.body != 'null') {
            final data = jsonDecode(res.body);
            if (data is Map) {
              final mapData = Map<String, dynamic>.from(data);
              mapData['roomId'] = cleanId;
              return CinemaRoom.fromMap(mapData);
            }
          }
        } catch (_) {}
      }
    }

    // 3. Fallback to Cloud Relay
    try {
      final topic = _roomTopic(cleanId);
      final url = '$_ntfyBase/$topic/json?poll=1&since=all';
      final response = await http.get(Uri.parse(url)).timeout(const Duration(milliseconds: 1500));

      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final lines = response.body.split('\n');
        CinemaRoom? latestRoom;

        for (final line in lines) {
          if (line.trim().isEmpty) continue;
          try {
            final parsed = jsonDecode(line.trim());
            if (parsed is Map && parsed.containsKey('message')) {
              final rawMsg = parsed['message'];
              final data = rawMsg is String ? jsonDecode(rawMsg) : rawMsg;
              if (data is Map && data['type'] == 'room_state' && data['room'] != null) {
                final rData = Map<String, dynamic>.from(data['room']);
                if (rData['roomId'] == null || (rData['roomId'] as String).isEmpty) {
                  rData['roomId'] = cleanId;
                }
                final room = CinemaRoom.fromMap(rData);
                latestRoom = room;
              }
            }
          } catch (_) {}
        }
        return latestRoom;
      }
    } catch (_) {}

    return null;
  }

  // ---------------------------------------------------------------------------
  // 4. FETCH ALL ACTIVE ROOMS (FOR GLOBAL DISCOVERY ACROSS ALL DEVICES)
  // ---------------------------------------------------------------------------
  Future<List<CinemaRoom>> fetchActiveRooms() async {
    final Map<String, CinemaRoom> roomsMap = {};

    // 1. Try Firebase Realtime Database
    try {
      final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms.json');
      final res = await http.get(rtdbUri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200 && res.body.isNotEmpty && res.body != 'null') {
        final data = jsonDecode(res.body);
        if (data is Map) {
          data.forEach((key, val) {
            if (val is Map) {
              try {
                final mapData = Map<String, dynamic>.from(val);
                if (mapData['roomId'] == null || (mapData['roomId'] as String).isEmpty) {
                  mapData['roomId'] = key.toString();
                }
                if (mapData['roomName'] != null || mapData['hostId'] != null) {
                  final room = CinemaRoom.fromMap(mapData);
                  if (room.roomId.isNotEmpty && room.status != RoomStatus.ended) {
                    roomsMap[room.roomId] = room;
                  }
                }
              } catch (_) {}
            }
          });
        }
      }
    } catch (_) {}

    // 2. Fetch from Cloud Directory topic (always up-to-date across all users)
    try {
      final url = '$_ntfyBase/$_directoryTopic/json?poll=1&since=all';
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final lines = response.body.split('\n');
        final Set<String> removedIds = {};

        for (final line in lines) {
          if (line.trim().isEmpty) continue;
          try {
            final parsed = jsonDecode(line.trim());
            if (parsed is Map && parsed.containsKey('message')) {
              final rawMsg = parsed['message'];
              final data = rawMsg is String ? jsonDecode(rawMsg) : rawMsg;
              if (data is Map) {
                final type = data['type'] as String?;
                final roomId = (data['roomId'] as String?)?.toUpperCase().replaceAll('-', '').replaceAll(' ', '');

                if (type == 'room_removed' || type == 'room_ended') {
                  if (roomId != null && roomId.isNotEmpty) {
                    removedIds.add(roomId);
                    roomsMap.remove(roomId);
                    roomsMap.removeWhere((k, _) => k.toUpperCase().replaceAll('-', '').replaceAll(' ', '') == roomId);
                  }
                } else if (data['room'] is Map) {
                  final room = CinemaRoom.fromMap(Map<String, dynamic>.from(data['room']));
                  final cleanId = room.roomId.toUpperCase().replaceAll('-', '').replaceAll(' ', '');
                  if (room.status != RoomStatus.ended && !removedIds.contains(cleanId)) {
                    roomsMap[room.roomId] = room;
                  } else {
                    removedIds.add(cleanId);
                    roomsMap.remove(room.roomId);
                    roomsMap.removeWhere((k, _) => k.toUpperCase().replaceAll('-', '').replaceAll(' ', '') == cleanId);
                  }
                }
              }
            }
          } catch (_) {}
        }

        // Final pass: prune any rooms that were marked as removed anywhere in the stream
        if (removedIds.isNotEmpty) {
          roomsMap.removeWhere((k, _) => removedIds.contains(k.toUpperCase().replaceAll('-', '').replaceAll(' ', '')));
        }
      }
    } catch (_) {}

    return roomsMap.values.toList();
  }

  // ---------------------------------------------------------------------------
  // 5. SUBSCRIBE TO LIVE ROOM UPDATES (PLAYBACK, CHAT, REACTIONS, MEMBERS)
  // ---------------------------------------------------------------------------
  Stream<Map<String, dynamic>> subscribeToRoom(String roomId) {
    final cleanId = roomId.trim().toUpperCase();
    if (_roomEventControllers.containsKey(cleanId)) {
      return _roomEventControllers[cleanId]!.stream;
    }

    final controller = StreamController<Map<String, dynamic>>.broadcast();
    _roomEventControllers[cleanId] = controller;
    _processedMessageIds[cleanId] = <String>{};

    _startFastPolling(cleanId, controller);

    return controller.stream;
  }

  void _startFastPolling(String roomId, StreamController<Map<String, dynamic>> controller) {
    final cleanId = roomId.trim().toUpperCase();
    final processed = _processedMessageIds.putIfAbsent(cleanId, () => <String>{});
    int lastPlaybackTime = 0;
    String lastRoomStateHash = '';

    // Cancel existing timer if any
    _pollingTimers[cleanId]?.cancel();

    // Ultra-responsive 600ms polling directly with Firebase Realtime Database
    _pollingTimers[cleanId] = Timer.periodic(const Duration(milliseconds: 600), (timer) async {
      if (controller.isClosed) {
        timer.cancel();
        return;
      }

      // 1. Direct fetch from Firebase Realtime Database
      try {
        final rtdbUri = Uri.parse('$_firebaseDbUrl/rooms/$cleanId.json');
        final res = await http.get(rtdbUri).timeout(const Duration(seconds: 3));

        if (res.statusCode == 200 && res.body.isNotEmpty && res.body != 'null') {
          final data = jsonDecode(res.body);
          if (data is Map && !controller.isClosed) {
            // A. Check Room State & Members & Status changes
            final status = data['status'] as String? ?? 'waiting';
            if (status == 'ended') {
              controller.add({
                'type': 'room_removed',
                'roomId': cleanId,
              });
              return;
            }

            int memberCount = 0;
            if (data['members'] is List) {
              memberCount = (data['members'] as List).length;
            } else if (data['members'] is Map) {
              memberCount = (data['members'] as Map).length;
            }
            final currentHash = '$status:$memberCount:${data['updatedAt']}';

            if (currentHash != lastRoomStateHash) {
              lastRoomStateHash = currentHash;
              final roomPayload = Map<String, dynamic>.from(data);
              if (roomPayload['roomId'] == null || (roomPayload['roomId'] as String).isEmpty) {
                roomPayload['roomId'] = cleanId;
              }
              controller.add({
                'type': 'room_state',
                'membershipOnly': true,
                'roomId': cleanId,
                'room': roomPayload,
              });
            }

            // B. Check Live In-Room Chat Messages
            if (data['chats'] is Map) {
              final chatsMap = data['chats'] as Map;
              chatsMap.forEach((key, msgVal) {
                if (msgVal is Map) {
                  final msgId = (msgVal['id'] as String?) ?? key.toString();
                  if (!processed.contains(msgId)) {
                    processed.add(msgId);
                    if (processed.length > 500) processed.remove(processed.first);
                    controller.add({
                      'type': 'chat_message',
                      'roomId': cleanId,
                      'chat': Map<String, dynamic>.from(msgVal),
                    });
                  }
                }
              });
            }

            // C. Check Live Playback Synchronization
            if (data['playback'] is Map) {
              final pb = data['playback'] as Map;
              final updatedAt = (pb['updatedAt'] as num?)?.toInt() ?? 0;
              if (updatedAt > lastPlaybackTime) {
                lastPlaybackTime = updatedAt;
                controller.add({
                  'type': 'playback_sync',
                  'roomId': cleanId,
                  'isPlaying': pb['isPlaying'] == true,
                  'position': (pb['position'] as num?)?.toDouble() ?? 0.0,
                  'sentAt': updatedAt,
                });
              }
            }

            // D. Check Live Reactions
            if (data['reactions'] is Map) {
              final rxMap = data['reactions'] as Map;
              rxMap.forEach((key, rxVal) {
                if (rxVal is Map) {
                  final rxId = (rxVal['id'] as String?) ?? key.toString();
                  if (!processed.contains(rxId)) {
                    processed.add(rxId);
                    if (processed.length > 500) processed.remove(processed.first);
                    controller.add({
                      'type': 'reaction',
                      'roomId': cleanId,
                      'reaction': Map<String, dynamic>.from(rxVal),
                    });
                  }
                }
              });
            }
          }
        }
      } catch (_) {}
    });
  }

  void unsubscribe(String roomId) {
    final cleanId = roomId.trim().toUpperCase();
    _pollingTimers[cleanId]?.cancel();
    _pollingTimers.remove(cleanId);
    _roomEventControllers[cleanId]?.close();
    _roomEventControllers.remove(cleanId);
    _processedMessageIds.remove(cleanId);
  }
}
