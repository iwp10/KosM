import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'app_card.dart';

/// KosM standard summary metric tile component.
/// Specification (docs/DESIGN.md §7): display number, label, icon in corner,
/// optional unit, subtitle/badge, and semantic accent colors.
class SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final String? unit;
  final IconData icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Color? valueColor;
  final String? subtitle;
  final Color? subtitleColor;
  final VoidCallback? onTap;

  const SummaryTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    required this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.valueColor,
    this.subtitle,
    this.subtitleColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kosM = context.kosMColors;
    final resolvedIconColor = iconColor ?? theme.colorScheme.primary;
    final resolvedIconBg =
        iconBackgroundColor ?? theme.colorScheme.primaryContainer;
    final resolvedValueColor = valueColor ?? kosM.textPrimary;

    return AppCard(
      onTap: onTap,
      padding: AppSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.label.copyWith(
                    color: kosM.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: resolvedIconBg,
                  borderRadius: AppRadius.buttonRadius,
                ),
                child: Icon(icon, size: 18, color: resolvedIconColor),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.xs,
            runSpacing: 0,
            children: [
              Text(
                value,
                style: AppTextStyles.display.copyWith(
                  color: resolvedValueColor,
                  height: 1.15,
                ),
              ),
              if (unit != null && unit!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    unit!,
                    style: AppTextStyles.label.copyWith(
                      color: kosM.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle!,
              style: AppTextStyles.label.copyWith(
                color: subtitleColor ?? kosM.textSecondary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
