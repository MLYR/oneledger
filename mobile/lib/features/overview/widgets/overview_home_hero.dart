import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/buttons/optical_button.dart';
import '../../../ui/motion/optical_rolling_money.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../overview_models.dart';
import 'overview_cards.dart';

/// 首页总净资产 Hero 卡（含今日支出、今日投资收益与昨日结算拆解，无内嵌曲线）。
class HomeHeroNetWorthCard extends StatelessWidget {
  const HomeHeroNetWorthCard({
    super.key,
    required this.data,
    required this.privacyMode,
    required this.refreshing,
    required this.onRefresh,
  });

  final DashboardTodayData data;
  final bool privacyMode;
  final bool refreshing;
  final VoidCallback onRefresh;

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
              OpticalIconAction(
                icon: LucideIcons.refreshCw,
                tooltip: '刷新行情',
                variant: OpticalIconActionVariant.ghost,
                size: OpticalIconActionSize.md,
                circular: true,
                loading: refreshing,
                onPressed: onRefresh,
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: OpticalRollingMoney(
              amount: heroValue,
              currency: data.baseCurrency,
              privacyMode: privacyMode,
              style: theme.monoStyle(fontSize: 30, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
          _PnlSplitLine(
            label: '今日支出',
            amount: data.todayExpense,
            showPlus: false,
            forceNeutral: true,
            baseCurrency: data.baseCurrency,
            privacyMode: privacyMode,
            dimInk: dimInk,
          ),
          const SizedBox(height: 5),
          _PnlSplitLine(
            label: '今日投资收益',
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
          const SizedBox(height: 5),
          _PnlSplitLine(
            label: () {
              final settled = data.latestSettledDate;
              if (settled == null) return '昨日结算';
              final now = DateTime.now().toLocal();
              final isToday = settled.year == now.year &&
                  settled.month == now.month &&
                  settled.day == now.day;
              final prefix = isToday ? '今日已结' : '昨日结算';
              return '$prefix ${DateRangeFilter.formatMd(settled)}';
            }(),
            amount: data.yesterdaySettledPnl,
            pct: data.yesterdaySettledPct,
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
                  amount: totalAssets,
                  currency: data.baseCurrency,
                  privacyMode: privacyMode,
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
    this.showPlus = true,
    this.forceNeutral = false,
  });

  final String label;
  final String? badge;
  final Decimal? amount;
  final Decimal? pct;
  final String? fallbackText;
  final String baseCurrency;
  final bool privacyMode;
  final Color dimInk;
  final bool showPlus;
  final bool forceNeutral;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final val = amount;
    final tone = forceNeutral
        ? theme.text
        : (val != null ? overviewPnlColor(theme, val) : dimInk);

    // 固定右侧涨跌幅列宽（56dp），保证「今日支出 / 今日投资收益 / 昨日结算」金额列垂直齐平。
    return Row(
      children: [
        Expanded(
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
        if (fallbackText != null)
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  fallbackText!,
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ),
            ),
          )
        else ...[
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: val == null
                    ? Text(
                        '—',
                        maxLines: 1,
                        style: theme.monoStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tone,
                        ),
                      )
                    : OpticalRollingMoney(
                        amount: val,
                        currency: baseCurrency,
                        showPlus: showPlus,
                        privacyMode: privacyMode,
                        style: theme.monoStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tone,
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 56,
            child: pct != null
                ? Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        MoneyUtils.formatPercent(pct!, privacyMode: privacyMode),
                        maxLines: 1,
                        style: theme.monoStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tone,
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}

class _AssetSubStat extends StatelessWidget {
  const _AssetSubStat({
    required this.label,
    required this.amount,
    required this.currency,
    required this.privacyMode,
  });

  final String label;
  final Decimal amount;
  final String currency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ', style: TextStyle(fontSize: 11.5, color: dimInk)),
        Flexible(
          child: OpticalRollingMoney(
            amount: amount,
            currency: currency,
            privacyMode: privacyMode,
            overflow: TextOverflow.ellipsis,
            style: theme.monoStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
