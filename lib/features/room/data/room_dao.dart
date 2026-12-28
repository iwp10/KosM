import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Raw row combining a [RoomData] record with its owning property name.
class RoomWithPropertyRow {
  final RoomData room;
  final String propertyName;

  const RoomWithPropertyRow({required this.room, required this.propertyName});
}

/// Data Access Object for Room queries and batch occupancy counts (F2.1).
class RoomDao {
  final AppDatabase _db;

  RoomDao(this._db);

  /// Watches all tables that affect room list / status and invokes [fetcher].
  Stream<T> watchRoomChanges<T>(Future<T> Function() fetcher) {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {_db.properties, _db.rooms, _db.occupancies, _db.tenants},
        )
        .watch()
        .asyncMap((_) => fetcher());
  }

  /// Fetches non-deleted rooms joined with non-deleted properties.
  /// Ordered stably by `p.name ASC, r.number ASC, r.id ASC`.
  Future<List<RoomWithPropertyRow>> getRooms({String? propertyFilter}) async {
    final filterId = (propertyFilter == null || propertyFilter == 'all')
        ? null
        : propertyFilter;

    final r = _db.rooms;
    final p = _db.properties;

    final query = _db.select(r).join([
      innerJoin(p, p.id.equalsExp(r.propertyId) & p.deletedAt.isNull()),
    ]);

    if (filterId != null) {
      query.where(r.deletedAt.isNull() & p.id.equals(filterId));
    } else {
      query.where(r.deletedAt.isNull());
    }

    query.orderBy([
      OrderingTerm.asc(p.name),
      OrderingTerm.asc(r.number),
      OrderingTerm.asc(r.id),
    ]);

    final rows = await query.get();
    return rows
        .map(
          (row) => RoomWithPropertyRow(
            room: row.readTable(r),
            propertyName: row.readTable(p).name,
          ),
        )
        .toList();
  }

  /// Fetches a single non-deleted room joined with its non-deleted property.
  Future<RoomWithPropertyRow?> getRoomById(String id) async {
    final r = _db.rooms;
    final p = _db.properties;

    final query = _db.select(r).join([
      innerJoin(p, p.id.equalsExp(r.propertyId) & p.deletedAt.isNull()),
    ])..where(r.id.equals(id) & r.deletedAt.isNull());

    final row = await query.getSingleOrNull();
    if (row == null) return null;

    return RoomWithPropertyRow(
      room: row.readTable(r),
      propertyName: row.readTable(p).name,
    );
  }

  /// Batch counts active occupancies per room (joining non-deleted tenants) via GROUP BY.
  Future<Map<String, int>> countActiveOccupanciesByRoom(
    List<String> roomIds,
  ) async {
    if (roomIds.isEmpty) return const {};

    final o = _db.occupancies;
    final t = _db.tenants;
    final countExp = o.id.count();

    final query = _db.selectOnly(o)
      ..addColumns([o.roomId, countExp])
      ..join([innerJoin(t, t.id.equalsExp(o.tenantId) & t.deletedAt.isNull())])
      ..where(
        o.roomId.isIn(roomIds) &
            o.status.equals('active') &
            o.deletedAt.isNull(),
      )
      ..groupBy([o.roomId]);

    final rows = await query.get();
    final result = <String, int>{};
    for (final row in rows) {
      final roomId = row.read(o.roomId);
      final count = row.read(countExp);
      if (roomId != null) {
        result[roomId] = count ?? 0;
      }
    }
    return result;
  }

  /// Checks whether [number] already exists in [propertyId] among non-deleted rooms,
  /// optionally excluding [excludeRoomId] (used during update).
  Future<bool> hasRoomNumber({
    required String propertyId,
    required String number,
    String? excludeRoomId,
  }) async {
    final r = _db.rooms;
    var predicate =
        r.propertyId.equals(propertyId) &
        r.number.equals(number) &
        r.deletedAt.isNull();
    if (excludeRoomId != null) {
      predicate = predicate & r.id.equals(excludeRoomId).not();
    }
    final existing = await (_db.select(
      r,
    )..where((_) => predicate)).getSingleOrNull();
    return existing != null;
  }

  /// Inserts a new room row.
  Future<void> insertRoom(RoomsCompanion companion) {
    return _db.into(_db.rooms).insert(companion);
  }

  /// Updates mutable fields of an existing room row by [id].
  Future<void> updateRoom(String id, RoomsCompanion companion) {
    return (_db.update(
      _db.rooms,
    )..where((r) => r.id.equals(id))).write(companion);
  }

  /// Soft deletes a room row by setting `deletedAt` and `updatedAt`.
  Future<void> softDeleteRoom(String id, DateTime deletedAt) {
    return (_db.update(_db.rooms)..where((r) => r.id.equals(id))).write(
      RoomsCompanion(deletedAt: Value(deletedAt), updatedAt: Value(deletedAt)),
    );
  }
}
