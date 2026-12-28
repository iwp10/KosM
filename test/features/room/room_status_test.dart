import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/features/room/domain/room.dart';

void main() {
  group('deriveRemainingSlots', () {
    test('never returns negative values across edge and normal inputs', () {
      expect(deriveRemainingSlots(capacity: 1, activeOccupancyCount: 0), 1);
      expect(deriveRemainingSlots(capacity: 1, activeOccupancyCount: 1), 0);
      expect(deriveRemainingSlots(capacity: 2, activeOccupancyCount: 1), 1);
      expect(deriveRemainingSlots(capacity: 5, activeOccupancyCount: 2), 3);
      expect(deriveRemainingSlots(capacity: 5, activeOccupancyCount: 5), 0);
      // Corrupt data: occupied > capacity
      expect(deriveRemainingSlots(capacity: 2, activeOccupancyCount: 4), 0);
      expect(deriveRemainingSlots(capacity: 1, activeOccupancyCount: 10), 0);
      // Invalid capacity <= 0
      expect(deriveRemainingSlots(capacity: 0, activeOccupancyCount: 0), 0);
      expect(deriveRemainingSlots(capacity: 0, activeOccupancyCount: 2), 0);
      expect(deriveRemainingSlots(capacity: -3, activeOccupancyCount: 0), 0);
      expect(deriveRemainingSlots(capacity: -3, activeOccupancyCount: -1), 0);
    });
  });

  group('deriveRoomStatus truth table', () {
    test('capacity 1 normal cases', () {
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 1,
          activeOccupancyCount: 0,
        ),
        RoomStatus.vacant,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 1,
          activeOccupancyCount: 1,
        ),
        RoomStatus.full,
      );
    });

    test('capacity 2 normal cases', () {
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 2,
          activeOccupancyCount: 0,
        ),
        RoomStatus.vacant,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 2,
          activeOccupancyCount: 1,
        ),
        RoomStatus.partial,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 2,
          activeOccupancyCount: 2,
        ),
        RoomStatus.full,
      );
    });

    test('capacity 5 normal cases', () {
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 5,
          activeOccupancyCount: 0,
        ),
        RoomStatus.vacant,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 5,
          activeOccupancyCount: 1,
        ),
        RoomStatus.partial,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 5,
          activeOccupancyCount: 4,
        ),
        RoomStatus.partial,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 5,
          activeOccupancyCount: 5,
        ),
        RoomStatus.full,
      );
    });

    test('corrupt data: activeOccupancyCount > capacity resolves to full', () {
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 1,
          activeOccupancyCount: 3,
        ),
        RoomStatus.full,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 2,
          activeOccupancyCount: 5,
        ),
        RoomStatus.full,
      );
    });

    test(
      'invalid capacity <= 0 resolves to full when not under maintenance',
      () {
        expect(
          deriveRoomStatus(
            isUnderMaintenance: false,
            capacity: 0,
            activeOccupancyCount: 0,
          ),
          RoomStatus.full,
        );
        expect(
          deriveRoomStatus(
            isUnderMaintenance: false,
            capacity: 0,
            activeOccupancyCount: 2,
          ),
          RoomStatus.full,
        );
        expect(
          deriveRoomStatus(
            isUnderMaintenance: false,
            capacity: -1,
            activeOccupancyCount: 0,
          ),
          RoomStatus.full,
        );
        expect(deriveRemainingSlots(capacity: 0, activeOccupancyCount: 0), 0);
        expect(deriveRemainingSlots(capacity: -1, activeOccupancyCount: 0), 0);
      },
    );

    test('isUnderMaintenance always overrides to maintenance regardless of occupancy or capacity', () {
      for (final cap in [-1, 0, 1, 2, 5]) {
        for (final occ in [0, 1, 2, 5, 7]) {
          expect(
            deriveRoomStatus(
              isUnderMaintenance: true,
              capacity: cap,
              activeOccupancyCount: occ,
            ),
            RoomStatus.maintenance,
            reason: 'Expected maintenance for capacity=$cap, occupied=$occ',
          );
          final expectedRemaining = cap - occ > 0 ? cap - occ : 0;
          expect(
            deriveRemainingSlots(capacity: cap, activeOccupancyCount: occ),
            expectedRemaining,
          );
        }
      }
    });
  });
}
