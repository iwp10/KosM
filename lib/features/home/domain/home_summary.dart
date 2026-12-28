/// Immutable domain model representing the dashboard summary on Beranda (F1.2).
/// All counts and totals are derived from local SQLite records, never stored.
class HomeSummary {
  final int activeTenantCount;
  final int totalTenantCount;
  final int totalRoomCount;
  final int vacantRoomCount;
  final int availableRoomCount;
  final int? occupancyRatePercent;
  final int unpaidChargeCount;
  final int unpaidTotalAmount;
  final int overdueChargeCount;
  final int overdueTotalAmount;

  const HomeSummary({
    required this.activeTenantCount,
    required this.totalTenantCount,
    required this.totalRoomCount,
    required this.vacantRoomCount,
    required this.availableRoomCount,
    this.occupancyRatePercent,
    required this.unpaidChargeCount,
    required this.unpaidTotalAmount,
    required this.overdueChargeCount,
    required this.overdueTotalAmount,
  });

  const HomeSummary.empty()
    : activeTenantCount = 0,
      totalTenantCount = 0,
      totalRoomCount = 0,
      vacantRoomCount = 0,
      availableRoomCount = 0,
      occupancyRatePercent = null,
      unpaidChargeCount = 0,
      unpaidTotalAmount = 0,
      overdueChargeCount = 0,
      overdueTotalAmount = 0;

  /// Returns true if there is no room, tenant, or charge data to display yet.
  bool get isEmpty =>
      totalRoomCount == 0 &&
      totalTenantCount == 0 &&
      unpaidChargeCount == 0 &&
      overdueChargeCount == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeSummary &&
          runtimeType == other.runtimeType &&
          activeTenantCount == other.activeTenantCount &&
          totalTenantCount == other.totalTenantCount &&
          totalRoomCount == other.totalRoomCount &&
          vacantRoomCount == other.vacantRoomCount &&
          availableRoomCount == other.availableRoomCount &&
          occupancyRatePercent == other.occupancyRatePercent &&
          unpaidChargeCount == other.unpaidChargeCount &&
          unpaidTotalAmount == other.unpaidTotalAmount &&
          overdueChargeCount == other.overdueChargeCount &&
          overdueTotalAmount == other.overdueTotalAmount;

  @override
  int get hashCode => Object.hash(
    activeTenantCount,
    totalTenantCount,
    totalRoomCount,
    vacantRoomCount,
    availableRoomCount,
    occupancyRatePercent,
    unpaidChargeCount,
    unpaidTotalAmount,
    overdueChargeCount,
    overdueTotalAmount,
  );
}
