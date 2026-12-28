import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/app.dart';
import 'package:kosm/core/database/database.dart';
import 'package:kosm/core/strings/strings.dart';
import 'package:kosm/core/theme/theme.dart';
import 'package:kosm/core/widgets/widgets.dart';
import 'package:kosm/features/home/domain/home_repository.dart';
import 'package:kosm/features/home/domain/home_summary.dart';
import 'package:kosm/features/home/presentation/pages/home_page.dart';
import 'package:kosm/features/home/presentation/providers/home_providers.dart';

import '../../helpers/pump_helpers.dart';

class _FakeHomeRepository implements HomeRepository {
  final Stream<HomeSummary> Function(String?) _streamBuilder;

  _FakeHomeRepository(this._streamBuilder);

  @override
  Future<HomeSummary> getSummary({String? propertyFilter, DateTime? asOf}) =>
      _streamBuilder(propertyFilter).first;

  @override
  Stream<HomeSummary> watchSummary({String? propertyFilter, DateTime? asOf}) =>
      _streamBuilder(propertyFilter);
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
            name: 'Kos Graha Melati',
            address: 'Jl. Melati No. 12',
            contact: '08123456789',
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  testWidgets('HomePage displays loading skeleton initially', (tester) async {
    setPhoneScreen(tester);
    final controller = StreamController<HomeSummary>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          homeRepositoryProvider.overrideWithValue(
            _FakeHomeRepository((_) => controller.stream),
          ),
        ],
        child: MaterialApp(theme: AppTheme.lightTheme, home: const HomePage()),
      ),
    );
    await tester.pump();

    expect(find.byType(SummaryTile), findsNothing);
    expect(find.text(AppStrings.homeLoadError), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('HomePage displays empty state when no rooms or tenants exist', (
    tester,
  ) async {
    setPhoneScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const KosMApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.homeEmptyTitle), findsOneWidget);
    expect(find.text(AppStrings.homeQuickActions), findsOneWidget);
    expect(find.text(AppStrings.homeRemindersEmptyTitle), findsOneWidget);
    expect(find.text(AppStrings.homeOfflineTitle), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('HomePage displays error state and retries', (tester) async {
    setPhoneScreen(tester);
    var shouldFail = true;

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          homeRepositoryProvider.overrideWithValue(
            _FakeHomeRepository((_) {
              if (shouldFail) {
                return Stream.error(Exception('DB failure'));
              }
              return Stream.value(
                const HomeSummary(
                  activeTenantCount: 3,
                  totalTenantCount: 3,
                  totalRoomCount: 4,
                  vacantRoomCount: 1,
                  availableRoomCount: 1,
                  occupancyRatePercent: 75,
                  unpaidChargeCount: 1,
                  unpaidTotalAmount: 1500000,
                  overdueChargeCount: 1,
                  overdueTotalAmount: 500000,
                ),
              );
            }),
          ),
        ],
        child: MaterialApp(theme: AppTheme.lightTheme, home: const HomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.homeLoadError), findsOneWidget);
    shouldFail = false;

    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();

    expect(find.byType(SummaryTile), findsNWidgets(4));
    expect(find.text('Rp1.500.000'), findsOneWidget);
    expect(find.text('Rp500.000'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('HomePage renders data without overflow at textScale 1.3', (
    tester,
  ) async {
    setPhoneScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          homeRepositoryProvider.overrideWithValue(
            _FakeHomeRepository(
              (_) => Stream.value(
                const HomeSummary(
                  activeTenantCount: 18,
                  totalTenantCount: 18,
                  totalRoomCount: 20,
                  vacantRoomCount: 2,
                  availableRoomCount: 3,
                  occupancyRatePercent: 90,
                  unpaidChargeCount: 2,
                  unpaidTotalAmount: 3000000,
                  overdueChargeCount: 1,
                  overdueTotalAmount: 310000,
                ),
              ),
            ),
          ),
        ],
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: const KosMApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SummaryTile), findsNWidgets(4));
    expect(find.text('18'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Rp3.000.000'), findsOneWidget);
    expect(find.text('Rp310.000'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Quick action: Tambah Penyewa navigates to /tenants/new
    await tester.ensureVisible(find.text(AppStrings.homeActionAddTenant));
    await tester.tap(find.text(AppStrings.homeActionAddTenant));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.addTenantTitle), findsOneWidget);

    await disposeApp(tester);
  });
}
