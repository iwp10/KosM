import 'package:flutter/material.dart';

import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/utils/currency_format.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/room.dart';

/// Card widget displaying a single room's capacity, remaining slots, reference rate,
/// facilities, and derived status (F2.1). Non-interactive until F2.4.
class RoomCard extends StatelessWidget {
  final RoomWithStatus roomWithStatus;
  final bool showPropertyName;
  final VoidCallback? onTap;

  const RoomCard({
    super.key,
    required this.roomWithStatus,
    this.showPropertyName = false,
    this.onTap,
  });

  StatusType _mapStatusType(RoomStatus status) {
    switch (status) {
      case RoomStatus.vacant:
        return StatusType.vacant;
      case RoomStatus.partial:
        return StatusType.partial;
      case RoomStatus.full:
        return StatusType.full;
      case RoomStatus.maintenance:
        return StatusType.maintenance;
    }
  }

  RateType _mapRateType(String rateType) {
    switch (rateType) {
      case 'daily':
        return RateType.daily;
      case 'weekly':
        return RateType.weekly;
      case 'monthly':
      default:
        return RateType.monthly;
    }
  }

  @override
  Widget build(BuildContext context) {
    final kosM = context.kosMColors;
    final room = roomWithStatus.room;
    final status = roomWithStatus.status;
    final showRemainingSlots =
        status == RoomStatus.vacant || status == RoomStatus.partial;
    final facilities = room.facilities?.trim();
    final referenceRate = room.referenceRate;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: AppCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: room number + status chip
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${AppStrings.roomPrefix} ${room.number}',
                        style: AppTextStyles.heading.copyWith(
                          color: kosM.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (showPropertyName) ...[
                        const SizedBox(height: AppSpacing.xs / 2),
                        Text(
                          roomWithStatus.propertyName,
                          style: AppTextStyles.label.copyWith(
                            color: kosM.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                StatusChip.fromType(_mapStatusType(status)),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            // Slot indicator & conditional remaining slots text
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SlotIndicator(
                  occupied: roomWithStatus.activeOccupancyCount,
                  capacity: room.capacity,
                ),
                if (showRemainingSlots)
                  Text(
                    '${AppStrings.roomRemainingSlotsPrefix} ${roomWithStatus.remainingSlots} ${AppStrings.roomRemainingSlotsUnit}',
                    style: AppTextStyles.label.copyWith(
                      color: status == RoomStatus.vacant
                          ? AppColors.statusVacantText
                          : AppColors.statusPartialText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            // Reference rate + RateTypeChip
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (referenceRate != null)
                  Text(
                    formatRupiah(referenceRate),
                    style: AppTextStyles.bodyStrong.copyWith(
                      color: kosM.textPrimary,
                    ),
                  )
                else
                  Text(
                    AppStrings.roomRateUnset,
                    style: AppTextStyles.body.copyWith(
                      color: kosM.textTertiary,
                    ),
                  ),
                RateTypeChip(rateType: _mapRateType(room.referenceRateType)),
              ],
            ),
            if (facilities != null && facilities.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                facilities,
                style: AppTextStyles.body.copyWith(color: kosM.textSecondary),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
