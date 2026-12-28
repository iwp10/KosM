import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database.dart';
import '../../../property/presentation/providers/property_providers.dart';
import '../../data/home_dao.dart';
import '../../data/home_repository_impl.dart';
import '../../domain/home_repository.dart';
import '../../domain/home_summary.dart';

/// Provider for [HomeDao].
final homeDaoProvider = Provider<HomeDao>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return HomeDao(db);
});

/// Provider for [HomeRepository].
final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  final dao = ref.watch(homeDaoProvider);
  return HomeRepositoryImpl(dao);
});

/// Stream provider for [HomeSummary] scoped to the active property.
/// Awaits [activePropertyProvider.future] before subscribing so it never queries prematurely.
final homeSummaryProvider = StreamProvider<HomeSummary>((ref) async* {
  final activeProperty = await ref.watch(activePropertyProvider.future);
  final repo = ref.watch(homeRepositoryProvider);
  final propertyFilter = activeProperty == 'all' ? null : activeProperty;
  yield* repo.watchSummary(propertyFilter: propertyFilter);
});
