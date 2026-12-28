import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/core/database/app_database.dart';
import 'package:kosm/features/room/data/room_dao.dart';
import 'package:kosm/features/room/data/room_repository_impl.dart';
import 'package:kosm/features/room/domain/room.dart';

void main() {
  late AppDatabase db;
  late RoomDao dao;
  late RoomRepositoryImpl repo;
  final now = DateTime.utc(2026, 12, 28, 3, 0);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dao = RoomDao(db);
    repo = RoomRepositoryImpl(dao);
    addTearDown(() async {
      await db.close();
    });
  });

  Future<void> seedProperty(String id, String name, {DateTime? deletedAt}) {
    return db
        .into(db.properties)
        .insert(
          PropertiesCompanion.insert(
            id: id,
            name: name,
            address: 'Jl. Test',
            contact: '08123456789',
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> seedRoom(
    String id,
    String propertyId,
    String number, {
    int capacity = 2,
    DateTime? deletedAt,
  }) {
    return db
        .into(db.rooms)
        .insert(
          RoomsCompanion.insert(
            id: id,
            propertyId: propertyId,
            number: number,
            capacity: Value(capacity),
            referenceRateType: 'monthly',
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> seedTenant(String id, String name, {DateTime? deletedAt}) {
    return db
        .into(db.tenants)
        .insert(
          TenantsCompanion.insert(
            id: id,
            name: name,
            phone: '+6281234567890',
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> seedOccupancy(
    String id,
    String tenantId,
    String roomId, {
    String status = 'active',
    DateTime? deletedAt,
  }) {
    return db
        .into(db.occupancies)
        .insert(
          OccupanciesCompanion.insert(
            id: id,
            tenantId: tenantId,
            roomId: roomId,
            startDate: DateTime.utc(2026, 12, 1),
            rateType: 'monthly',
            rateAmount: 1000000,
            status: status,
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  group('RoomDao isolated soft-delete guards', () {
    test('excludes rooms belonging to soft-deleted property', () async {
      await seedProperty('p-del', 'Kos Dihapus', deletedAt: now);
      await seedRoom('r1', 'p-del', '01');

      final rows = await dao.getRooms();
      expect(rows, isEmpty);
    });

    test('excludes soft-deleted room from active property', () async {
      await seedProperty('p1', 'Kos Aktif');
      await seedRoom('r1', 'p1', '01', deletedAt: now);

      final rows = await dao.getRooms();
      expect(rows, isEmpty);
    });

    test('excludes soft-deleted occupancy from GROUP BY count', () async {
      await seedProperty('p1', 'Kos Aktif');
      await seedRoom('r1', 'p1', '01');
      await seedTenant('t1', 'Andi');
      await seedOccupancy('o1', 't1', 'r1', deletedAt: now);

      final counts = await dao.countActiveOccupanciesByRoom(['r1']);
      expect(counts['r1'] ?? 0, 0);
    });

    test(
      'excludes occupancy of soft-deleted tenant from GROUP BY count',
      () async {
        await seedProperty('p1', 'Kos Aktif');
        await seedRoom('r1', 'p1', '01');
        await seedTenant('t-del', 'Dihapus', deletedAt: now);
        await seedOccupancy('o1', 't-del', 'r1');

        final counts = await dao.countActiveOccupanciesByRoom(['r1']);
        expect(counts['r1'] ?? 0, 0);
      },
    );
  });

  group('RoomDao ordering and batch GROUP BY', () {
    test(
      'orders rooms with identical numbers stably across properties',
      () async {
        await seedProperty('p-b', 'Kos Melati');
        await seedProperty('p-a', 'Kos Anggrek');
        await seedRoom('r-b', 'p-b', '01');
        await seedRoom('r-a', 'p-a', '01');

        final rows = await dao.getRooms();
        expect(rows.map((r) => r.room.id).toList(), ['r-a', 'r-b']);
        expect(rows.map((r) => r.propertyName).toList(), [
          'Kos Anggrek',
          'Kos Melati',
        ]);
      },
    );

    test('counts 0 for empty rooms and >1 for multi-occupancy rooms', () async {
      await seedProperty('p1', 'Kos Melati');
      await seedRoom('r-empty', 'p1', '01', capacity: 2);
      await seedRoom('r-multi', 'p1', '02', capacity: 4);
      await seedTenant('t1', 'Andi');
      await seedTenant('t2', 'Budi');
      await seedTenant('t3', 'Citra');
      await seedOccupancy('o1', 't1', 'r-multi');
      await seedOccupancy('o2', 't2', 'r-multi');
      await seedOccupancy('o3', 't3', 'r-multi');

      final counts = await dao.countActiveOccupanciesByRoom([
        'r-empty',
        'r-multi',
      ]);
      expect(counts['r-empty'] ?? 0, 0);
      expect(counts['r-multi'], 3);
    });
  });

  group('RoomDao reactive stream triggers', () {
    test('watchAll re-emits when property name changes', () async {
      await seedProperty('p1', 'Kos Lama');
      await seedRoom('r1', 'p1', '01');

      final events = <List<RoomWithStatus>>[];
      final sub = repo.watchAll(propertyFilter: 'all').listen(events.add);
      addTearDown(sub.cancel);

      await pumpEventQueue();
      expect(events.last.first.propertyName, 'Kos Lama');

      await (db.update(db.properties)..where((p) => p.id.equals('p1'))).write(
        const PropertiesCompanion(name: Value('Kos Baru')),
      );
      await pumpEventQueue();
      expect(events.last.first.propertyName, 'Kos Baru');
    });

    test('watchAll re-emits when tenant is soft-deleted', () async {
      await seedProperty('p1', 'Kos A');
      await seedRoom('r1', 'p1', '01', capacity: 1);
      await seedTenant('t1', 'Andi');
      await seedOccupancy('o1', 't1', 'r1');

      final events = <List<RoomWithStatus>>[];
      final sub = repo.watchAll(propertyFilter: 'p1').listen(events.add);
      addTearDown(sub.cancel);

      await pumpEventQueue();
      expect(events.last.first.status, RoomStatus.full);
      expect(events.last.first.activeOccupancyCount, 1);

      await (db.update(db.tenants)..where((t) => t.id.equals('t1'))).write(
        TenantsCompanion(deletedAt: Value(now)),
      );
      await pumpEventQueue();
      expect(events.last.first.status, RoomStatus.vacant);
      expect(events.last.first.activeOccupancyCount, 0);
    });

    test(
      'watchAll re-emits when occupancy changes from active to ended',
      () async {
        await seedProperty('p1', 'Kos A');
        await seedRoom('r1', 'p1', '01', capacity: 1);
        await seedTenant('t1', 'Andi');
        await seedOccupancy('o1', 't1', 'r1', status: 'active');

        final events = <List<RoomWithStatus>>[];
        final sub = repo.watchAll(propertyFilter: 'p1').listen(events.add);
        addTearDown(sub.cancel);

        await pumpEventQueue();
        expect(events.last.first.status, RoomStatus.full);

        await (db.update(db.occupancies)..where((o) => o.id.equals('o1')))
            .write(const OccupanciesCompanion(status: Value('ended')));
        await pumpEventQueue();
        expect(events.last.first.status, RoomStatus.vacant);
        expect(events.last.first.activeOccupancyCount, 0);
      },
    );
  });
}
