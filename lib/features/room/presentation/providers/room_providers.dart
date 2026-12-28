import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database.dart';
import '../../../property/presentation/providers/property_providers.dart';
import '../../data/room_dao.dart';
import '../../data/room_repository_impl.dart';
import '../../domain/room.dart';
import '../../domain/room_repository.dart';

/// Provider for [RoomDao].
final roomDaoProvider = Provider<RoomDao>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return RoomDao(db);
});

/// Provider for [RoomRepository].
final roomRepositoryProvider = Provider<RoomRepository>((ref) {
  final dao = ref.watch(roomDaoProvider);
  return RoomRepositoryImpl(dao);
});

/// Stream provider for rooms scoped to the active property.
/// Awaits [activePropertyProvider.future] before subscribing so it never queries prematurely.
final roomListProvider = StreamProvider<List<RoomWithStatus>>((ref) async* {
  final activeProperty = await ref.watch(activePropertyProvider.future);
  final repo = ref.watch(roomRepositoryProvider);
  final propertyFilter = activeProperty == 'all' ? null : activeProperty;
  yield* repo.watchAll(propertyFilter: propertyFilter);
});

/// Derived provider containing only available rooms (`vacant` or `partial`).
/// Preserves the original ordering from [roomListProvider].
final availableRoomsProvider = Provider<List<RoomWithStatus>>((ref) {
  final rooms = ref.watch(roomListProvider).value ?? const [];
  return rooms
      .where(
        (r) => r.status == RoomStatus.vacant || r.status == RoomStatus.partial,
      )
      .toList();
});

/// Fetches a single room with derived status by [id] for the edit form (F2.4).
final roomByIdProvider = FutureProvider.family<RoomWithStatus?, String>((
  ref,
  id,
) {
  final repo = ref.watch(roomRepositoryProvider);
  return repo.getById(id);
});
