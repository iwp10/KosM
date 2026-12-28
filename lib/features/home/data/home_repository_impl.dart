import '../../tenant/data/tenant_repository_impl.dart';
import '../domain/home_repository.dart';
import '../domain/home_summary.dart';
import 'home_dao.dart';

/// Implementation of [HomeRepository] reusing F1.4a Asia/Jakarta date rules
/// from [TenantRepositoryImpl.toJakartaDate] to avoid duplicating date logic.
class HomeRepositoryImpl implements HomeRepository {
  final HomeDao _dao;

  HomeRepositoryImpl(this._dao);

  /// Pure calculation of [HomeSummary] from a [HomeSummarySnapshot].
  static HomeSummary calculateSummary(
    HomeSummarySnapshot snapshot, {
    DateTime? asOf,
  }) {
    final nowUtc = DateTime.now().toUtc();
    final asOfJakarta = asOf != null
        ? TenantRepositoryImpl.toJakartaDate(asOf)
        : TenantRepositoryImpl.toJakartaDate(nowUtc);

    // Count active occupants per room and distinct active tenant IDs.
    final activeCountByRoom = <String, int>{};
    final activeTenantIds = <String>{};
    for (final occ in snapshot.activeOccupancies) {
      activeCountByRoom[occ.roomId] = (activeCountByRoom[occ.roomId] ?? 0) + 1;
      activeTenantIds.add(occ.tenantId);
    }

    int vacantRoomCount = 0;
    int availableRoomCount = 0;
    int totalCapacity = 0;
    int occupiedSlots = 0;

    for (final room in snapshot.rooms) {
      if (room.isUnderMaintenance) continue;

      final activeInRoom = activeCountByRoom[room.id] ?? 0;
      final capacity = room.capacity;

      if (activeInRoom == 0) {
        vacantRoomCount++;
      }
      if (activeInRoom < capacity) {
        availableRoomCount++;
      }
      if (capacity > 0) {
        totalCapacity += capacity;
        occupiedSlots += activeInRoom > capacity ? capacity : activeInRoom;
      }
    }

    final occupancyRatePercent = totalCapacity > 0
        ? ((occupiedSlots / totalCapacity) * 100).round()
        : null;

    int unpaidChargeCount = 0;
    int unpaidTotalAmount = 0;
    int overdueChargeCount = 0;
    int overdueTotalAmount = 0;

    for (final charge in snapshot.charges) {
      final totalPaid = snapshot.paymentsTotalByCharge[charge.id] ?? 0;
      final remaining = charge.amount - totalPaid;
      if (remaining <= 0) continue;

      final dueJakarta = TenantRepositoryImpl.toJakartaDate(charge.dueDate);
      if (dueJakarta.isBefore(asOfJakarta)) {
        overdueChargeCount++;
        overdueTotalAmount += remaining;
      } else {
        unpaidChargeCount++;
        unpaidTotalAmount += remaining;
      }
    }

    return HomeSummary(
      activeTenantCount: activeTenantIds.length,
      totalTenantCount: snapshot.totalTenantCount,
      totalRoomCount: snapshot.rooms.length,
      vacantRoomCount: vacantRoomCount,
      availableRoomCount: availableRoomCount,
      occupancyRatePercent: occupancyRatePercent,
      unpaidChargeCount: unpaidChargeCount,
      unpaidTotalAmount: unpaidTotalAmount,
      overdueChargeCount: overdueChargeCount,
      overdueTotalAmount: overdueTotalAmount,
    );
  }

  @override
  Future<HomeSummary> getSummary({
    String? propertyFilter,
    DateTime? asOf,
  }) async {
    final snapshot = await _dao.fetchSummarySnapshot(
      propertyFilter: propertyFilter,
    );
    return calculateSummary(snapshot, asOf: asOf);
  }

  @override
  Stream<HomeSummary> watchSummary({String? propertyFilter, DateTime? asOf}) {
    return _dao.watchSummaryChanges(
      () => getSummary(propertyFilter: propertyFilter, asOf: asOf),
    );
  }
}
