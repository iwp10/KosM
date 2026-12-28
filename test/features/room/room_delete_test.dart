import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/core/database/app_database.dart';
import 'package:kosm/core/errors/app_exception.dart';
import 'package:kosm/features/room/data/room_dao.dart';
import 'package:kosm/features/room/data/room_repository_impl.dart';
import 'package:kosm/features/room/domain/room.dart';

void main() {
  late AppDatabase db;
  late RoomDao dao;
  late RoomRepositoryImpl repo;
  final baseTime = DateTime.utc(2026, 12, 20, 3, 0);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dao = RoomDao(db);
    repo = RoomRepositoryImpl(dao);
    addTearDown(() async {
      await db.close();
    });

    await db
        .into(db.properties)
        .insert(
          PropertiesCompanion.insert(
            id: 'p1',
            name: 'Kos Melati',
            address: 'Jl. Melati No. 1',
            contact: '08123456789',
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
  });

  Room makeRoom({
    String id = '',
    String propertyId = 'p1',
    String number = 'A-01',
    int capacity = 2,
    String rateType = 'monthly',
    int? rate = 1500000,
    String? facilities,
    bool maintenance = false,
  }) {
    return Room(
      id: id,
      propertyId: propertyId,
      number: number,
      capacity: capacity,
      referenceRateType: rateType,
      referenceRate: rate,
      facilities: facilities,
      isUnderMaintenance: maintenance,
      createdAt: baseTime,
      updatedAt: baseTime,
    );
  }

  Future<void> seedTenant(String id, {DateTime? deletedAt}) {
    return db
        .into(db.tenants)
        .insert(
          TenantsCompanion.insert(
            id: id,
            name: 'Tenant $id',
            phone: '+6281234567890',
            createdAt: baseTime,
            updatedAt: baseTime,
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
            startDate: baseTime,
            rateType: 'monthly',
            rateAmount: 1000000,
            status: status,
            createdAt: baseTime,
            updatedAt: baseTime,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  group('Room create / update / softDelete (F2.4)', () {
    test(
      'create persists room and rejects duplicate number in same property',
      () async {
        final created = await repo.create(makeRoom(number: 'A-01'));
        expect(created.id, isNotEmpty);
        expect(created.number, 'A-01');

        await expectLater(
          repo.create(makeRoom(number: 'A-01')),
          throwsA(isA<RoomNumberDuplicateException>()),
        );
      },
    );

    test(
      'create validates required number, capacity >= 1, and rate >= 0',
      () async {
        await expectLater(
          repo.create(makeRoom(number: '   ')),
          throwsA(isA<RoomValidationException>()),
        );
        await expectLater(
          repo.create(makeRoom(number: 'A-02', capacity: 0)),
          throwsA(isA<RoomValidationException>()),
        );
        await expectLater(
          repo.create(makeRoom(number: 'A-03', rate: -100)),
          throwsA(isA<RoomValidationException>()),
        );
      },
    );

    test(
      'softDelete sets deletedAt and hides room without active occupancy',
      () async {
        final created = await repo.create(makeRoom(number: 'B-01'));
        await repo.softDelete(created.id);

        final all = await repo.getAll(propertyFilter: 'p1');
        expect(all, isEmpty);

        final raw = await (db.select(
          db.rooms,
        )..where((r) => r.id.equals(created.id))).getSingle();
        expect(raw.deletedAt, isNotNull);
      },
    );

    test(
      'softDelete throws RoomOccupiedException when room has active occupancy',
      () async {
        final created = await repo.create(makeRoom(number: 'B-02'));
        await seedTenant('t1');
        await seedOccupancy('o1', 't1', created.id, status: 'active');

        await expectLater(
          repo.softDelete(created.id),
          throwsA(isA<RoomOccupiedException>()),
        );

        expect((await repo.getAll(propertyFilter: 'p1')).length, 1);
      },
    );

    test('softDelete succeeds when occupancy is ended', () async {
      final created = await repo.create(makeRoom(number: 'B-03'));
      await seedTenant('t1');
      await seedOccupancy('o1', 't1', created.id, status: 'ended');

      await repo.softDelete(created.id);
      expect(await repo.getAll(propertyFilter: 'p1'), isEmpty);
    });

    test('softDelete succeeds when active occupancy belongs to soft-deleted tenant', () async {
      final created = await repo.create(makeRoom(number: 'B-04'));
      await seedTenant('t-del', deletedAt: baseTime);
      await seedOccupancy('o1', 't-del', created.id, status: 'active');

      await repo.softDelete(created.id);
      expect(await repo.getAll(propertyFilter: 'p1'), isEmpty);
    });

    test(
      'update preserves id, propertyId, and createdAt while updating updatedAt',
      () async {
        final created = await repo.create(
          makeRoom(number: 'C-01', capacity: 1),
        );
        final modified = Room(
          id: created.id,
          propertyId: 'other-property-ignored',
          number: 'C-01',
          capacity: 3,
          referenceRateType: 'weekly',
          referenceRate: 500000,
          facilities: 'AC',
          isUnderMaintenance: true,
          createdAt: DateTime.utc(2020, 1, 1), // should be ignored
          updatedAt: created.updatedAt,
        );

        final updated = await repo.update(modified);
        expect(updated.id, created.id);
        expect(updated.propertyId, 'p1');
        // Drift SQLite stores DateTime with 1-second precision.
        expect(
          updated.createdAt.millisecondsSinceEpoch ~/ 1000,
          created.createdAt.millisecondsSinceEpoch ~/ 1000,
        );
        expect(updated.capacity, 3);
        expect(updated.referenceRateType, 'weekly');
        expect(updated.referenceRate, 500000);
        expect(updated.isUnderMaintenance, isTrue);
        expect(updated.updatedAt.isAtSameMomentAs(created.updatedAt), isFalse);
      },
    );
  });
}
