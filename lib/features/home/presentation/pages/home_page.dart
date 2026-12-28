import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/utils/currency_format.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/home_summary.dart';
import '../providers/home_providers.dart';

/// Beranda (Home) page displaying temporary summary metrics for F1.2.
/// Shows 2x2 summary grid, quick actions, reminders placeholder, and offline info.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(homeSummaryProvider);

    return Scaffold(
      appBar: AppBar(title: const PropertyAwareAppBarTitle()),
      body: summaryAsync.when(
        loading: () => const _HomeLoadingSkeleton(),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: AppStrings.homeTitle,
          description: AppStrings.homeLoadError,
          actionLabel: AppStrings.retry,
          onAction: () => ref.invalidate(homeSummaryProvider),
        ),
        data: (summary) {
          if (summary.isEmpty) {
            return _HomeEmptyView(
              onAddTenant: () => context.push('/tenants/new'),
              onRecordPayment: () => _openComingSoonTab(context, '/payments'),
              onCheckIn: () => _openComingSoonTab(context, '/rooms'),
            );
          }

          return _HomeDataView(
            summary: summary,
            onTapTenants: () => context.go('/tenants'),
            onTapRooms: () => context.go('/rooms'),
            onTapPayments: () => context.go('/payments'),
            onAddTenant: () => context.push('/tenants/new'),
            onRecordPayment: () => _openComingSoonTab(context, '/payments'),
            onCheckIn: () => _openComingSoonTab(context, '/rooms'),
          );
        },
      ),
    );
  }

  void _openComingSoonTab(BuildContext context, String route) {
    context.go(route);
    AppSnackbar.show(
      context,
      message: AppStrings.homeFeatureComingSoon,
      type: SnackbarType.info,
    );
  }
}

class _HomeDataView extends StatelessWidget {
  final HomeSummary summary;
  final VoidCallback onTapTenants;
  final VoidCallback onTapRooms;
  final VoidCallback onTapPayments;
  final VoidCallback onAddTenant;
  final VoidCallback onRecordPayment;
  final VoidCallback onCheckIn;

  const _HomeDataView({
    required this.summary,
    required this.onTapTenants,
    required this.onTapRooms,
    required this.onTapPayments,
    required this.onAddTenant,
    required this.onRecordPayment,
    required this.onCheckIn,
  });

  String _roomSubtitle() {
    if (summary.totalRoomCount == 0) return AppStrings.homeNoRoomsYet;
    if (summary.availableRoomCount == 0) return AppStrings.homeAllRoomsFilled;
    if (summary.vacantRoomCount > 0) {
      return '${summary.vacantRoomCount} ${AppStrings.homeRoomsVacantSuffix}';
    }
    return '${summary.availableRoomCount} ${AppStrings.homeUnitRooms}';
  }

  String? _tenantSubtitle() {
    final rate = summary.occupancyRatePercent;
    if (rate == null) return null;
    return '${AppStrings.homeOccupancyRatePrefix} $rate%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kosM = context.kosMColors;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 2x2 Summary grid
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SummaryTile(
                  label: AppStrings.homeSummaryActiveTenants,
                  value: '${summary.activeTenantCount}',
                  unit: AppStrings.homeUnitPeople,
                  icon: Icons.people_outline_rounded,
                  iconColor: theme.colorScheme.primary,
                  iconBackgroundColor: theme.colorScheme.primaryContainer,
                  subtitle: _tenantSubtitle(),
                  subtitleColor: theme.colorScheme.primary,
                  onTap: onTapTenants,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: SummaryTile(
                  label: AppStrings.homeSummaryAvailableRooms,
                  value: '${summary.availableRoomCount}',
                  unit: AppStrings.homeUnitRooms,
                  icon: Icons.meeting_room_outlined,
                  iconColor: AppColors.statusVacantText,
                  iconBackgroundColor: AppColors.statusVacantBg,
                  subtitle: _roomSubtitle(),
                  subtitleColor: summary.availableRoomCount > 0
                      ? AppColors.statusVacantText
                      : kosM.textSecondary,
                  onTap: onTapRooms,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SummaryTile(
                  label: AppStrings.homeSummaryUnpaid,
                  value: '${summary.unpaidChargeCount}',
                  unit: AppStrings.homeUnitCharges,
                  icon: Icons.schedule_rounded,
                  iconColor: AppColors.statusUnpaidText,
                  iconBackgroundColor: AppColors.statusUnpaidBg,
                  valueColor: summary.unpaidChargeCount > 0
                      ? AppColors.statusUnpaidText
                      : kosM.textPrimary,
                  subtitle: formatRupiah(summary.unpaidTotalAmount),
                  subtitleColor: kosM.textPrimary,
                  onTap: onTapPayments,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: SummaryTile(
                  label: AppStrings.homeSummaryOverdue,
                  value: '${summary.overdueChargeCount}',
                  unit: AppStrings.homeUnitCharges,
                  icon: Icons.warning_amber_rounded,
                  iconColor: AppColors.statusOverdueText,
                  iconBackgroundColor: AppColors.statusOverdueBg,
                  valueColor: summary.overdueChargeCount > 0
                      ? AppColors.statusOverdueText
                      : kosM.textPrimary,
                  subtitle: formatRupiah(summary.overdueTotalAmount),
                  subtitleColor: summary.overdueChargeCount > 0
                      ? AppColors.statusOverdueText
                      : kosM.textPrimary,
                  onTap: onTapPayments,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _QuickActionsCard(
            onAddTenant: onAddTenant,
            onRecordPayment: onRecordPayment,
            onCheckIn: onCheckIn,
          ),
          const SizedBox(height: AppSpacing.lg),
          const _RemindersSectionCard(),
          const SizedBox(height: AppSpacing.md),
          const _OfflineInfoCard(),
        ],
      ),
    );
  }
}

class _HomeEmptyView extends StatelessWidget {
  final VoidCallback onAddTenant;
  final VoidCallback onRecordPayment;
  final VoidCallback onCheckIn;

