import 'package:flutter_test/flutter_test.dart';
import 'package:gk_cinema/core/models/models.dart';
import 'package:gk_cinema/core/services/cinema_service.dart';

void main() {
  group('GK Cinema Business Rules & PRD Verification', () {
    late CinemaService service;

    // Helper to create a test video for room creation
    VideoItem createTestVideo() {
      return VideoItem(
        id: 'vid_test_${DateTime.now().millisecondsSinceEpoch}',
        ownerId: 'test_user',
        title: 'Test Cinema Video',
        thumbnail: '',
        duration: const Duration(minutes: 10),
        sourceType: VideoSourceType.upload,
        createdAt: DateTime.now(),
      );
    }

    setUp(() {
      service = CinemaService.instance;
      service.resetForTesting();
    });

    test('PRD Room Code format generates GK prefix with 6 characters', () {
      final code = service.generateRoomCode();
      expect(code.startsWith('GK'), isTrue);
      expect(code.length, equals(6));
    });

    test('PRD Section 11 & 20: Room Capacity Enforcement strictly limits 2 people', () async {
      // Create room with 2 people capacity
      final host = UserModel(
        id: 'user_host_1',
        name: 'Cinema Host',
        email: 'host@test.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(host);
      final room = await service.createRoom(
        roomName: 'Duo Watch Party',
        video: createTestVideo(),
        capacity: RoomCapacity.two,
      );

      expect(room.capacity, equals(RoomCapacity.two));
      expect(room.memberCount, equals(1)); // Host joined

      // 2nd user joins
      final guest = UserModel(
        id: 'user_guest_1',
        name: 'Guest Viewer',
        email: 'guest@test.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(guest);
      final roomAfterGuest = await service.joinRoom(room.roomId);
      expect(roomAfterGuest.memberCount, equals(2));
      expect(roomAfterGuest.isFull, isTrue);

      // 3rd user attempts to join -> MUST throw exact PRD error:
      // "Room is full. The maximum number of viewers has been reached."
      final thirdUser = UserModel(
        id: 'user_third',
        name: 'Third Viewer',
        email: 'third@test.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(thirdUser);

      expect(
        () async => await service.joinRoom(room.roomId),
        throwsA(predicate((e) =>
            e is Exception &&
            e.toString().contains('Room is full. The maximum number of viewers has been reached.'))),
      );
    });

    test('PRD Section 11: Unlimited room allows multiple users without limit', () async {
      final host = UserModel(
        id: 'user_host_unlimited',
        name: 'Community Host',
        email: 'host@test.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(host);
      final room = await service.createRoom(
        roomName: 'Community Premiere',
        video: createTestVideo(),
        capacity: RoomCapacity.unlimited,
      );

      expect(room.isFull, isFalse);

      for (int i = 1; i <= 5; i++) {
        final guest = UserModel(
          id: 'unlimited_guest_$i',
          name: 'Guest $i',
          email: 'guest$i@test.com',
          photoUrl: '',
          createdAt: DateTime.now(),
        );
        service.setUser(guest);
        final updated = await service.joinRoom(room.roomId);
        expect(updated.members.any((m) => m.userId == guest.id), isTrue);
      }
    });

    test('Chat messages are delivered to room chat history', () async {
      final host = UserModel(
        id: 'user_chat_test',
        name: 'Chat Tester',
        email: 'chat@test.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(host);
      final room = await service.createRoom(
        roomName: 'Chat Room',
        video: createTestVideo(),
        capacity: RoomCapacity.unlimited,
      );

      service.sendChatMessage(room.roomId, 'Testing live cinema chat!');

      final messages = service.getRoomChatStream(room.roomId);
      expect(
        messages,
        emits(predicate<List<ChatMessage>>(
          (list) => list.any((m) => m.message == 'Testing live cinema chat!'),
        )),
      );
    });

    test('extractRoomCode correctly parses URLs, hash fragments, and full VIP invitation messages', () {
      expect(service.extractRoomCode('http://localhost:5000/?room=GK8X29'), equals('GK8X29'));
      expect(service.extractRoomCode('http://localhost:5000/#/?room=GK8X29'), equals('GK8X29'));
      expect(service.extractRoomCode('https://gkcinema.web.app/join?room=GK99AA'), equals('GK99AA'));
      expect(service.extractRoomCode('GK4829'), equals('GK4829'));
      expect(service.extractRoomCode('gk-4829'), equals('GK4829'));

      // Full invitation message test (with emojis and newlines)
      const fullInviteMessage = '🎬 GK CINEMA VIP WATCH PASS\n'
          'You are invited to join "Action Night" hosted by Anil!\n'
          '🍿 Video: Sintel HD Trailer\n\n'
          '👉 Click to Join Cinema Room Instantly:\n'
          'http://localhost:5000/?room=GK4829';

      expect(service.extractRoomCode(fullInviteMessage), equals('GK4829'));
    });

    test('joinRoom successfully connects when passed raw invite link or full invitation text', () async {
      final host = UserModel(
        id: 'user_host_link',
        name: 'Anil Host',
        email: 'anil@gkcinema.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(host);

      final room = await service.createRoom(
        roomName: 'Link Watch Room',
        video: createTestVideo(),
        capacity: RoomCapacity.unlimited,
      );

      final guest = UserModel(
        id: 'user_guest_link',
        name: 'Viewer B',
        email: 'viewer@gkcinema.com',
        photoUrl: '',
        createdAt: DateTime.now(),
      );
      service.setUser(guest);

      // Join via raw URL
      final joinedViaUrl = await service.joinRoom('http://localhost:5000/?room=${room.roomId}');
      expect(joinedViaUrl.roomId, equals(room.roomId));
      expect(joinedViaUrl.members.any((m) => m.userId == guest.id), isTrue);

      // Join via full invitation text
      final fullText = room.shareInvitationText;
      final joinedViaText = await service.joinRoom(fullText);
      expect(joinedViaText.roomId, equals(room.roomId));
    });
  });
}
