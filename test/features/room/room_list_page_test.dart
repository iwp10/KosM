import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/core/database/database.dart';
import 'package:kosm/core/strings/strings.dart';
import 'package:kosm/core/theme/theme.dart';
import 'package:kosm/core/widgets/widgets.dart';
import 'package:kosm/features/property/presentation/providers/property_providers.dart';
import 'package:kosm/features/room/domain/room.dart';
import 'package:kosm/features/room/domain/room_repository.dart';
import 'package:kosm/features/room/presentation/pages/room_list_page.dart';
import 'package:kosm/features/room/presentation/providers/room_providers.dart';
import 'package:kosm/features/room/presentation/widgets/room_card.dart';

import '../../helpers/pump_helpers.dart';

class _FakeRoomRepository implements RoomRepository {
  final Stream<List<RoomWithStatus>> Function(String?) _streamBuilder;

  _FakeRoomRepository(this._streamBuilder);

  @override
  Future<Room> create(Room room) async => room;

  @override
  Future<Room> update(Room room) async => room;

  @override
  Future<void> softDelete(String id) async {}

  @override
  Future<List<RoomWithStatus>> getAll({String? propertyFilter}) =>
      _streamBuilder(propertyFilter).first;

  @override
  Stream<List<RoomWithStatus>> watchAll({String? propertyFilter}) =>
      _streamBuilder(propertyFilter);

  @override
  Future<RoomWithStatus?> getById(String id) async => null;
}

