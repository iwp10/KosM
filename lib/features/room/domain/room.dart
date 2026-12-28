/// Derived status of a room based on maintenance flag, capacity, and active occupancies.
/// Reference: docs/ARCHITECTURE.md section 4.
enum RoomStatus {
  /// Room is flagged under maintenance.
  maintenance,

  /// Room has 0 active occupancies.
  vacant,

  /// Room has at least 1 active occupancy, but fewer than capacity.
  partial,

  /// Room has active occupancies equal to or exceeding capacity.
  full,
}

/// Pure calculation of remaining available slots in a room.
/// Returns `0` when [activeOccupancyCount] >= [capacity] or when [capacity] <= 0.
int deriveRemainingSlots({
  required int capacity,
  required int activeOccupancyCount,
}) {
  final remaining = capacity - activeOccupancyCount;
  return remaining > 0 ? remaining : 0;
}

/// Pure calculation of [RoomStatus] from maintenance flag, capacity, and active occupancy count.
/// Priority: maintenance > vacant > partial > full.
RoomStatus deriveRoomStatus({
  required bool isUnderMaintenance,
  required int capacity,
  required int activeOccupancyCount,
}) {
  if (isUnderMaintenance) {
    return RoomStatus.maintenance;
  }
  if (capacity <= 0) {
    return RoomStatus.full;
  }
  if (activeOccupancyCount <= 0) {
    return RoomStatus.vacant;
  }
  if (activeOccupancyCount < capacity) {
    return RoomStatus.partial;
  }
  return RoomStatus.full;
}

/// Domain entity representing a room (kamar kos).
/// Reference: docs/ARCHITECTURE.md section 3 & 4.
class Room {
  final String id;
  final String propertyId;
  final String number;
  final int capacity;
  final String referenceRateType; // daily | weekly | monthly
  final int? referenceRate;
  final String? facilities;
  final bool isUnderMaintenance;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const Room({
    required this.id,
    required this.propertyId,
    required this.number,
    required this.capacity,
    required this.referenceRateType,
    this.referenceRate,
    this.facilities,
    this.isUnderMaintenance = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Room &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          propertyId == other.propertyId &&
          number == other.number &&
          capacity == other.capacity &&
          referenceRateType == other.referenceRateType &&
          referenceRate == other.referenceRate &&
          facilities == other.facilities &&
          isUnderMaintenance == other.isUnderMaintenance &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt;

  @override
  int get hashCode => Object.hash(
    id,
    propertyId,
    number,
    capacity,
    referenceRateType,
    referenceRate,
    facilities,
    isUnderMaintenance,
    createdAt,
    updatedAt,
    deletedAt,
  );

  @override
  String toString() =>
      'Room(id: $id, propertyId: $propertyId, number: $number, capacity: $capacity)';
}

/// Domain model combining a [Room] with its property name and derived occupancy/status values.
class RoomWithStatus {
  final Room room;
  final String propertyName;
  final int activeOccupancyCount;
  final int remainingSlots;
  final RoomStatus status;

  const RoomWithStatus({
    required this.room,
    required this.propertyName,
    required this.activeOccupancyCount,
    required this.remainingSlots,
    required this.status,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoomWithStatus &&
          runtimeType == other.runtimeType &&
          room == other.room &&
          propertyName == other.propertyName &&
          activeOccupancyCount == other.activeOccupancyCount &&
          remainingSlots == other.remainingSlots &&
          status == other.status;

  @override
  int get hashCode => Object.hash(
    room,
    propertyName,
    activeOccupancyCount,
    remainingSlots,
    status,
  );
}
