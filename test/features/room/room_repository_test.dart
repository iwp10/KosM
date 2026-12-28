import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/core/database/app_database.dart';
import 'package:kosm/features/property/presentation/providers/property_providers.dart';
import 'package:kosm/features/room/data/room_dao.dart';
import 'package:kosm/features/room/data/room_repository_impl.dart';
import 'package:kosm/features/room/domain/room.dart';
import 'package:kosm/features/room/presentation/providers/room_providers.dart';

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
    int capacity = 1,
    String rateType = 'monthly',
    int? rate,
    String? facilities,
    bool maintenance = false,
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
            referenceRateType: rateType,
            referenceRate: Value(rate),
            facilities: Value(facilities),
            isUnderMaintenance: Value(maintenance),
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

  group('Pure room derivation functions', () {
    test('deriveRemainingSlots clamps to zero when full or over capacity', () {
      expect(deriveRemainingSlots(capacity: 3, activeOccupancyCount: 0), 3);
      expect(deriveRemainingSlots(capacity: 3, activeOccupancyCount: 2), 1);
      expect(deriveRemainingSlots(capacity: 3, activeOccupancyCount: 3), 0);
      expect(deriveRemainingSlots(capacity: 2, activeOccupancyCount: 5), 0);
      expect(deriveRemainingSlots(capacity: 0, activeOccupancyCount: 0), 0);
    });

    test('deriveRoomStatus handles maintenance, vacant, partial, and full', () {
      expect(
        deriveRoomStatus(
          isUnderMaintenance: true,
          capacity: 2,
          activeOccupancyCount: 0,
        ),
        RoomStatus.maintenance,
      );
      expect(
        deriveRoomStatus(
          isUnderMaintenance: true,
          capacity: 2,
          activeOccupancyCount: 2,
        ),
        RoomStatus.maintenance,
      );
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
      expect(
        deriveRoomStatus(
          isUnderMaintenance: false,
          capacity: 1,
          activeOccupancyCount: 3,
        ),
        RoomStatus.full,
      );
    });
  });

  group('RoomRepositoryImpl', () {
    test('returns empty list when property has no rooms', () async {
      await seedProperty('p1', 'Kos Melati');

      final rooms = await repo.getAll(propertyFilter: 'p1');
      expect(rooms, isEmpty);
    });

    test(
      'filters by property_id and combines on all with propertyName',
      () async {
        await seedProperty('p1', 'Kos Anggrek');
        await seedProperty('p2', 'Kos Melati');
        await seedRoom('r1', 'p1', '01', rate: 1500000);
        await seedRoom('r2', 'p2', '01', rate: 1200000);

        final onlyP1 = await repo.getAll(propertyFilter: 'p1');
        expect(onlyP1.length, 1);
        expect(onlyP1.first.room.id, 'r1');
        expect(onlyP1.first.propertyName, 'Kos Anggrek');

        final allRooms = await repo.getAll(propertyFilter: 'all');
        expect(allRooms.length, 2);
        expect(allRooms.map((r) => r.room.id).toList(), ['r1', 'r2']);
      },
    );

    test(
      'computes occupancy counts, remaining slots, and all 4 statuses',
      () async {
        await seedProperty('p1', 'Kos Melati');
        await seedRoom('r-vacant', 'p1', '01', capacity: 2);
        await seedRoom('r-partial', 'p1', '02', capacity: 3);
        await seedRoom('r-full', 'p1', '03', capacity: 1);
        await seedRoom('r-maint', 'p1', '04', capacity: 2, maintenance: true);

        await seedTenant('t1', 'Andi');
        await seedTenant('t2', 'Budi');
        await seedTenant('t3', 'Citra');
        await seedTenant('t4', 'Dina');

        await seedOccupancy('o1', 't1', 'r-partial');
        await seedOccupancy('o2', 't2', 'r-partial');
        await seedOccupancy('o3', 't3', 'r-full');
        await seedOccupancy(
          'o4',
          't4',
          'r-maint',
        ); // maintenance WITH active occ
        await seedOccupancy('o-ended', 't1', 'r-vacant', status: 'ended');

        final rooms = await repo.getAll(propertyFilter: 'p1');
        final byId = {for (final r in rooms) r.room.id: r};

        expect(byId['r-vacant']!.status, RoomStatus.vacant);
        expect(byId['r-vacant']!.activeOccupancyCount, 0);
        expect(byId['r-vacant']!.remainingSlots, 2);

        expect(byId['r-partial']!.status, RoomStatus.partial);
        expect(byId['r-partial']!.activeOccupancyCount, 2);
        expect(byId['r-partial']!.remainingSlots, 1);

        expect(byId['r-full']!.status, RoomStatus.full);
        expect(byId['r-full']!.activeOccupancyCount, 1);
        expect(byId['r-full']!.remainingSlots, 0);

        expect(byId['r-maint']!.status, RoomStatus.maintenance);
        expect(byId['r-maint']!.activeOccupancyCount, 1);
        expect(byId['r-maint']!.remainingSlots, 1);
      },
    );

    test(
      'excludes soft-deleted properties, rooms, occupancies, and tenants',
      () async {
        await seedProperty('p1', 'Kos Aktif');
        await seedProperty('p-del', 'Kos Dihapus', deletedAt: now);

        await seedRoom('r1', 'p1', '01', capacity: 2);
        await seedRoom('r-del', 'p1', '02', deletedAt: now);
        await seedRoom('r-del-prop', 'p-del', '01');

        await seedTenant('t1', 'Andi');
        await seedTenant('t-del', 'Dihapus', deletedAt: now);

        await seedOccupancy('o1', 't1', 'r1');
        await seedOccupancy('o-del', 't1', 'r1', deletedAt: now);
        await seedOccupancy('o-del-tenant', 't-del', 'r1');

        final rooms = await repo.getAll(propertyFilter: 'all');
        expect(rooms.length, 1);
        expect(rooms.first.room.id, 'r1');
        expect(rooms.first.activeOccupancyCount, 1);
        expect(rooms.first.remainingSlots, 1);
        expect(rooms.first.status, RoomStatus.partial);
      },
    );

    test('orders stably by property name, room number, then id', () async {
      await seedProperty('p2', 'Kos Z');
      await seedProperty('p1', 'Kos A');

      await seedRoom('r-z1', 'p2', '01');
      await seedRoom('r-a2', 'p1', '02');
      await seedRoom('r-a1', 'p1', '01');

      final rooms = await repo.getAll(propertyFilter: 'all');
      expect(rooms.map((r) => r.room.id).toList(), ['r-a1', 'r-a2', 'r-z1']);
    });

    test(
      'handles corrupt activeOccupancyCount > capacity and capacity == 0',
      () async {
        await seedProperty('p1', 'Kos Edge');
        await seedRoom('r-over', 'p1', '01', capacity: 1);
        await seedRoom('r-zero', 'p1', '02', capacity: 0);
        await seedTenant('t1', 'Andi');
        await seedTenant('t2', 'Budi');
        await seedOccupancy('o1', 't1', 'r-over');
        await seedOccupancy('o2', 't2', 'r-over');

        final rooms = await repo.getAll(propertyFilter: 'p1');
        final byId = {for (final r in rooms) r.room.id: r};

        final over = byId['r-over'];
        expect(over?.activeOccupancyCount, 2);
        expect(over?.remainingSlots, 0);
        expect(over?.status, RoomStatus.full);

        final zero = byId['r-zero'];
        expect(zero?.activeOccupancyCount, 0);
        expect(zero?.remainingSlots, 0);
        expect(zero?.status, RoomStatus.full);
      },
    );

    test(
      'handles corrupt activeOccupancyCount > capacity and capacity == 0',
      () async {
        await seedProperty('p1', 'Kos Edge');
        await seedRoom('r-over', 'p1', '01', capacity: 1);
        await seedRoom('r-zero', 'p1', '02', capacity: 0);
        await seedTenant('t1', 'Andi');
        await seedTenant('t2', 'Budi');
        await seedOccupancy('o1', 't1', 'r-over');
        await seedOccupancy('o2', 't2', 'r-over');

        final rooms = await repo.getAll(propertyFilter: 'p1');
        final byId = {for (final r in rooms) r.room.id: r};

        final over = byId['r-over'];
        expect(over?.activeOccupancyCount, 2);
        expect(over?.remainingSlots, 0);
        expect(over?.status, RoomStatus.full);

        final zero = byId['r-zero'];
        expect(zero?.activeOccupancyCount, 0);
        expect(zero?.remainingSlots, 0);
        expect(zero?.status, RoomStatus.full);
      },
    );

    test('getById returns null for missing or soft-deleted room', () async {
      await seedProperty('p1', 'Kos A');
      await seedRoom('r1', 'p1', '01');
      await seedRoom('r-del', 'p1', '02', deletedAt: now);

      final found = await repo.getById('r1');
      expect(found?.room.number, '01');
      expect(await repo.getById('r-del'), isNull);
      expect(await repo.getById('missing'), isNull);
    });

    test('watchAll re-emits when rooms or occupancies change', () async {
      await seedProperty('p1', 'Kos A');
      await seedTenant('t1', 'Andi');

      final events = <List<RoomWithStatus>>[];
      final sub = repo.watchAll(propertyFilter: 'p1').listen(events.add);
      addTearDown(sub.cancel);

      await pumpEventQueue();
      expect(events.last, isEmpty);

      await seedRoom('r1', 'p1', '01', capacity: 1);
      await pumpEventQueue();
      expect(events.last.length, 1);
      expect(events.last.first.status, RoomStatus.vacant);

      await seedOccupancy('o1', 't1', 'r1');
      await pumpEventQueue();
      expect(events.last.first.status, RoomStatus.full);
      expect(events.last.first.activeOccupancyCount, 1);
    });

    test(
      'roomListProvider follows activePropertyProvider across new container',
      () async {
        await seedProperty('p1', 'Kos A');
        await seedProperty('p2', 'Kos B');
        await seedRoom('r1', 'p1', '01');
        await seedRoom('r2', 'p2', '01');
        await seedRoom('r3', 'p2', '02');

        final container1 = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container1.dispose);
        await container1.read(activePropertyProvider.future);
        await container1
            .read(activePropertyProvider.notifier)
            .setActiveProperty('p2');

        final container2 = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container2.dispose);
        final sub = container2.listen(roomListProvider, (_, _) {});
        addTearDown(sub.close);
        await container2.read(activePropertyProvider.future);
        final rooms = await container2.read(roomListProvider.future);

        expect(rooms.length, 2);
        expect(rooms.every((r) => r.room.propertyId == 'p2'), isTrue);
      },
    );
  });
}