  const _HomeEmptyView({
    required this.onAddTenant,
    required this.onRecordPayment,
    required this.onCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: EmptyState(
              icon: Icons.home_outlined,
              title: AppStrings.homeEmptyTitle,
              description: AppStrings.homeEmptyDesc,
              actionLabel: AppStrings.homeActionAddTenant,
              onAction: onAddTenant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _QuickActionsCard(
            onAddTenant: onAddTenant,
            onRecordPayment: onRecordPayment,
            onCheckIn: onCheckIn,
          ),
          const SizedBox(height: AppSpacing.lg),
          const _RemindersSectionCard(),
          const SizedBox(height: AppSpacing.md),
          const _OfflineInfoCard(),
        ],
      ),
    );
  }
}

class _QuickActionsCard extends StatelessWidget {
  final VoidCallback onAddTenant;
  final VoidCallback onRecordPayment;
  final VoidCallback onCheckIn;

  const _QuickActionsCard({
    required this.onAddTenant,
    required this.onRecordPayment,
    required this.onCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(AppStrings.homeQuickActions, style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _QuickActionButton(
                  icon: Icons.person_add_alt_1_outlined,
                  label: AppStrings.homeActionAddTenant,
                  onTap: onAddTenant,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _QuickActionButton(
                  icon: Icons.payments_outlined,
                  label: AppStrings.homeActionRecordPayment,
                  onTap: onRecordPayment,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _QuickActionButton(
                  icon: Icons.login_rounded,
                  label: AppStrings.homeActionCheckIn,
                  onTap: onCheckIn,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kosM = context.kosMColors;

    return Material(
      color: kosM.surfaceMuted,
      borderRadius: AppRadius.buttonRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.md,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: theme.colorScheme.primary),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  label,
                  style: AppTextStyles.label.copyWith(
                    color: kosM.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RemindersSectionCard extends StatelessWidget {
  const _RemindersSectionCard();

  @override
  Widget build(BuildContext context) {
    final kosM = context.kosMColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(AppStrings.homeRemindersTitle, style: AppTextStyles.heading),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: kosM.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.notifications_none_rounded,
                  size: 20,
                  color: kosM.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.homeRemindersEmptyTitle,
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: kosM.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      AppStrings.homeRemindersEmptyDesc,
                      style: AppTextStyles.label.copyWith(
                        color: kosM.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OfflineInfoCard extends StatelessWidget {
  const _OfflineInfoCard();

  @override
  Widget build(BuildContext context) {
    final kosM = context.kosMColors;

    return AppCard(
      color: kosM.surfaceMuted,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_off_rounded, size: 20, color: AppColors.syncOffline),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.homeOfflineTitle,
                  style: AppTextStyles.bodyStrong.copyWith(
                    color: kosM.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  AppStrings.homeOfflineDesc,
                  style: AppTextStyles.label.copyWith(
                    color: kosM.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Static loading skeleton with no animations or timers.
class _HomeLoadingSkeleton extends StatelessWidget {
  const _HomeLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final kosM = context.kosMColors;

    Widget box(double height) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: kosM.surfaceMuted,
          borderRadius: AppRadius.cardRadius,
          border: Border.all(color: kosM.outline),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: box(116)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: box(116)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(child: box(116)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: box(116)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          box(132),
          const SizedBox(height: AppSpacing.lg),
          box(76),
        ],
      ),
    );
  }
}
