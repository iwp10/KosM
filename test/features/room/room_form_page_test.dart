import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/core/database/database.dart';
import 'package:kosm/core/errors/app_exception.dart';
import 'package:kosm/core/strings/strings.dart';
import 'package:kosm/core/theme/theme.dart';
import 'package:kosm/features/property/presentation/providers/property_providers.dart';
import 'package:kosm/features/room/domain/room.dart';
import 'package:kosm/features/room/domain/room_repository.dart';
import 'package:kosm/features/room/presentation/pages/room_form_page.dart';
import 'package:kosm/features/room/presentation/providers/room_providers.dart';

import '../../helpers/pump_helpers.dart';

class _SpyRoomRepository implements RoomRepository {
  final Future<Room> Function(Room)? onCreate;
  final Future<Room> Function(Room)? onUpdate;
  final Future<RoomWithStatus?> Function(String)? onGetById;

  _SpyRoomRepository({this.onCreate, this.onUpdate, this.onGetById});

  @override
  Future<Room> create(Room room) async {
    final handler = onCreate;
    if (handler != null) return handler(room);
    return room;
  }

  @override
  Future<Room> update(Room room) async {
    final handler = onUpdate;
    if (handler != null) return handler(room);
    return room;
  }

  @override
  Future<void> softDelete(String id) async {}

  @override
  Future<List<RoomWithStatus>> getAll({String? propertyFilter}) async =>
      const [];

  @override
  Stream<List<RoomWithStatus>> watchAll({String? propertyFilter}) =>
      Stream.value(const []);

  @override
  Future<RoomWithStatus?> getById(String id) async {
    final handler = onGetById;
    if (handler != null) return handler(id);
    return null;
  }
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

  Widget buildForm({
    String? roomId,
    RoomRepository? repo,
    String? selectedPropId = 'prop-1',
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    return ProviderScope(
      retry: (_, _) => null,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        selectedPropertyIdProvider.overrideWithValue(selectedPropId),
        if (repo != null) roomRepositoryProvider.overrideWithValue(repo),
      ],
      child: MediaQuery(
        data: MediaQueryData(textScaler: textScaler),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: RoomFormPage(roomId: roomId),
        ),
      ),
    );
  }

  testWidgets('empty submit shows inline errors for number and capacity', (
    tester,
  ) async {
    setPhoneScreen(tester);
    await tester.pumpWidget(buildForm(repo: _SpyRoomRepository()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormCapacityLabel),
      '',
    );
    await tester.tap(find.text(AppStrings.roomFormSave));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.roomFormNumberRequired), findsOneWidget);
    expect(find.text(AppStrings.roomFormCapacityMin), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('validates capacity <= 0 and negative referenceRate inline', (
    tester,
  ) async {
    setPhoneScreen(tester);
    await tester.pumpWidget(buildForm(repo: _SpyRoomRepository()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormNumberLabel),
      'A-01',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormCapacityLabel),
      '0',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormRateAmountLabel),
      '-100',
    );
    await tester.tap(find.text(AppStrings.roomFormSave));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.roomFormCapacityMin), findsOneWidget);
    expect(find.text(AppStrings.roomFormRateInvalid), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('blank referenceRate saves as null', (tester) async {
    setPhoneScreen(tester);
    Room? savedRoom;

    await tester.pumpWidget(
      buildForm(
        repo: _SpyRoomRepository(
          onCreate: (room) async {
            savedRoom = room;
            return room;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormNumberLabel),
      'A-02',
    );
    await tester.tap(find.text(AppStrings.roomFormSave));
    await tester.pumpAndSettle();

    expect(savedRoom?.number, 'A-02');
    expect(savedRoom?.referenceRate, isNull);
    await disposeApp(tester);
  });

  testWidgets('duplicate room number shows SnackBar from RoomException', (
    tester,
  ) async {
    setPhoneScreen(tester);

    await tester.pumpWidget(
      buildForm(
        repo: _SpyRoomRepository(
          onCreate: (room) async {
            throw RoomException.numberDuplicate(room.number);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormNumberLabel),
      'A-01',
    );
    await tester.tap(find.text(AppStrings.roomFormSave));
    await tester.pumpAndSettle();

    expect(
      find.text('Nomor kamar "A-01" sudah digunakan di kos ini.'),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets(
    'edit mode pre-fills fields and calls update with new updatedAt',
    (tester) async {
      setPhoneScreen(tester);
      final oldTime = DateTime.utc(2026, 12, 1);
      final existing = Room(
        id: 'r1',
        propertyId: 'prop-1',
        number: 'B-01',
        capacity: 2,
        referenceRateType: 'monthly',
        referenceRate: 1500000,
        facilities: 'AC',
        isUnderMaintenance: false,
        createdAt: oldTime,
        updatedAt: oldTime,
      );
      Room? updatedRoom;

      await tester.pumpWidget(
        buildForm(
          roomId: 'r1',
          repo: _SpyRoomRepository(
            onGetById: (_) async => RoomWithStatus(
              room: existing,
              propertyName: 'Kos Melati',
              activeOccupancyCount: 0,
              remainingSlots: 2,
              status: RoomStatus.vacant,
            ),
            onUpdate: (room) async {
              updatedRoom = room;
              return room;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.roomFormEditTitle), findsOneWidget);
      expect(find.text('B-01'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, AppStrings.roomFormCapacityLabel),
        '4',
      );
      await tester.tap(find.text(AppStrings.roomFormSave));
      await tester.pumpAndSettle();

      expect(updatedRoom?.capacity, 4);
      expect(updatedRoom?.updatedAt.isAfter(oldTime), isTrue);
      await disposeApp(tester);
    },
  );

  testWidgets('save button is disabled while submitting', (tester) async {
    setPhoneScreen(tester);
    final completer = Completer<Room>();

    await tester.pumpWidget(
      buildForm(repo: _SpyRoomRepository(onCreate: (_) => completer.future)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, AppStrings.roomFormNumberLabel),
      'C-01',
    );
    await tester.tap(find.text(AppStrings.roomFormSave));
    await tester.pump();

    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, AppStrings.roomFormSave),
    );
    expect(button.onPressed, isNull);

    completer.complete(
      Room(
        id: 'r-c1',
        propertyId: 'prop-1',
        number: 'C-01',
        capacity: 1,
        referenceRateType: 'monthly',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await tester.pumpAndSettle();
    await disposeApp(tester);
  });

  testWidgets('form renders cleanly at textScale 1.3 on 360dp width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      buildForm(
        repo: _SpyRoomRepository(),
        textScaler: const TextScaler.linear(1.3),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });
}
