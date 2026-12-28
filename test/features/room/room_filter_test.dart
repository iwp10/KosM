import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/features/room/domain/room.dart';
import 'package:kosm/features/room/presentation/providers/room_providers.dart';

RoomWithStatus _makeRoom({
  required String id,
  required String number,
  required int capacity,
  required int active,
  bool maintenance = false,
}) {
  final now = DateTime.utc(2026, 12, 28);
  return RoomWithStatus(
    room: Room(
      id: id,
      propertyId: 'prop-1',
      number: number,
      capacity: capacity,
      referenceRateType: 'monthly',
      isUnderMaintenance: maintenance,
      createdAt: now,
      updatedAt: now,
    ),
    propertyName: 'Kos Melati',
    activeOccupancyCount: active,
    remainingSlots: deriveRemainingSlots(
      capacity: capacity,
      activeOccupancyCount: active,
    ),
    status: deriveRoomStatus(
      isUnderMaintenance: maintenance,
      capacity: capacity,
      activeOccupancyCount: active,
    ),
  );
}

void main() {
  group('availableRoomsProvider', () {
    test('returns empty list when roomListProvider is empty', () async {
      final container = ProviderContainer(
        overrides: [roomListProvider.overrideWith((ref) => Stream.value([]))],
      );
      addTearDown(container.dispose);
      final sub = container.listen(roomListProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(roomListProvider.future);
      expect(container.read(availableRoomsProvider), isEmpty);
    });

    test('includes only vacant and partial rooms and excludes full and maintenance', () async {
      final sampleRooms = [
        _makeRoom(id: 'r-full', number: '01', capacity: 1, active: 1),
        _makeRoom(id: 'r-vacant', number: '02', capacity: 2, active: 0),
        _makeRoom(
          id: 'r-maint',
          number: '03',
          capacity: 2,
          active: 0,
          maintenance: true,
        ),
        _makeRoom(id: 'r-partial', number: '04', capacity: 3, active: 1),
      ];

      final container = ProviderContainer(
        overrides: [
          roomListProvider.overrideWith((ref) => Stream.value(sampleRooms)),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(roomListProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(roomListProvider.future);
      final available = container.read(availableRoomsProvider);

      expect(available.map((r) => r.room.id).toList(), [
        'r-vacant',
        'r-partial',
      ]);
    });

    test('preserves original list order without re-sorting', () async {
      final sampleRooms = [
        _makeRoom(id: 'r-c', number: '03', capacity: 3, active: 2), // partial
        _makeRoom(id: 'r-a', number: '01', capacity: 1, active: 0), // vacant
        _makeRoom(id: 'r-b', number: '02', capacity: 2, active: 1), // partial
      ];

      final container = ProviderContainer(
        overrides: [
          roomListProvider.overrideWith((ref) => Stream.value(sampleRooms)),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(roomListProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(roomListProvider.future);
      final available = container.read(availableRoomsProvider);

      expect(available.map((r) => r.room.id).toList(), ['r-c', 'r-a', 'r-b']);
    });
  });
}
