import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../investment_models.dart';
import '../investment_providers.dart';

/// 投资 Tab 顶部总市值摘要卡（点击浮盈展开标的涨跌 vs 汇率损益 + 单一统一刷新按钮）。
class InvestmentSummaryHeader extends ConsumerWidget {
  const InvestmentSummaryHeader({
    super.key,
    required this.response,
    required this.privacyMode,
    required this.onRefresh,
    this.refreshing = false,
  });

  final PositionsResponse response;
  final bool privacyMode;
  final VoidCallback onRefresh;
  final bool refreshing;

  Color _pnlColor(OpticalThemeData theme, Decimal? value) {
    if (value == null || value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final summary = response.summary;
    final ccy = summary.baseCurrency;
    final privacy = privacyMode;
    final showSplit = ref.watch(showPnlSplitProvider);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);

    return OpticalSurfaceCard(
      heroHighlight: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '投资总市值',
                          style: TextStyle(fontSize: 11.5, color: dimInk),
                        ),
                        if (summary.hasEstimated) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4.5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  theme.finance.warning.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '含估',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: theme.finance.warning,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        MoneyUtils.formatCurrency(
                          summary.totalMarketValue,
                          currency: ccy,
                          privacyMode: privacy,
                        ),
                        style: theme.monoStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: theme.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              OpticalButton(
                key: const ValueKey('investments_refresh_button'),
                label: '刷新',
                icon: LucideIcons.refreshCw,
                variant: OpticalButtonVariant.tonal,
                size: OpticalButtonSize.xs,
                pill: true,
                loading: refreshing,
                onPressed: onRefresh,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  label: '今日实时',
                  value: summary.todayLivePnl != null
                      ? MoneyUtils.formatCurrency(
                          summary.todayLivePnl!,
                          currency: ccy,
                          showPlus: true,
                          privacyMode: privacy,
                        )
                      : '--',
                  color: _pnlColor(theme, summary.todayLivePnl),
                ),
              ),
              Expanded(
                child: _SummaryStat(
                  label: settledMetricLabel(summary.latestSettledDate),
                  value: summary.yesterdaySettledPnl != null
                      ? MoneyUtils.formatCurrency(
                          summary.yesterdaySettledPnl!,
                          currency: ccy,
                          showPlus: true,
                          privacyMode: privacy,
                        )
                      : '--',
                  color: _pnlColor(theme, summary.yesterdaySettledPnl),
                ),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => ref.read(showPnlSplitProvider.notifier).state =
                      !showSplit,
                  child: _SummaryStat(
                    label: showSplit ? '持有浮盈 ▴' : '持有浮盈 ▾',
                    value: MoneyUtils.formatCurrency(
                      summary.totalUnrealizedPnl,
                      currency: ccy,
                      showPlus: true,
                      privacyMode: privacy,
                    ),
                    color: _pnlColor(theme, summary.totalUnrealizedPnl),
                  ),
                ),
              ),
            ],
          ),
          if (showSplit) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: theme.divider),
            Container(
              padding: const EdgeInsets.only(top: 9),
              color: Colors.transparent,
              child: Row(
                children: [
                  Expanded(
                    child: _SummaryStat(
                      label: '标的涨跌贡献',
                      value: MoneyUtils.formatCurrency(
                        summary.totalAssetPnl,
                        currency: ccy,
                        showPlus: true,
                        privacyMode: privacy,
                      ),
                      color: _pnlColor(theme, summary.totalAssetPnl),
                    ),
                  ),
                  Expanded(
                    child: _SummaryStat(
                      label: '汇率损益贡献',
                      value: MoneyUtils.formatCurrency(
                        summary.totalFxPnl,
                        currency: ccy,
                        showPlus: true,
                        privacyMode: privacy,
                      ),
                      color: _pnlColor(theme, summary.totalFxPnl),
                    ),
                  ),
                  Expanded(
                    child: _SummaryStat(
                      label: '已实现+分红',
                      value: MoneyUtils.formatCurrency(
                        summary.totalRealizedPnl + summary.totalDividend,
                        currency: ccy,
                        showPlus: true,
                        privacyMode: privacy,
                      ),
                      color: _pnlColor(
                        theme,
                        summary.totalRealizedPnl + summary.totalDividend,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10.5, color: dimInk)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: theme.monoStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
