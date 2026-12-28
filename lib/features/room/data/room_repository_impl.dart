import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/utils.dart';
import '../domain/room.dart';
import '../domain/room_repository.dart';
import 'room_dao.dart';

/// Implementation of [RoomRepository] using Drift SQLite.
class RoomRepositoryImpl implements RoomRepository {
  final RoomDao _dao;

  RoomRepositoryImpl(this._dao);

  Room _toDomain(RoomData data) {
    return Room(
      id: data.id,
      propertyId: data.propertyId,
      number: data.number,
      capacity: data.capacity,
      referenceRateType: data.referenceRateType,
      referenceRate: data.referenceRate,
      facilities: data.facilities,
      isUnderMaintenance: data.isUnderMaintenance,
      createdAt: data.createdAt,
      updatedAt: data.updatedAt,
      deletedAt: data.deletedAt,
    );
  }

  RoomWithStatus _toWithStatus(
    RoomWithPropertyRow row,
    int activeOccupancyCount,
  ) {
    final room = _toDomain(row.room);
    return RoomWithStatus(
      room: room,
      propertyName: row.propertyName,
      activeOccupancyCount: activeOccupancyCount,
      remainingSlots: deriveRemainingSlots(
        capacity: room.capacity,
        activeOccupancyCount: activeOccupancyCount,
      ),
      status: deriveRoomStatus(
        isUnderMaintenance: room.isUnderMaintenance,
        capacity: room.capacity,
        activeOccupancyCount: activeOccupancyCount,
      ),
    );
  }

  String _validateRoom(Room room) {
    final trimmedNumber = room.number.trim();
    if (trimmedNumber.isEmpty) {
      throw RoomException.validation(AppStrings.roomFormNumberRequired);
    }
    if (room.capacity < 1) {
      throw RoomException.validation(AppStrings.roomFormCapacityMin);
    }
    final rate = room.referenceRate;
    if (rate != null && rate < 0) {
      throw RoomException.validation(AppStrings.roomFormRateInvalid);
    }
    return trimmedNumber;
  }

  bool _isUniqueConstraintError(Object error) {
    final msg = error.toString().toUpperCase();
    return msg.contains('UNIQUE CONSTRAINT') || msg.contains('CODE 2067');
  }

  @override
  Future<List<RoomWithStatus>> getAll({String? propertyFilter}) async {
    final rows = await _dao.getRooms(propertyFilter: propertyFilter);
    if (rows.isEmpty) return const [];

    final roomIds = rows.map((row) => row.room.id).toList();
    final activeCounts = await _dao.countActiveOccupanciesByRoom(roomIds);

    return rows
        .map((row) => _toWithStatus(row, activeCounts[row.room.id] ?? 0))
        .toList();
  }

  @override
  Stream<List<RoomWithStatus>> watchAll({String? propertyFilter}) {
    return _dao.watchRoomChanges(() => getAll(propertyFilter: propertyFilter));
  }

  @override
  Future<RoomWithStatus?> getById(String id) async {
    final row = await _dao.getRoomById(id);
    if (row == null) return null;

    final activeCounts = await _dao.countActiveOccupanciesByRoom([id]);
    return _toWithStatus(row, activeCounts[id] ?? 0);
  }

  @override
  Future<Room> create(Room room) async {
    final number = _validateRoom(room);
    final duplicate = await _dao.hasRoomNumber(
      propertyId: room.propertyId,
      number: number,
    );
    if (duplicate) {
      throw RoomException.numberDuplicate(number);
    }

    final id = room.id.isEmpty ? generateUuid() : room.id;
    final now = DateTime.now().toUtc();
    final trimmedFacilities = room.facilities?.trim();
    final facilities = (trimmedFacilities == null || trimmedFacilities.isEmpty)
        ? null
        : trimmedFacilities;

    final companion = RoomsCompanion.insert(
      id: id,
      propertyId: room.propertyId,
      number: number,
      capacity: Value(room.capacity),
      referenceRateType: room.referenceRateType,
      referenceRate: Value(room.referenceRate),
      facilities: Value(facilities),
      isUnderMaintenance: Value(room.isUnderMaintenance),
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _dao.insertRoom(companion);
    } catch (e) {
      if (_isUniqueConstraintError(e)) {
        throw RoomException.numberDuplicate(number);
      }
      rethrow;
    }

    return Room(
      id: id,
      propertyId: room.propertyId,
      number: number,
      capacity: room.capacity,
      referenceRateType: room.referenceRateType,
      referenceRate: room.referenceRate,
      facilities: facilities,
      isUnderMaintenance: room.isUnderMaintenance,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<Room> update(Room room) async {
    final number = _validateRoom(room);
    final existing = await _dao.getRoomById(room.id);
    if (existing == null) {
      throw RoomException.validation('Data kamar tidak ditemukan.');
    }

    final existingRoom = existing.room;
    final duplicate = await _dao.hasRoomNumber(
      propertyId: existingRoom.propertyId,
      number: number,
      excludeRoomId: existingRoom.id,
    );
    if (duplicate) {
      throw RoomException.numberDuplicate(number);
    }

    final now = DateTime.now().toUtc();
    final trimmedFacilities = room.facilities?.trim();
    final facilities = (trimmedFacilities == null || trimmedFacilities.isEmpty)
        ? null
        : trimmedFacilities;

    // Preserve id, propertyId, and createdAt; only update mutable fields + updatedAt.
    final companion = RoomsCompanion(
      number: Value(number),
      capacity: Value(room.capacity),
      referenceRateType: Value(room.referenceRateType),
      referenceRate: Value(room.referenceRate),
      facilities: Value(facilities),
      isUnderMaintenance: Value(room.isUnderMaintenance),
      updatedAt: Value(now),
    );

    try {
      await _dao.updateRoom(existingRoom.id, companion);
    } catch (e) {
      if (_isUniqueConstraintError(e)) {
        throw RoomException.numberDuplicate(number);
      }
      rethrow;
    }

    return Room(
      id: existingRoom.id,
      propertyId: existingRoom.propertyId,
      number: number,
      capacity: room.capacity,
      referenceRateType: room.referenceRateType,
      referenceRate: room.referenceRate,
      facilities: facilities,
      isUnderMaintenance: room.isUnderMaintenance,
      createdAt: existingRoom.createdAt,
      updatedAt: now,
      deletedAt: existingRoom.deletedAt,
    );
  }

  @override
  Future<void> softDelete(String id) async {
    final activeCounts = await _dao.countActiveOccupanciesByRoom([id]);
    final activeCount = activeCounts[id] ?? 0;
    if (activeCount > 0) {
      throw RoomException.roomOccupied();
    }

    final now = DateTime.now().toUtc();
    await _dao.softDeleteRoom(id, now);
  }
}
