// 投资列表底部「本类合计」汇总卡片（股票/基金/虚拟货币 + 合约持仓，全链路纯 Decimal）。
import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../futures_models.dart';
import '../investment_models.dart';

/// 股票 / 基金 / 虚拟货币持仓列表底部的「本类合计」汇总卡。
///
/// 累计盈亏口径：活跃持仓累计盈亏 + 本类已清仓标的的已实现与现金分红。
class HoldingCategoryFooterCard extends StatelessWidget {
  const HoldingCategoryFooterCard({
    super.key,
    required this.title,
    required this.activeItems,
    required this.closedItems,
    required this.baseCurrency,
    required this.privacyMode,
    this.latestSettledDate,
  });

  final String title;
  final List<PositionItem> activeItems;
  final List<PositionItem> closedItems;
  final String baseCurrency;
  final bool privacyMode;
  final String? latestSettledDate;

  Color _pnlColor(OpticalThemeData theme, Decimal? value) {
    if (value == null || value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  @override
  Widget build(BuildContext context) {
    if (activeItems.isEmpty && closedItems.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    var totalMv = Decimal.zero;
    var totalCost = Decimal.zero;
    var totalYesterday = Decimal.zero;
    var hasYesterday = false;
    var totalToday = Decimal.zero;
    var hasToday = false;
    var totalUnrealized = Decimal.zero;
    var totalCumulative = Decimal.zero;

    for (final p in activeItems) {
      totalMv += p.marketValueBase;
      totalCost += p.costBasisBase;
      totalUnrealized += p.unrealizedPnlBase;
      totalCumulative += p.cumulativePnlBase;
      if (p.yesterdayPnlBase != null) {
        totalYesterday += p.yesterdayPnlBase!;
        hasYesterday = true;
      }
      if (p.livePnlBase != null) {
        totalToday += p.livePnlBase!;
        hasToday = true;
      }
    }
    for (final c in closedItems) {
      totalCumulative += c.realizedPnlBase + c.dividendTotalBase;
    }

    final unrPct = totalCost > Decimal.zero
        ? MoneyUtils.percentOf(totalUnrealized, totalCost)
        : null;

    return OpticalSurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '持有 ${activeItems.length} 项${closedItems.isNotEmpty ? ' · 已清仓 ${closedItems.length} 项' : ''}',
                style: TextStyle(fontSize: 11, color: dimInk),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: theme.divider),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _FooterMetric(
                  label: '总市值',
                  value: MoneyUtils.formatCurrency(
                    totalMv,
                    currency: baseCurrency,
                    privacyMode: privacyMode,
                  ),
                  color: theme.text,
                ),
              ),
              Expanded(
                child: _FooterMetric(
                  label: '总成本',
                  value: MoneyUtils.formatCurrency(
                    totalCost,
                    currency: baseCurrency,
                    privacyMode: privacyMode,
                  ),
                  color: theme.text,
                ),
              ),
              Expanded(
                child: _FooterMetric(
                  label: '持有浮盈',
                  value: MoneyUtils.formatCurrency(
                    totalUnrealized,
                    currency: baseCurrency,
                    showPlus: true,
                    privacyMode: privacyMode,
                  ),
                  sub: unrPct != null
                      ? MoneyUtils.formatPercent(
                          unrPct,
                          privacyMode: privacyMode,
                        )
                      : null,
                  color: _pnlColor(theme, totalUnrealized),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _FooterMetric(
                  label: settledMetricLabel(latestSettledDate, footer: true),
                  value: hasYesterday
                      ? MoneyUtils.formatCurrency(
                          totalYesterday,
                          currency: baseCurrency,
                          showPlus: true,
                          privacyMode: privacyMode,
                        )
                      : '--',
                  color: hasYesterday
                      ? _pnlColor(theme, totalYesterday)
                      : dimInk,
                ),
              ),
              Expanded(
                child: _FooterMetric(
                  label: '今日',
                  value: hasToday
                      ? MoneyUtils.formatCurrency(
                          totalToday,
                          currency: baseCurrency,
                          showPlus: true,
                          privacyMode: privacyMode,
                        )
                      : '--',
                  color: hasToday ? _pnlColor(theme, totalToday) : dimInk,
                ),
              ),
              Expanded(
                child: _FooterMetric(
                  label: closedItems.isNotEmpty ? '累计（含清仓）' : '累计盈亏',
                  value: MoneyUtils.formatCurrency(
                    totalCumulative,
                    currency: baseCurrency,
                    showPlus: true,
                    privacyMode: privacyMode,
                  ),
                  color: _pnlColor(theme, totalCumulative),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 合约持仓列表底部的汇总卡（仓位数 / 总名义价值 / 总保证金 / 总未实现盈亏）。
class FuturesPositionsFooterCard extends StatelessWidget {
  const FuturesPositionsFooterCard({
    super.key,
    required this.positions,
    required this.privacyMode,
  });

  final List<FuturesPositionItem> positions;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    if (positions.isEmpty) return const SizedBox.shrink();
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    var notional = Decimal.zero;
    var margin = Decimal.zero;
    var unrealized = Decimal.zero;
    for (final p in positions) {
      notional += p.notionalUsd.abs();
      margin += p.initialMarginUsd;
      unrealized += p.unrealizedPnlUsd;
    }
    final pnlColor = unrealized > Decimal.zero
        ? theme.finance.pnlUp
        : (unrealized < Decimal.zero ? theme.finance.pnlDown : theme.text);

    return OpticalSurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '合约仓位合计',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '共 ${positions.length} 个仓位',
                style: TextStyle(fontSize: 11, color: dimInk),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: theme.divider),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _FooterMetric(
                  label: '总名义价值',
                  value: MoneyUtils.formatCurrency(
                    notional,
                    currency: 'USD',
                    privacyMode: privacyMode,
                  ),
                  color: theme.text,
                ),
              ),
              Expanded(
                child: _FooterMetric(
                  label: '总保证金',
                  value: MoneyUtils.formatCurrency(
                    margin,
                    currency: 'USD',
                    privacyMode: privacyMode,
                  ),
                  color: theme.text,
                ),
              ),
              Expanded(
                child: _FooterMetric(
                  label: '未实现盈亏',
                  value: MoneyUtils.formatCurrency(
                    unrealized,
                    currency: 'USD',
                    showPlus: true,
                    privacyMode: privacyMode,
                  ),
                  color: pnlColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FooterMetric extends StatelessWidget {
  const _FooterMetric({
    required this.label,
    required this.value,
    this.sub,
    required this.color,
  });

  final String label;
  final String value;
  final String? sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10.5, color: dimInk),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: theme.monoStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
        if (sub != null)
          Text(
            sub!,
            style: theme.monoStyle(fontSize: 10, color: color),
          ),
      ],
    );
  }
}
