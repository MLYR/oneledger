import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/motion/optical_rolling_money.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/optical_state_widgets.dart';

export 'overview_format.dart';

/// 估算/待还/休市等紧凑语义徽标。
class OverviewBadge extends StatelessWidget {
  const OverviewBadge({
    super.key,
    required this.label,
    this.color,
    this.solid = false,
  });

  final String label;
  final Color? color;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final tone = color ?? theme.primary;
    final solidFg = Color(OpticalColorMath.onColorArgb(tone.toARGB32()));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: solid ? tone : tone.withValues(alpha: theme.isDark ? 0.2 : 0.14),
        borderRadius: BorderRadius.circular(999),
        border: solid
            ? null
            : Border.all(color: tone.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          height: 1.1,
          color: solid ? solidFg : tone,
        ),
      ),
    );
  }
}

/// 2×2 紧凑 KPI 数据格数据模型（传入 [rollingAmount] 时自动启用平滑滚动高光动效）。
@immutable
class OverviewKpiItem {
  const OverviewKpiItem({
    required this.label,
    required this.value,
    this.valueColor,
    this.subtitle,
    this.subtitleColor,
    this.badge,
    this.rollingAmount,
    this.rollingCurrency = 'CNY',
    this.rollingFractionDigits = 0,
    this.rollingShowPlus = false,
    this.privacyMode = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String? subtitle;
  final Color? subtitleColor;
  final String? badge;
  final Decimal? rollingAmount;
  final String rollingCurrency;
  final int rollingFractionDigits;
  final bool rollingShowPlus;
  final bool privacyMode;
}

/// 2×2 紧凑 KPI 合并统计卡（单张容器 + 内部十字细线分隔，零套娃边框）。
class OverviewKpiGrid extends StatelessWidget {
  const OverviewKpiGrid({
    super.key,
    required this.items,
  });

  final List<OverviewKpiItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i += 2) ...[
            if (i > 0) Divider(height: 1, thickness: 0.7, color: theme.divider),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _KpiCell(item: items[i], theme: theme)),
                  VerticalDivider(width: 1, thickness: 0.7, color: theme.divider),
                  if (i + 1 < items.length)
                    Expanded(child: _KpiCell(item: items[i + 1], theme: theme))
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KpiCell extends StatelessWidget {
  const _KpiCell({required this.item, required this.theme});

  final OverviewKpiItem item;
  final OpticalThemeData theme;

  @override
  Widget build(BuildContext context) {
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: dimInk),
                ),
              ),
              if (item.badge != null) ...[
                const SizedBox(width: 4),
                OverviewBadge(label: item.badge!, color: theme.finance.warning),
              ],
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: item.rollingAmount != null
                ? OpticalRollingMoney(
                    amount: item.rollingAmount!,
                    currency: item.rollingCurrency,
                    fractionDigits: item.rollingFractionDigits,
                    showPlus: item.rollingShowPlus,
                    privacyMode: item.privacyMode,
                    style: theme.monoStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: item.valueColor ?? theme.text,
                    ),
                  )
                : Text(
                    item.value,
                    style: theme.monoStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: item.valueColor ?? theme.text,
                    ),
                  ),
          ),
          if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.monoStyle(
                fontSize: 10.5,
                fontWeight:
                    item.subtitleColor != null ? FontWeight.w600 : FontWeight.w500,
                color: item.subtitleColor ?? dimInk,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 筛选胶囊按钮（复用全局 [OpticalFilterPill]）。
class OverviewPillChip extends StatelessWidget {
  const OverviewPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OpticalFilterPill(
      label: label,
      selected: selected,
      onTap: onTap,
    );
  }
}

/// 区块标题栏 + 可选右侧跳转链接。
class OverviewSectionHeader extends StatelessWidget {
  const OverviewSectionHeader({
    super.key,
    required this.title,
    this.trailingLabel,
    this.onTrailingTap,
  });

  final String title;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: theme.text,
            ),
          ),
        ),
        if (trailingLabel != null && onTrailingTap != null)
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTrailingTap,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      trailingLabel!,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryOnSurface,
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 13,
                      color: theme.primaryOnSurface,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 统一的加载骨架 / 异常重试 / 空状态容器。
class OverviewStateBox extends StatelessWidget {
  const OverviewStateBox.loading({super.key, this.message = '正在加载数据...'})
      : isLoading = true,
        isError = false,
        onRetry = null;

  const OverviewStateBox.error({
    super.key,
    required this.message,
    required this.onRetry,
  })  : isLoading = false,
        isError = true;

  const OverviewStateBox.empty({super.key, required this.message})
      : isLoading = false,
        isError = false,
        onRetry = null;

  final String message;
  final bool isLoading;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return OpticalSkeletonView(
        preset: OpticalSkeletonPreset.analyticsPage,
        caption: message,
      );
    }
    if (isError && onRetry != null) {
      return OpticalErrorStateCard(
        message: message,
        onRetry: onRetry!,
      );
    }
    return OpticalEmptyStateCard(title: message);
  }
}
