import 'package:flutter_test/flutter_test.dart';
import 'package:gk_cinema/core/models/models.dart';
import 'package:gk_cinema/core/services/cinema_service.dart';
import 'package:gk_cinema/core/services/sample_data.dart';

void main() {
  group('GK Cinema Business Rules & PRD Verification', () {
    late CinemaService service;

    setUp(() {
      service = CinemaService.instance;
    });

    test('PRD Room Code format generates GK prefix with 6 characters', () {
      final code = service.generateRoomCode();
      expect(code.startsWith('GK'), isTrue);
      expect(code.length, equals(6));
    });

    test('PRD Section 11 & 20: Room Capacity Enforcement strictly limits 2 people', () async {
      // Create room with 2 people capacity
      service.setUser(SampleData.defaultHostUser);
      final room = await service.createRoom(
        roomName: 'Duo Watch Party',
        video: SampleData.initialUploadedVideos[0],
        capacity: RoomCapacity.two,
      );

      expect(room.capacity, equals(RoomCapacity.two));
      expect(room.memberCount, equals(1)); // Host joined

      // 2nd user joins
      service.setUser(SampleData.demoGuestUser);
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
      service.setUser(SampleData.defaultHostUser);
      final room = await service.createRoom(
        roomName: 'Community Premiere',
        video: SampleData.initialUploadedVideos[0],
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

    test('Chat messages are delivered to room chat history', () {
      service.setUser(SampleData.defaultHostUser);
      service.sendChatMessage('GK8X29', 'Testing live cinema chat!');

      final messages = service.getRoomChatStream('GK8X29');
      expect(
        messages,
        emits(predicate<List<ChatMessage>>(
          (list) => list.any((m) => m.message == 'Testing live cinema chat!'),
        )),
      );
    });
  });
}
