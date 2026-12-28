import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../../shell/shell_state.dart';
import '../overview_trend_models.dart';
import '../views/overview_invest_helpers.dart';
import 'overview_cards.dart';

/// 投资统计选中日「当日收益明细」卡片。
class InvestDailyPnlDetailCard extends ConsumerWidget {
  const InvestDailyPnlDetailCard({
    super.key,
    required this.point,
    required this.marketFilter,
    required this.baseCurrency,
    required this.privacyMode,
    required this.posIdBySym,
  });

  final TrendPointData point;
  final int marketFilter;
  final String baseCurrency;
  final bool privacyMode;
  final Map<String, String> posIdBySym;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final filtered = point.items
        .where(
          (e) =>
              matchesInvestMarket(e.assetClass, marketFilter) &&
              e.pnlBase != Decimal.zero,
        )
        .toList()
      ..sort((a, b) => b.pnlBase.abs().compareTo(a.pnlBase.abs()));
    final activeCatPills = <(String, Decimal)>[
      if (point.stockPnl != Decimal.zero) ('股票', point.stockPnl),
      if (point.fundPnl != Decimal.zero) ('基金', point.fundPnl),
      if (point.cryptoPnl != Decimal.zero) ('虚拟币', point.cryptoPnl),
    ];

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '当日收益明细',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                DateRangeFilter.formatMd(point.date),
                style: theme.monoStyle(fontSize: 12, color: dimInk),
              ),
              const Spacer(),
              OverviewBadge(
                label: settlementStatusLabel(point.settlementStatus),
                color: point.settlementStatus == 'non_trading'
                    ? dimInk
                    : (point.settlementStatus == 'settled'
                        ? theme.primary
                        : theme.finance.warning),
              ),
            ],
          ),
          if (activeCatPills.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < activeCatPills.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  _CatPill(
                    activeCatPills[i].$1,
                    activeCatPills[i].$2,
                    baseCurrency,
                    privacyMode,
                  ),
                ],
              ],
            ),
          ],
          if (filtered.isEmpty) ...[
            const SizedBox(height: 10),
            Center(
              child: Text(
                '当日无产生收益的持仓',
                style: TextStyle(fontSize: 12, color: dimInk),
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            for (var i = 0; i < filtered.length; i++) ...[
              if (i > 0) Divider(height: 10, color: theme.divider),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    final pid = posIdBySym[filtered[i].symbol.toUpperCase()];
                    if (pid != null) {
                      context.push('/investments/position/$pid');
                    } else {
                      navigateInShell(
                        ref,
                        branchIndex: 1,
                        ledgerPrimaryTab: 1,
                        ledgerInvestSubTab:
                            investSubTabForAssetClass(filtered[i].assetClass),
                      );
                    }
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${filtered[i].name} (${filtered[i].symbol})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: theme.text),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          MoneyUtils.formatCurrency(
                            filtered[i].pnlBase,
                            currency: baseCurrency,
                            showPlus: true,
                            privacyMode: privacyMode,
                          ),
                          style: theme.monoStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: overviewPnlColor(theme, filtered[i].pnlBase),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CatPill extends StatelessWidget {
  const _CatPill(this.label, this.val, this.currency, this.privacyMode);

  final String label;
  final Decimal val;
  final String currency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: theme.bubble.withValues(alpha: theme.isDark ? 0.45 : 0.72),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 10.5, color: dimInk)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                MoneyUtils.formatCurrency(
                  val,
                  currency: currency,
                  fractionDigits: 0,
                  showPlus: true,
                  privacyMode: privacyMode,
                ),
                style: theme.monoStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: overviewPnlColor(theme, val),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 投资统计「持仓盈亏排行」卡片（仅显示当前选定区间产生盈亏的持仓）。
class InvestHoldingRankingCard extends ConsumerWidget {
  const InvestHoldingRankingCard({
    super.key,
    required this.items,
    required this.baseCurrency,
    required this.privacyMode,
    this.rangeLabel,
  });

  final List<HoldingAttributionItem> items;
  final String baseCurrency;
  final bool privacyMode;
  final String? rangeLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: OverviewSectionHeader(title: '持仓盈亏排行')),
              if (rangeLabel != null && rangeLabel!.isNotEmpty)
                Text(
                  rangeLabel!,
                  style: theme.monoStyle(fontSize: 10.5, color: dimInk),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  '当前筛选暂无持仓盈亏记录',
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 10, color: theme.divider),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    final pid = items[i].positionId;
                    if (pid != null && pid.isNotEmpty) {
                      context.push('/investments/position/$pid');
                    } else {
                      navigateInShell(
                        ref,
                        branchIndex: 1,
                        ledgerPrimaryTab: 1,
                        ledgerInvestSubTab:
                            investSubTabForAssetClass(items[i].assetClass),
                      );
                    }
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                items[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: theme.text,
                                ),
                              ),
                              Text(
                                '${items[i].symbol} · 盈${items[i].winDays} 亏${items[i].lossDays}',
                                style: TextStyle(fontSize: 11, color: dimInk),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          MoneyUtils.formatCurrency(
                            items[i].cumulativePnl,
                            currency: baseCurrency,
                            showPlus: true,
                            privacyMode: privacyMode,
                          ),
                          style: theme.monoStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color:
                                overviewPnlColor(theme, items[i].cumulativePnl),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(LucideIcons.chevronRight, size: 14, color: dimInk),
                      ],
                    ),
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}
