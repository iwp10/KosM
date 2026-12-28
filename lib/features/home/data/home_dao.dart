import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Snapshot of raw non-deleted records used to compute [HomeSummary].
class HomeSummarySnapshot {
  final int totalTenantCount;
  final List<RoomData> rooms;
  final List<OccupancyData> activeOccupancies;
  final List<ChargeData> charges;
  final Map<String, int> paymentsTotalByCharge;

  const HomeSummarySnapshot({
    required this.totalTenantCount,
    required this.rooms,
    required this.activeOccupancies,
    required this.charges,
    required this.paymentsTotalByCharge,
  });
}

/// Data Access Object for Beranda (F1.2) aggregate read-only queries.
class HomeDao {
  final AppDatabase _db;

  HomeDao(this._db);

  /// Watches all source tables involved in the home summary and calls [fetcher].
  Stream<T> watchSummaryChanges<T>(Future<T> Function() fetcher) {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {
            _db.properties,
            _db.rooms,
            _db.tenants,
            _db.occupancies,
            _db.charges,
            _db.payments,
          },
        )
        .watch()
        .asyncMap((_) => fetcher());
  }

  /// Fetches non-deleted rooms, active occupancies, charges, payment totals,
  /// and visible tenant count matching [propertyFilter] (`null` or `'all'` = all properties).
  Future<HomeSummarySnapshot> fetchSummarySnapshot({
    String? propertyFilter,
  }) async {
    final filterId = (propertyFilter == null || propertyFilter == 'all')
        ? null
        : propertyFilter;

    final totalTenantCount = await _countVisibleTenants(filterId);
    final rooms = await _getActiveRooms(filterId);
    final roomIds = rooms.map((r) => r.id).toList();

    if (roomIds.isEmpty) {
      return HomeSummarySnapshot(
        totalTenantCount: totalTenantCount,
        rooms: const [],
        activeOccupancies: const [],
        charges: const [],
        paymentsTotalByCharge: const {},
      );
    }

    final activeOccupancies = await _getActiveOccupanciesForRooms(roomIds);
    final charges = await _getChargesForRooms(roomIds);
    final chargeIds = charges.map((c) => c.id).toList();
    final paymentsTotalByCharge = await _getPaymentsTotalForCharges(chargeIds);

    return HomeSummarySnapshot(
      totalTenantCount: totalTenantCount,
      rooms: rooms,
      activeOccupancies: activeOccupancies,
      charges: charges,
      paymentsTotalByCharge: paymentsTotalByCharge,
    );
  }

  Future<int> _countVisibleTenants(String? propertyId) async {
    if (propertyId == null) {
      final countExp = _db.tenants.id.count();
      final query = _db.selectOnly(_db.tenants)
        ..addColumns([countExp])
        ..where(_db.tenants.deletedAt.isNull());
      return (await query.map((row) => row.read(countExp)).getSingle()) ?? 0;
    }

    const sql = '''
      SELECT COUNT(*) AS cnt FROM tenants t
      WHERE t.deleted_at IS NULL
        AND (
          NOT EXISTS (
            SELECT 1 FROM occupancies o
            WHERE o.tenant_id = t.id AND o.deleted_at IS NULL
          )
          OR EXISTS (
            SELECT 1 FROM occupancies o
            JOIN rooms r ON r.id = o.room_id AND r.deleted_at IS NULL
            JOIN properties p ON p.id = r.property_id AND p.deleted_at IS NULL
            WHERE o.tenant_id = t.id
              AND o.deleted_at IS NULL
              AND p.id = ?
          )
        )
    ''';

    final row = await _db
        .customSelect(sql, variables: [Variable.withString(propertyId)])
        .getSingle();
    return row.read<int>('cnt');
  }

  Future<List<RoomData>> _getActiveRooms(String? propertyId) async {
    final p = _db.properties;
    final r = _db.rooms;

    final query = _db.select(r).join([
      innerJoin(p, p.id.equalsExp(r.propertyId) & p.deletedAt.isNull()),
    ]);

    if (propertyId != null) {
      query.where(r.deletedAt.isNull() & p.id.equals(propertyId));
    } else {
      query.where(r.deletedAt.isNull());
    }

    final rows = await query.get();
    return rows.map((row) => row.readTable(r)).toList();
  }

  Future<List<OccupancyData>> _getActiveOccupanciesForRooms(
    List<String> roomIds,
  ) async {
    final o = _db.occupancies;
    final t = _db.tenants;

    final query =
        _db.select(o).join([
          innerJoin(t, t.id.equalsExp(o.tenantId) & t.deletedAt.isNull()),
        ])..where(
          o.roomId.isIn(roomIds) &
              o.status.equals('active') &
              o.deletedAt.isNull(),
        );

    final rows = await query.get();
    return rows.map((row) => row.readTable(o)).toList();
  }

  Future<List<ChargeData>> _getChargesForRooms(List<String> roomIds) async {
    final c = _db.charges;
    final o = _db.occupancies;
    final t = _db.tenants;

    final query = _db.select(c).join([
      innerJoin(o, o.id.equalsExp(c.occupancyId) & o.deletedAt.isNull()),
      innerJoin(t, t.id.equalsExp(o.tenantId) & t.deletedAt.isNull()),
    ])..where(o.roomId.isIn(roomIds) & c.deletedAt.isNull());

    final rows = await query.get();
    return rows.map((row) => row.readTable(c)).toList();
  }

  Future<Map<String, int>> _getPaymentsTotalForCharges(
    List<String> chargeIds,
  ) async {
    if (chargeIds.isEmpty) return const {};

    final sumExp = _db.payments.amount.sum();
    final query = _db.selectOnly(_db.payments)
      ..addColumns([_db.payments.chargeId, sumExp])
      ..where(
        _db.payments.chargeId.isIn(chargeIds) & _db.payments.deletedAt.isNull(),
      )
      ..groupBy([_db.payments.chargeId]);

    final rows = await query.get();
    final result = <String, int>{};
    for (final row in rows) {
      final chargeId = row.read(_db.payments.chargeId);
      final totalPaid = row.read(sumExp);
      if (chargeId != null) {
        result[chargeId] = totalPaid ?? 0;
      }
    }
    return result;
  }
}
