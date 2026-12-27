import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../overview_trend_models.dart';
import 'overview_cards.dart';

/// 资产总览选中日快照详情卡（现金 / 投资 / 负债拆解 + 跨子页跳转）。
class AssetSnapshotDetailCard extends StatelessWidget {
  const AssetSnapshotDetailCard({
    super.key,
    required this.point,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onOpenInvest,
    required this.onOpenExpense,
  });

  final TrendPointData point;
  final String baseCurrency;
  final bool privacyMode;
  final VoidCallback onOpenInvest;
  final VoidCallback onOpenExpense;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final delta = point.netWorthDelta;
    final dateLabel =
        '${DateRangeFilter.formatYmd(point.date)} ${DateRangeFilter.weekdayZh(point.date)}';

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                dateLabel,
                style: theme.monoStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (point.hasEstimated) ...[
                const SizedBox(width: 6),
                OverviewBadge(label: '估', color: theme.finance.warning),
              ],
              const Spacer(),
              if (delta != null)
                Text(
                  MoneyUtils.formatCurrency(
                    delta,
                    currency: baseCurrency,
                    showPlus: true,
                    privacyMode: privacyMode,
                  ),
                  style: theme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: overviewPnlColor(theme, delta),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.48 : 0.68),
              borderRadius: BorderRadius.circular(10),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  _MiniBreak(
                    '当日投资',
                    point.dailyPnl,
                    baseCurrency,
                    privacyMode,
                    showPlus: true,
                    valueColor: overviewPnlColor(theme, point.dailyPnl),
                  ),
                  VerticalDivider(width: 1, thickness: 0.7, color: theme.divider),
                  _MiniBreak(
                    '当日支出',
                    point.dailyExpense > Decimal.zero
                        ? -point.dailyExpense
                        : Decimal.zero,
                    baseCurrency,
                    privacyMode,
                    fractionDigits: 2,
                    valueColor: theme.text,
                  ),
                  VerticalDivider(width: 1, thickness: 0.7, color: theme.divider),
                  _MiniBreak(
                    '当日收入',
                    point.dailyIncome,
                    baseCurrency,
                    privacyMode,
                    showPlus: point.dailyIncome > Decimal.zero,
                    fractionDigits: 2,
                    valueColor: point.dailyIncome > Decimal.zero
                        ? theme.finance.income
                        : theme.text,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _MiniBreak('可用现金', point.cashTotal, baseCurrency, privacyMode),
              _MiniBreak('投资市值', point.investTotal, baseCurrency, privacyMode),
              _MiniBreak(
                '负债待还',
                point.liabilityTotal > Decimal.zero
                    ? -point.liabilityTotal
                    : Decimal.zero,
                baseCurrency,
                privacyMode,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: theme.divider),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onOpenInvest,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '看当日投资收益',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.primaryOnSurface,
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 14,
                          color: theme.primaryOnSurface,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 16, color: theme.divider),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onOpenExpense,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '看当日收支',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: dimInk,
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 14,
                          color: dimInk,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniBreak extends StatelessWidget {
  const _MiniBreak(
    this.label,
    this.value,
    this.currency,
    this.privacyMode, {
    this.showPlus = false,
    this.fractionDigits = 0,
    this.valueColor,
  });

  final String label;
  final Decimal value;
  final String currency;
  final bool privacyMode;
  final bool showPlus;
  final int fractionDigits;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: dimInk)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                MoneyUtils.formatCurrency(
                  value,
                  currency: currency,
                  fractionDigits: fractionDigits,
                  showPlus: showPlus,
                  privacyMode: privacyMode,
                ),
                style: theme.monoStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? theme.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
