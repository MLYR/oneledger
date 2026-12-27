import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../../shared/line_curve_chart.dart';
import '../overview_models.dart';
import 'overview_cards.dart';

/// 首页总净资产 Hero 卡（拆两行展示昨日结算与今日实时估 + 迷你趋势曲线）。
class HomeHeroNetWorthCard extends StatelessWidget {
  const HomeHeroNetWorthCard({
    super.key,
    required this.data,
    required this.privacyMode,
    required this.refreshing,
    required this.onRefresh,
    required this.onOpenCurve,
  });

  final DashboardTodayData data;
  final bool privacyMode;
  final bool refreshing;
  final VoidCallback onRefresh;
  final VoidCallback onOpenCurve;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    // 若含盘中估价资产，主净资产与总资产优先展示实时估算口径并挂「估」徽标。
    final heroValue = data.hasEstimated && data.estimatedNetWorth != null
        ? data.estimatedNetWorth!
        : data.netWorth;
    final totalAssets = data.hasEstimated && data.estimatedTotalAssets != null
        ? data.estimatedTotalAssets!
        : data.totalAssets;
    final livePnl = data.todayLivePnl ?? data.todayPnl;
    final statusBadge = switch (data.quoteCacheStatus) {
      'manual_only' => ('仅手动', theme.textDim),
      'offline' => ('离线', theme.finance.warning),
      'stale' => ('缓存', theme.finance.warning),
      _ => null,
    };

    return OpticalSurfaceCard(
      highlighted: true,
      breathing: true,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('总净资产', style: TextStyle(fontSize: 12.5, color: dimInk)),
              if (data.hasEstimated) ...[
                const SizedBox(width: 6),
                OverviewBadge(label: '估', color: theme.finance.warning),
              ],
              if (statusBadge != null) ...[
                const SizedBox(width: 5),
                OverviewBadge(label: statusBadge.$1, color: statusBadge.$2),
              ],
              const Spacer(),
              Tooltip(
                message: '刷新行情',
                child: Semantics(
                  button: true,
                  label: '刷新行情',
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: refreshing ? null : onRefresh,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: refreshing
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: theme.primary,
                                  ),
                                )
                              : Icon(LucideIcons.refreshCw, size: 16, color: dimInk),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              MoneyUtils.formatCurrency(
                heroValue,
                currency: data.baseCurrency,
                privacyMode: privacyMode,
              ),
              style: theme.monoStyle(fontSize: 30, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
          _PnlSplitLine(
            label: data.latestSettledDate != null
                ? '昨日结算 ${DateRangeFilter.formatMd(data.latestSettledDate!)}'
                : '昨日结算',
            amount: data.yesterdaySettledPnl,
            pct: data.yesterdaySettledPct,
            baseCurrency: data.baseCurrency,
            privacyMode: privacyMode,
            dimInk: dimInk,
          ),
          const SizedBox(height: 5),
          _PnlSplitLine(
            label: '今日实时',
            badge: data.hasEstimated ? '估' : null,
            amount: livePnl,
            pct: data.todayPnlPct,
            fallbackText: data.pendingNavCount > 0 && livePnl == Decimal.zero
                ? '待更新 ${data.pendingNavCount} 支'
                : null,
            baseCurrency: data.baseCurrency,
            privacyMode: privacyMode,
            dimInk: dimInk,
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: theme.divider),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: _AssetSubStat(
                  label: '总资产',
                  value: MoneyUtils.formatCurrency(
                    totalAssets,
                    currency: data.baseCurrency,
                    privacyMode: privacyMode,
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('负债 ', style: TextStyle(fontSize: 11.5, color: dimInk)),
                    // 负债严格采用中性前景色 + 「−」 + 「待还」徽标，禁与涨跌红绿色混用。
                    if (data.liabilityTotal > Decimal.zero) ...[
                      OverviewBadge(
                        label: '待还',
                        color: theme.finance.warning,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        privacyMode
                            ? '****'
                            : data.liabilityTotal > Decimal.zero
                                ? '−${MoneyUtils.formatCurrency(data.liabilityTotal, currency: data.baseCurrency)}'
                                : MoneyUtils.formatCurrency(
                                    Decimal.zero,
                                    currency: data.baseCurrency,
                                  ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.monoStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: theme.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (data.recentPoints.length >= 2) ...[
            const SizedBox(height: 10),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onOpenCurve,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            '近 30 日走势',
                            style: TextStyle(fontSize: 11, color: dimInk),
                          ),
                          const Spacer(),
                          Text(
                            '查看曲线',
                            style: TextStyle(
                              fontSize: 11,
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
                      const SizedBox(height: 4),
                      IgnorePointer(
                        child: OpticalLineCurveChart(
                          compact: true,
                          height: 84,
                          privacyMode: privacyMode,
                          labels: data.recentPoints
                              .map((p) => DateRangeFilter.formatMd(p.date))
                              .toList(growable: false),
                          series: [
                            CurveSeries(
                              label: '净资产走势',
                              color: theme.primary,
                              values: data.recentPoints
                                  .map((p) => p.netWorth)
                                  .toList(growable: false),
                            ),
                          ],
                        ),
                      ),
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

class _PnlSplitLine extends StatelessWidget {
  const _PnlSplitLine({
    required this.label,
    required this.baseCurrency,
    required this.privacyMode,
    required this.dimInk,
    this.badge,
    this.amount,
    this.pct,
    this.fallbackText,
  });

  final String label;
  final String? badge;
  final Decimal? amount;
  final Decimal? pct;
  final String? fallbackText;
  final String baseCurrency;
  final bool privacyMode;
  final Color dimInk;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final val = amount;
    final tone = val != null ? overviewPnlColor(theme, val) : dimInk;

    return Row(
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 4),
                OverviewBadge(label: badge!, color: theme.finance.warning),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: fallbackText != null
                  ? Text(
                      fallbackText!,
                      maxLines: 1,
                      style: TextStyle(fontSize: 12, color: dimInk),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          val == null
                              ? '—'
                              : MoneyUtils.formatCurrency(
                                  val,
                                  currency: baseCurrency,
                                  showPlus: true,
                                  privacyMode: privacyMode,
                                ),
                          maxLines: 1,
                          style: theme.monoStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: tone,
                          ),
                        ),
                        if (pct != null) ...[
                          const SizedBox(width: 5),
                          Text(
                            MoneyUtils.formatPercent(pct!, privacyMode: privacyMode),
                            maxLines: 1,
                            style: theme.monoStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: tone,
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AssetSubStat extends StatelessWidget {
  const _AssetSubStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ', style: TextStyle(fontSize: 11.5, color: dimInk)),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.monoStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
