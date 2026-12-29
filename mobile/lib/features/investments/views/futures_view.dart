import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/optical_state_widgets.dart';
import '../futures_models.dart';
import '../investment_providers.dart';
import '../position_detail_models.dart';
import '../widgets/futures_detail_sheet.dart';
import '../widgets/holding_category_footer.dart';
import 'futures_history_lists.dart';

/// 币安合约总览子视图（4-KPI 含 uniMMR + 当前持仓 / 成交历史 / 资金费率）。
class FuturesView extends ConsumerWidget {
  const FuturesView({super.key, required this.privacyMode});

  final bool privacyMode;

  Color _pnlColor(OpticalThemeData theme, Decimal value) {
    if (value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final subTab = ref.watch(futuresSubTabProvider);
    final overviewAsync = ref.watch(futuresOverviewProvider);

    return overviewAsync.when(
      loading: () => const OpticalSkeletonView(
        preset: OpticalSkeletonPreset.analyticsPage,
        caption: '正在加载合约数据...',
      ),
      error: (err, _) => OpticalErrorStateCard(
        message: formatFriendlyError(err, fallback: '加载合约数据失败'),
        onRetry: () => ref.invalidate(futuresOverviewProvider),
      ),
      data: (ov) {
        final mmr = ov.primaryUniMmr;
        final mmrText = mmr != null ? trimDecimalText(mmr, maxDecimals: 2) : '--';
        // 24h 净盈亏 = 已实现盈亏 + 资金费净额 − 手续费。
        final pnl24h = ov.totalRealized24hUsd +
            ov.totalFunding24hUsd -
            ov.totalCommission24hUsd;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpticalSurfaceCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _FutKpi(
                          label: '统一净权益 (USD)',
                          value: MoneyUtils.formatCurrency(
                            ov.totalActualEquityUsd,
                            currency: 'USD',
                            privacyMode: privacyMode,
                          ),
                          color: theme.text,
                        ),
                      ),
                      Expanded(
                        child: _FutKpi(
                          label: '未实现盈亏',
                          value: MoneyUtils.formatCurrency(
                            ov.totalUnrealizedUsd,
                            currency: 'USD',
                            showPlus: true,
                            privacyMode: privacyMode,
                          ),
                          color: _pnlColor(theme, ov.totalUnrealizedUsd),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _FutKpi(
                          label: '24h 净盈亏',
                          value: MoneyUtils.formatCurrency(
                            pnl24h,
                            currency: 'USD',
                            showPlus: true,
                            privacyMode: privacyMode,
                          ),
                          color: _pnlColor(theme, pnl24h),
                        ),
                      ),
                      // 风险率 uniMMR 与账户风控状态码并列展示，缺省时回退 `--`。
                      Expanded(
                        child: _FutKpi(
                          label: '风险率 (uniMMR)',
                          value: ov.primaryAccountStatus != null
                              ? '$mmrText · ${ov.primaryAccountStatus}'
                              : mmrText,
                          color: theme.finance.warning,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TravelingGlassTabs(
              compact: true,
              labels: const ['当前持仓', '成交历史', '资金费率/盈亏'],
              selectedIndex: subTab,
              onSelected: (i) =>
                  ref.read(futuresSubTabProvider.notifier).state = i,
            ),
            const SizedBox(height: 10),
            if (subTab == 0)
              _PositionsList(overview: ov, privacyMode: privacyMode)
            else if (subTab == 1)
              FuturesTradesList(privacyMode: privacyMode)
            else
              FuturesIncomesList(privacyMode: privacyMode),
          ],
        );
      },
    );
  }
}

class _PositionsList extends StatelessWidget {
  const _PositionsList({required this.overview, required this.privacyMode});

  final FuturesOverviewData overview;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    if (overview.positions.isEmpty) {
      return const OpticalEmptyStateCard(
        icon: LucideIcons.activity,
        title: '当前无合约持仓',
        subtitle: '同步币安只读 API 后可在此查看持仓与风险率',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpticalSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < overview.positions.length; i++) ...[
                if (i > 0) Divider(height: 1, color: theme.divider),
                _PositionRow(
                  pos: overview.positions[i],
                  baseCurrency: overview.baseCurrency,
                  privacyMode: privacyMode,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        FuturesPositionsFooterCard(
          positions: overview.positions,
          privacyMode: privacyMode,
        ),
      ],
    );
  }
}

class _PositionRow extends StatelessWidget {
  const _PositionRow({
    required this.pos,
    required this.baseCurrency,
    required this.privacyMode,
  });

  final FuturesPositionItem pos;
  final String baseCurrency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    // 多/空方向色跟随用户 CN/Global 涨跌色盘偏好，与盈亏数值语义保持一致。
    final sideColor = pos.isLong ? theme.finance.pnlUp : theme.finance.pnlDown;
    final pnlColor = pos.unrealizedPnlUsd > Decimal.zero
        ? theme.finance.pnlUp
        : (pos.unrealizedPnlUsd < Decimal.zero
            ? theme.finance.pnlDown
            : theme.text);
    return InkWell(
      onTap: () => showFuturesPositionDetailSheet(
        context,
        pos: pos,
        baseCurrency: baseCurrency,
        privacyMode: privacyMode,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        pos.symbol,
                        style: theme.monoStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${pos.isLong ? '多' : '空'} ${pos.leverage}x',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: sideColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '均价 ${privacyMode ? '****' : trimDecimalText(pos.entryPrice, maxDecimals: 4)} → 标记 ${privacyMode ? '****' : trimDecimalText(pos.markPrice, maxDecimals: 4)}',
                    style: theme.monoStyle(fontSize: 10.5, color: theme.textDim),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  MoneyUtils.formatCurrency(
                    pos.unrealizedPnlUsd,
                    currency: 'USD',
                    showPlus: true,
                    privacyMode: privacyMode,
                  ),
                  style: theme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: pnlColor,
                  ),
                ),
                Text(
                  pos.roePct != null
                      ? MoneyUtils.formatPercent(
                          pos.roePct!,
                          privacyMode: privacyMode,
                        )
                      : '--',
                  style: theme.monoStyle(fontSize: 10.5, color: pnlColor),
                ),
              ],
            ),
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronRight, size: 14, color: theme.textDim),
          ],
        ),
      ),
    );
  }
}

class _FutKpi extends StatelessWidget {
  const _FutKpi({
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
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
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
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
