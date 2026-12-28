import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/core/database/app_database.dart';
import 'package:kosm/features/home/data/home_dao.dart';
import 'package:kosm/features/home/data/home_repository_impl.dart';
import 'package:kosm/features/home/presentation/providers/home_providers.dart';
import 'package:kosm/features/property/presentation/providers/property_providers.dart';

void main() {
  late AppDatabase db;
  late HomeDao dao;
  late HomeRepositoryImpl repo;
  final now = DateTime.utc(2026, 12, 28, 3, 0); // 10:00 WIB on 2026-12-28

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dao = HomeDao(db);
    repo = HomeRepositoryImpl(dao);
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
            referenceRateType: 'monthly',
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

  Future<void> seedCharge(
    String id,
    String occupancyId, {
    required int amount,
    required DateTime dueDate,
    DateTime? deletedAt,
  }) {
    return db
        .into(db.charges)
        .insert(
          ChargesCompanion.insert(
            id: id,
            occupancyId: occupancyId,
            type: 'rent',
            description: 'Sewa Desember',
            amount: amount,
            periodStart: dueDate,
            periodEnd: dueDate.add(const Duration(days: 30)),
            dueDate: dueDate,
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> seedPayment(
    String id,
    String chargeId, {
    required int amount,
    DateTime? deletedAt,
  }) {
    return db
        .into(db.payments)
        .insert(
          PaymentsCompanion.insert(
            id: id,
            chargeId: chargeId,
            amount: amount,
            paidAt: now,
            method: 'cash',
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  group('HomeRepositoryImpl summary calculations', () {
    test(
      'returns empty summary when property has no rooms or tenants',
      () async {
        await seedProperty('p1', 'Kos Melati');

        final summary = await repo.getSummary(propertyFilter: 'p1', asOf: now);
        expect(summary.isEmpty, isTrue);
        expect(summary.activeTenantCount, 0);
        expect(summary.availableRoomCount, 0);
        expect(summary.vacantRoomCount, 0);
        expect(summary.unpaidChargeCount, 0);
        expect(summary.overdueChargeCount, 0);
      },
    );

    test(
      'calculates room availability, occupancy rate, and excludes maintenance',
      () async {
        await seedProperty('p1', 'Kos A');
        await seedRoom('r1', 'p1', '01', capacity: 1); // full
        await seedRoom('r2', 'p1', '02', capacity: 2); // partial (1/2)
        await seedRoom('r3', 'p1', '03', capacity: 1); // vacant
        await seedRoom(
          'r4',
          'p1',
          '04',
          capacity: 1,
          maintenance: true,
        ); // excluded

        await seedTenant('t1', 'Andi');
        await seedTenant('t2', 'Budi');
        await seedOccupancy('o1', 't1', 'r1');
        await seedOccupancy('o2', 't2', 'r2');

        final summary = await repo.getSummary(propertyFilter: 'p1', asOf: now);
        expect(summary.totalRoomCount, 4);
        expect(summary.vacantRoomCount, 1); // r3 only
        expect(summary.availableRoomCount, 2); // r2 + r3
        expect(summary.activeTenantCount, 2);
        expect(summary.occupancyRatePercent, 50); // 2 / (1+2+1) = 50%
      },
    );

    test(
      'applies Asia/Jakarta overdue boundary and partial payment remainders',
      () async {
        await seedProperty('p1', 'Kos A');
        await seedRoom('r1', 'p1', '01');
        await seedTenant('t1', 'Andi');
        await seedOccupancy('o1', 't1', 'r1');

        // Yesterday WIB (2026-12-27): overdue
        await seedCharge(
          'c-overdue',
          'o1',
          amount: 1000000,
          dueDate: DateTime.utc(2026, 12, 27, 16, 0), // 23:00 WIB on 27 Dec
        );
        await seedPayment('pay-1', 'c-overdue', amount: 300000);

        // Today WIB (2026-12-28 00:30 WIB = 2026-12-27 17:30 UTC): unpaid, NOT overdue
        await seedCharge(
          'c-today',
          'o1',
          amount: 500000,
          dueDate: DateTime.utc(2026, 12, 27, 17, 30),
        );

        // Fully paid overdue date: ignored
        await seedCharge(
          'c-paid',
          'o1',
          amount: 200000,
          dueDate: DateTime.utc(2026, 12, 20, 0, 0),
        );
        await seedPayment('pay-2', 'c-paid', amount: 200000);

        final summary = await repo.getSummary(propertyFilter: 'p1', asOf: now);
        expect(summary.overdueChargeCount, 1);
        expect(summary.overdueTotalAmount, 700000);
        expect(summary.unpaidChargeCount, 1);
        expect(summary.unpaidTotalAmount, 500000);
      },
    );

    test('filters strictly by property and combines on all', () async {
      await seedProperty('p1', 'Kos A');
      await seedProperty('p2', 'Kos B');
      await seedRoom('r1', 'p1', '01');
      await seedRoom('r2', 'p2', '01');
      await seedTenant('t1', 'Andi');
      await seedTenant('t2', 'Budi');
      await seedOccupancy('o1', 't1', 'r1');
      await seedOccupancy('o2', 't2', 'r2');

      final sumA = await repo.getSummary(propertyFilter: 'p1', asOf: now);
      final sumB = await repo.getSummary(propertyFilter: 'p2', asOf: now);
      final sumAll = await repo.getSummary(propertyFilter: 'all', asOf: now);

      expect(sumA.activeTenantCount, 1);
      expect(sumA.totalRoomCount, 1);
      expect(sumB.activeTenantCount, 1);
      expect(sumB.totalRoomCount, 1);
      expect(sumAll.activeTenantCount, 2);
      expect(sumAll.totalRoomCount, 2);
    });

    test('ignores soft-deleted properties, rooms, tenants, occupancies, charges, payments', () async {
      await seedProperty('p1', 'Kos A');
      await seedProperty('p-del', 'Kos Hapus', deletedAt: now);
      await seedRoom('r1', 'p1', '01');
      await seedRoom('r-del', 'p1', '02', deletedAt: now);
      await seedRoom('r-in-del-prop', 'p-del', '01');
      await seedTenant('t1', 'Andi');
      await seedTenant('t-del', 'Hapus', deletedAt: now);
      await seedOccupancy('o1', 't1', 'r1');
      await seedOccupancy('o-del', 't-del', 'r1', deletedAt: now);
      await seedCharge(
        'c1',
        'o1',
        amount: 400000,
        dueDate: DateTime.utc(2026, 12, 20),
      );
      await seedCharge(
        'c-del',
        'o1',
        amount: 999000,
        dueDate: DateTime.utc(2026, 11, 20),
        deletedAt: now,
      );
      await seedPayment('pay-del', 'c1', amount: 400000, deletedAt: now);

      final summary = await repo.getSummary(propertyFilter: 'all', asOf: now);
      expect(summary.totalRoomCount, 1);
      expect(summary.activeTenantCount, 1);
      expect(summary.totalTenantCount, 1);
      expect(summary.overdueChargeCount, 1);
      expect(summary.overdueTotalAmount, 400000);
    });

    test('watchSummary re-emits when source tables change', () async {
      await seedProperty('p1', 'Kos A');
      final stream = repo.watchSummary(propertyFilter: 'p1', asOf: now);
      final events = <int>[];
      final sub = stream.listen((s) => events.add(s.totalRoomCount));
      addTearDown(sub.cancel);

      await pumpEventQueue();
      expect(events.last, 0);

      await seedRoom('r1', 'p1', '01');
      await pumpEventQueue();
      expect(events.last, 1);
    });

    test('homeSummaryProvider persists active property across new ProviderContainer', () async {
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
      final sub = container2.listen(homeSummaryProvider, (_, _) {});
      addTearDown(sub.close);
      await container2.read(activePropertyProvider.future);
      final summary = await container2.read(homeSummaryProvider.future);

      expect(summary.totalRoomCount, 2);
    });
  });
}
