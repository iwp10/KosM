import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../property/presentation/providers/property_providers.dart';
import '../providers/room_providers.dart';
import '../widgets/room_card.dart';

/// Filter options for the room list screen (F2.3).
enum RoomFilter { all, available }

/// Screen displaying the list of rooms with capacity, remaining slots,
/// reference rate, derived status (F2.1), and All / Available filter (F2.3).
class RoomListPage extends ConsumerStatefulWidget {
  const RoomListPage({super.key});

  @override
  ConsumerState<RoomListPage> createState() => _RoomListPageState();
}

class _RoomListPageState extends ConsumerState<RoomListPage> {
  RoomFilter _filter = RoomFilter.all;

  @override
  Widget build(BuildContext context) {
    final roomsAsync = ref.watch(roomListProvider);
    final availableRooms = ref.watch(availableRoomsProvider);
    final selectedPropertyId = ref.watch(selectedPropertyIdProvider);
    final showPropertyName = selectedPropertyId == null;

    return Scaffold(
      appBar: AppBar(title: const PropertyAwareAppBarTitle()),
      floatingActionButton: showPropertyName
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/rooms/new'),
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.roomFabAddLabel),
            ),
      body: roomsAsync.when(
        loading: () => const _RoomLoadingSkeleton(),
        error: (_, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: AppStrings.roomsTitle,
          description: AppStrings.roomLoadError,
          actionLabel: AppStrings.retry,
          onAction: () => ref.invalidate(roomListProvider),
        ),
        data: (allRooms) {
          if (allRooms.isEmpty) {
            return const EmptyState(
              icon: Icons.meeting_room_outlined,
              title: AppStrings.roomEmptyTitle,
              description: AppStrings.roomEmptySubtitle,
            );
          }

          final displayedRooms = _filter == RoomFilter.all
              ? allRooms
              : availableRooms;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: SegmentedButton<RoomFilter>(
                  segments: const [
                    ButtonSegment<RoomFilter>(
                      value: RoomFilter.all,
                      label: Text(AppStrings.roomFilterAll),
                    ),
                    ButtonSegment<RoomFilter>(
                      value: RoomFilter.available,
                      label: Text(AppStrings.roomFilterAvailable),
                    ),
                  ],
                  selected: {_filter},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    setState(() {
                      _filter = selection.first;
                    });
                  },
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(roomListProvider);
                  },
                  child: displayedRooms.isEmpty
                      ? LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: const EmptyState(
                                  icon: Icons.meeting_room_outlined,
                                  title: AppStrings.roomEmptyAvailableTitle,
                                  description:
                                      AppStrings.roomEmptyAvailableSubtitle,
                                ),
                              ),
                            );
                          },
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          itemCount: displayedRooms.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.md),
                          itemBuilder: (context, index) {
                            final roomWithStatus = displayedRooms[index];
                            return RoomCard(
                              roomWithStatus: roomWithStatus,
                              showPropertyName: showPropertyName,
                              onTap: () {
                                if (showPropertyName) {
                                  AppSnackbar.show(
                                    context,
                                    message: AppStrings.roomSelectPropertyFirst,
                                    type: SnackbarType.info,
                                  );
                                  return;
                                }
                                context.push(
                                  '/rooms/${roomWithStatus.room.id}',
                                );
                              },
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Static scroll-safe loading skeleton with no animations or timers.
class _RoomLoadingSkeleton extends StatelessWidget {
  const _RoomLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final kosM = context.kosMColors;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: List.generate(
          3,
          (index) => Padding(
            padding: EdgeInsets.only(bottom: index < 2 ? AppSpacing.md : 0),
            child: Container(
              height: 120,
              decoration: BoxDecoration(
                color: kosM.surfaceMuted,
                borderRadius: AppRadius.cardRadius,
                border: Border.all(color: kosM.outline),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
