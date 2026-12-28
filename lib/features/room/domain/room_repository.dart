import 'room.dart';

/// Repository contract for reading and managing room data (F2.1–F2.4).
abstract class RoomRepository {
  /// Fetches all non-deleted rooms matching [propertyFilter].
  /// Pass `null` or `'all'` to include rooms from all non-deleted properties.
  Future<List<RoomWithStatus>> getAll({String? propertyFilter});

  /// Watches rooms reactively, re-emitting whenever source tables change.
  Stream<List<RoomWithStatus>> watchAll({String? propertyFilter});

  /// Fetches a single non-deleted room by [id], or `null` if not found.
  Future<RoomWithStatus?> getById(String id);

  /// Creates a new room. Throws [RoomException] on validation or duplicate number.
  Future<Room> create(Room room);

  /// Updates an existing room without altering `id`, `propertyId`, or `createdAt`.
  /// Throws [RoomException] on validation or duplicate number.
  Future<Room> update(Room room);

  /// Soft deletes a room by [id].
  /// Throws [RoomOccupiedException] if there are active occupancies of non-deleted tenants.
  Future<void> softDelete(String id);
}
