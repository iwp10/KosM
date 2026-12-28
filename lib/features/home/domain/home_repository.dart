import 'home_summary.dart';

/// Repository contract for reading derived dashboard summary metrics on Beranda.
abstract class HomeRepository {
  /// Fetches a snapshot of [HomeSummary] for the given [propertyFilter].
  /// Pass `null` (or `'all'`) to aggregate across all non-deleted properties.
  /// [asOf] overrides the reference date (evaluated in Asia/Jakarta) for testing.
  Future<HomeSummary> getSummary({String? propertyFilter, DateTime? asOf});

  /// Watches [HomeSummary] reactively, re-emitting whenever any source table changes.
  Stream<HomeSummary> watchSummary({String? propertyFilter, DateTime? asOf});
}
