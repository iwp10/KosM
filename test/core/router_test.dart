import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosm/app.dart';
import 'package:kosm/core/database/database.dart';
import 'package:kosm/core/router/app_router.dart';
import 'package:kosm/core/strings/strings.dart';
import 'package:kosm/features/room/presentation/pages/room_form_page.dart';
import 'package:kosm/features/room/presentation/pages/room_list_page.dart';

import '../helpers/pump_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await db.close();
    });
  });

  Widget buildApp() {
    return ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: const KosMApp(),
    );
  }

  testWidgets(
    'Router redirects to /onboarding when database has no properties',
    (tester) async {
      setPhoneScreen(tester);

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Verify redirected to onboarding
      expect(find.text('Selamat Datang di KosM'), findsOneWidget);
      expect(find.text('Simpan & Mulai Kelola'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Router shell bottom navigation switches tabs correctly when property exists',
    (tester) async {
      setPhoneScreen(tester);

      // Seed a property so shell renders on /home
      final now = DateTime.now().toUtc();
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

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Verify initial route is /home and shows HomePage
      expect(find.text('Beranda'), findsAtLeastNWidgets(1));
      expect(find.text(AppStrings.homeQuickActions), findsOneWidget);
      expect(find.text(AppStrings.homeOfflineTitle), findsOneWidget);

      // Verify all 5 navigation tabs exist
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Beranda'), findsAtLeastNWidgets(1));
      expect(find.text('Penyewa'), findsOneWidget);
      expect(find.text('Kamar'), findsOneWidget);
      expect(find.text('Bayar'), findsOneWidget);
      expect(find.text('Lainnya'), findsOneWidget);

      // Switch to Penyewa tab
      await tester.tap(find.text('Penyewa'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.emptyTenantsTitle), findsOneWidget);

      // Switch to Kamar tab
      await tester.tap(find.text('Kamar'));
      await tester.pumpAndSettle();
      expect(find.byType(RoomListPage), findsOneWidget);
      expect(find.text(AppStrings.roomEmptyTitle), findsOneWidget);

      // Switch to Bayar tab
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();
      expect(find.text('Tagihan & Bayar'), findsAtLeastNWidgets(1));
      expect(
        find.text('Pencatatan tagihan dan pembayaran di sini.'),
        findsOneWidget,
      );

      // Switch to Lainnya tab
      await tester.tap(find.text('Lainnya'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.moreMenuTitle), findsAtLeastNWidgets(1));
      expect(find.text(AppStrings.moreMenuDesc), findsOneWidget);
      expect(find.text(AppStrings.manageProperties), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Router navigates to /tenants/new, /tenants/:id, and /tenants/:id/edit',
    (tester) async {
      setPhoneScreen(tester);

      final now = DateTime.utc(2026, 11, 7);
      await db
          .into(db.properties)
          .insert(
            PropertiesCompanion.insert(
              id: 'prop-1',
              name: 'Kos Melati',
              address: 'Alamat',
              contact: '0812',
              createdAt: now,
              updatedAt: now,
            ),
          );

      await db
          .into(db.tenants)
          .insert(
            TenantsCompanion.insert(
              id: 't-router-1',
              name: 'Budi Router',
              phone: '081234567890',
              createdAt: now,
              updatedAt: now,
            ),
          );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Go to /tenants/new
      appRouter.go('/tenants/new');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.addTenantTitle), findsOneWidget);

      // Go to /tenants/t-router-1
      appRouter.go('/tenants/t-router-1');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.tenantDetailTitle), findsOneWidget);
      expect(find.text('Budi Router'), findsOneWidget);

      // Go to /tenants/t-router-1/edit
      appRouter.go('/tenants/t-router-1/edit');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.editTenantTitle), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('Router resolves /rooms/new and /rooms/:id to RoomFormPage', (
    tester,
  ) async {
    setPhoneScreen(tester);
    final now = DateTime.utc(2026, 12, 28);
    await db
        .into(db.properties)
        .insert(
          PropertiesCompanion.insert(
            id: 'prop-1',
            name: 'Kos Melati',
            address: 'Alamat',
            contact: '0812',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.rooms)
        .insert(
          RoomsCompanion.insert(
            id: 'room-1',
            propertyId: 'prop-1',
            number: 'A-01',
            referenceRateType: 'monthly',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    appRouter.go('/rooms/new');
    await tester.pumpAndSettle();
    expect(find.byType(RoomFormPage), findsOneWidget);
    expect(find.text(AppStrings.roomFormCreateTitle), findsOneWidget);

    appRouter.go('/rooms/room-1');
    await tester.pumpAndSettle();
    expect(find.byType(RoomFormPage), findsOneWidget);
    expect(find.text(AppStrings.roomFormEditTitle), findsOneWidget);

    await disposeApp(tester);
  });
}