RoomWithStatus _buildRoom({
  required String id,
  required String number,
  String propertyName = 'Kos Melati',
  int capacity = 2,
  int active = 0,
  String rateType = 'monthly',
  int? rate = 1500000,
  String? facilities = 'AC, Kamar mandi dalam',
  bool maintenance = false,
}) {
  final now = DateTime.utc(2026, 12, 28);
  return RoomWithStatus(
    room: Room(
      id: id,
      propertyId: 'prop-1',
      number: number,
      capacity: capacity,
      referenceRateType: rateType,
      referenceRate: rate,
      facilities: facilities,
      isUnderMaintenance: maintenance,
      createdAt: now,
      updatedAt: now,
    ),
    propertyName: propertyName,
    activeOccupancyCount: active,
    remainingSlots: deriveRemainingSlots(
      capacity: capacity,
      activeOccupancyCount: active,
    ),
    status: deriveRoomStatus(
      isUnderMaintenance: maintenance,
      capacity: capacity,
      activeOccupancyCount: active,
    ),
  );
}

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 12, 28);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await db.close();
    });

    await db
        .into(db.properties)
        .insert(
          PropertiesCompanion.insert(
            id: 'prop-1',
            name: 'Kos Melati',
            address: 'Jl. Melati No. 1',
            contact: '08123456789',
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  testWidgets('RoomListPage displays static loading skeleton initially', (
    tester,
  ) async {
    setPhoneScreen(tester);
    final controller = StreamController<List<RoomWithStatus>>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          roomRepositoryProvider.overrideWithValue(
            _FakeRoomRepository((_) => controller.stream),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const RoomListPage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(RoomCard), findsNothing);
    expect(find.text(AppStrings.roomEmptyTitle), findsNothing);

    await disposeApp(tester);
  });

  testWidgets(
    'RoomListPage displays empty state with FAB when property selected',
    (tester) async {
      setPhoneScreen(tester);

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            selectedPropertyIdProvider.overrideWithValue('prop-1'),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(const [])),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.roomEmptyTitle), findsOneWidget);
      expect(find.text(AppStrings.roomEmptySubtitle), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('RoomListPage displays error state and retries', (tester) async {
    setPhoneScreen(tester);
    var shouldFail = true;

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          roomRepositoryProvider.overrideWithValue(
            _FakeRoomRepository((_) {
              if (shouldFail) {
                return Stream.error(Exception('DB error'));
              }
              return Stream.value([_buildRoom(id: 'r1', number: '01')]);
            }),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const RoomListPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.roomLoadError), findsOneWidget);
    shouldFail = false;

    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();

    expect(find.byType(RoomCard), findsOneWidget);
    expect(find.text('Kamar 01'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
    'RoomListPage renders all 4 statuses, rate, unset rate, and textScale 1.3',
    (tester) async {
      setPhoneScreen(tester);
      final rooms = [
        _buildRoom(
          id: 'r1',
          number: '01',
          capacity: 2,
          active: 0,
          rate: 1500000,
        ),
        _buildRoom(
          id: 'r2',
          number: '02',
          capacity: 3,
          active: 1,
          rateType: 'weekly',
          rate: 450000,
        ),
        _buildRoom(
          id: 'r3',
          number: '03',
          capacity: 1,
          active: 1,
          rateType: 'daily',
          rate: null,
        ),
        _buildRoom(
          id: 'r4',
          number: '04',
          capacity: 2,
          active: 0,
          maintenance: true,
          rate: 1200000,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            selectedPropertyIdProvider.overrideWithValue(null),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const RoomListPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First 3 cards are immediately visible; scroll to verify the 4th (Perbaikan)
      expect(find.byType(RoomCard), findsAtLeastNWidgets(3));
      expect(find.text('Kosong'), findsOneWidget);
      expect(find.text('Terisi Sebagian'), findsOneWidget);
      expect(find.text('Penuh'), findsOneWidget);
      expect(find.text('Sisa 2 slot'), findsNWidgets(2));
      expect(find.text('Rp1.500.000'), findsOneWidget);
      expect(find.text('Rp450.000'), findsOneWidget);
      expect(find.text(AppStrings.roomRateUnset), findsOneWidget);
      expect(find.text('Kos Melati'), findsAtLeastNWidgets(3));

      await tester.scrollUntilVisible(
        find.text('Perbaikan'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Perbaikan'), findsOneWidget);
      expect(find.text('Rp1.200.000'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    },
  );

  testWidgets(
    'SlotIndicator with capacity 12 does not overflow on 360dp width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: SlotIndicator(occupied: 5, capacity: 12),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5/12 penghuni'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await disposeApp(tester);
    },
  );

  testWidgets('RoomCard with capacity > 8 does not overflow at textScale 1.3', (
    tester,
  ) async {
    setPhoneScreen(tester);
    final rooms = [
      _buildRoom(id: 'r-big', number: 'Dorm-01', capacity: 12, active: 5),
    ];

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          selectedPropertyIdProvider.overrideWithValue(null),
          roomRepositoryProvider.overrideWithValue(
            _FakeRoomRepository((_) => Stream.value(rooms)),
          ),
        ],
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5/12 penghuni'), findsOneWidget);
    expect(find.text('Sisa 7 slot'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });

  testWidgets(
    'Toggle SegmentedButton filters to vacant and partial rooms only',
    (tester) async {
      setPhoneScreen(tester);
      final rooms = [
        _buildRoom(id: 'r-vacant', number: '01', capacity: 2, active: 0),
        _buildRoom(id: 'r-partial', number: '02', capacity: 3, active: 1),
        _buildRoom(id: 'r-full', number: '03', capacity: 1, active: 1),
        _buildRoom(
          id: 'r-maint',
          number: '04',
          capacity: 2,
          active: 0,
          maintenance: true,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RoomCard), findsNWidgets(4));

      await tester.tap(find.text(AppStrings.roomFilterAvailable));
      await tester.pumpAndSettle();

      expect(find.byType(RoomCard), findsNWidgets(2));
      expect(find.text('Kamar 01'), findsOneWidget);
      expect(find.text('Kamar 02'), findsOneWidget);
      expect(find.text('Kamar 03'), findsNothing);
      expect(find.text('Kamar 04'), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Available filter shows distinct empty state when all rooms full',
    (tester) async {
      setPhoneScreen(tester);
      final rooms = [
        _buildRoom(id: 'r-full', number: '01', capacity: 1, active: 1),
        _buildRoom(
          id: 'r-maint',
          number: '02',
          capacity: 2,
          active: 0,
          maintenance: true,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.roomFilterAvailable));
      await tester.pumpAndSettle();

      expect(find.byType(RoomCard), findsNothing);
      expect(find.text(AppStrings.roomEmptyAvailableTitle), findsOneWidget);
      expect(find.text(AppStrings.roomEmptyAvailableSubtitle), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('SegmentedButton fits cleanly at textScale 1.3 on 360dp width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rooms = [_buildRoom(id: 'r1', number: '01', capacity: 2, active: 0)];

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          roomRepositoryProvider.overrideWithValue(
            _FakeRoomRepository((_) => Stream.value(rooms)),
          ),
        ],
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.roomFilterAll), findsOneWidget);
    expect(find.text(AppStrings.roomFilterAvailable), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeApp(tester);
  });

  testWidgets('RefreshIndicator invalidates roomListProvider on both filters', (
    tester,
  ) async {
    setPhoneScreen(tester);
    var watchCalls = 0;
    final rooms = [_buildRoom(id: 'r1', number: '01', capacity: 2, active: 0)];

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          roomRepositoryProvider.overrideWithValue(
            _FakeRoomRepository((_) {
              watchCalls++;
              return Stream.value(rooms);
            }),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const RoomListPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initialCalls = watchCalls;

    // Pull to refresh on "Semua"
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(watchCalls, greaterThan(initialCalls));

    final callsAfterAllRefresh = watchCalls;

    // Switch to "Tersedia" and pull to refresh
    await tester.tap(find.text(AppStrings.roomFilterAvailable));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(watchCalls, greaterThan(callsAfterAllRefresh));

    await disposeApp(tester);
  });

  testWidgets(
    'FAB is visible when single property is selected and hidden on all',
    (tester) async {
      setPhoneScreen(tester);
      final rooms = [_buildRoom(id: 'r1', number: '01')];

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            selectedPropertyIdProvider.overrideWithValue('prop-1'),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.roomFabAddLabel), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            selectedPropertyIdProvider.overrideWithValue(null),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.roomFabAddLabel), findsNothing);

      // Tapping a card in "Semua Kos" mode shows SnackBar
      await tester.tap(find.byType(RoomCard));
      await tester.pump();
      expect(find.text(AppStrings.roomSelectPropertyFirst), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'FAB is visible when single property is selected and hidden on all',
    (tester) async {
      setPhoneScreen(tester);
      final rooms = [_buildRoom(id: 'r1', number: '01')];

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            selectedPropertyIdProvider.overrideWithValue('prop-1'),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.roomFabAddLabel), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            selectedPropertyIdProvider.overrideWithValue(null),
            roomRepositoryProvider.overrideWithValue(
              _FakeRoomRepository((_) => Stream.value(rooms)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RoomListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.roomFabAddLabel), findsNothing);

      // Tapping a card in "Semua Kos" mode shows SnackBar
      await tester.tap(find.byType(RoomCard));
      await tester.pump();
      expect(find.text(AppStrings.roomSelectPropertyFirst), findsOneWidget);

      await disposeApp(tester);
    },
  );
}
