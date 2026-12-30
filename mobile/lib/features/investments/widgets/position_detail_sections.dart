import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../accounts/account_models.dart';
import '../investment_models.dart';
import '../position_detail_models.dart';

/// 持仓详情页核心总览卡 + 9 项详细指标网格。
class PositionHeroMetricsCard extends StatelessWidget {
  const PositionHeroMetricsCard({
    super.key,
    required this.detail,
    required this.privacyMode,
  });

  final PositionDetailData detail;
  final bool privacyMode;

  Color _pnlColor(OpticalThemeData theme, Decimal? value) {
    if (value == null || value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final pos = detail.position;
    final m = detail.metrics;
    final ccy = pos.baseCurrency;
    final isForeign = pos.currency != pos.baseCurrency;

    final items = <(String, String, Color)>[
      (
        '持有数量',
        privacyMode ? '****' : trimDecimalText(pos.quantity, maxDecimals: 4),
        theme.text,
      ),
      (
        '均价 → 现价',
        privacyMode
            ? '****'
            : '${trimDecimalText(pos.avgCost, maxDecimals: 3)} → ${trimDecimalText(pos.latestPrice, maxDecimals: 3)}',
        theme.text,
      ),
      (
        '持仓成本',
        MoneyUtils.formatCurrency(
          pos.costBasisBase,
          currency: ccy,
          privacyMode: privacyMode,
        ),
        theme.text,
      ),
      (
        settledMetricLabel(pos.settledDate),
        pos.yesterdayPnlBase != null
            ? MoneyUtils.formatCurrency(
                pos.yesterdayPnlBase!,
                currency: ccy,
                showPlus: true,
                privacyMode: privacyMode,
              )
            : '--',
        _pnlColor(theme, pos.yesterdayPnlBase),
      ),
      (
        pos.liveStatus == 'estimated' ? '今日估算' : '今日实时',
        pos.liveStatus == 'pending_nav'
            ? 'T+1待公布'
            : (pos.livePnlBase != null
                ? MoneyUtils.formatCurrency(
                    pos.livePnlBase!,
                    currency: ccy,
                    showPlus: true,
                    privacyMode: privacyMode,
                  )
                : '待开盘'),
        pos.liveStatus == 'pending_nav'
            ? theme.finance.warning
            : _pnlColor(theme, pos.livePnlBase),
      ),
      (
        '综合总收益',
        MoneyUtils.formatCurrency(
          m.totalReturnBase,
          currency: ccy,
          showPlus: true,
          privacyMode: privacyMode,
        ),
        _pnlColor(theme, m.totalReturnBase),
      ),
      (
        '区间高 / 低',
        '${m.periodHighPrice != null ? trimDecimalText(m.periodHighPrice!, maxDecimals: 3) : '--'} / ${m.periodLowPrice != null ? trimDecimalText(m.periodLowPrice!, maxDecimals: 3) : '--'}',
        theme.text,
      ),
      (
        '统计胜率',
        '${m.winRatePct != null ? '${m.winRatePct}%' : '--'} (${m.winDays}/${m.lossDays})',
        theme.text,
      ),
      (
        isForeign ? '标的/汇率' : '已实现/分红',
        isForeign
            ? '${MoneyUtils.formatAmount(pos.assetPnlBase, showPlus: true, privacyMode: privacyMode)} / ${MoneyUtils.formatAmount(pos.fxPnlBase, showPlus: true, privacyMode: privacyMode)}'
            : '${MoneyUtils.formatAmount(pos.realizedPnlBase, showPlus: true, privacyMode: privacyMode)} / ${MoneyUtils.formatAmount(pos.dividendTotalBase, privacyMode: privacyMode)}',
        theme.text,
      ),
    ];

    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    return OpticalSurfaceCard(
      heroHighlight: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pos.isClosed ? '已清仓 · 最终累计盈亏 ($ccy)' : '当前市值 ($ccy)',
                      style: TextStyle(fontSize: 11, color: dimInk),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        pos.isClosed
                            ? MoneyUtils.formatCurrency(
                                m.totalReturnBase,
                                currency: ccy,
                                showPlus: true,
                                privacyMode: privacyMode,
                              )
                            : MoneyUtils.formatCurrency(
                                pos.marketValueBase,
                                currency: ccy,
                                privacyMode: privacyMode,
                              ),
                        style: theme.monoStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: pos.isClosed
                              ? _pnlColor(theme, m.totalReturnBase)
                              : theme.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        pos.isClosed
                            ? '已实现 ${MoneyUtils.formatCurrency(pos.realizedPnlBase, currency: ccy, showPlus: true, privacyMode: privacyMode)} · 分红 ${MoneyUtils.formatCurrency(pos.dividendTotalBase, currency: ccy, privacyMode: privacyMode)}${m.totalReturnPct != null ? ' (${MoneyUtils.formatPercent(m.totalReturnPct!, privacyMode: privacyMode)})' : ''}'
                            : '${m.roundCount > 1 ? '本轮浮盈' : '持有'} ${MoneyUtils.formatCurrency(pos.unrealizedPnlBase, currency: ccy, showPlus: true, privacyMode: privacyMode)}${pos.unrealizedPnlPct != null ? ' (${MoneyUtils.formatPercent(pos.unrealizedPnlPct!, privacyMode: privacyMode)})' : ''}',
                        style: theme.monoStyle(
                          fontSize: 12,
                          color: pos.isClosed
                              ? dimInk
                              : _pnlColor(theme, pos.unrealizedPnlBase),
                        ),
                      ),
                    ),
                    if (!pos.isClosed && m.roundCount > 1) ...[
                      const SizedBox(height: 2),
                      Text(
                        '历史总累计（共${m.roundCount}轮） ${MoneyUtils.formatCurrency(m.totalReturnBase, currency: ccy, showPlus: true, privacyMode: privacyMode)}',
                        style: theme.monoStyle(
                          fontSize: 10.5,
                          color: _pnlColor(theme, m.totalReturnBase),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (pos.isClosed)
                      _Pill(
                        text: m.roundCount > 1 ? '已清仓 · ${m.roundCount}轮' : '已清仓',
                        color: dimInk,
                      )
                    else if (m.breakevenGainPct != null)
                      _Pill(
                        text: '距回本需涨 +${m.breakevenGainPct}%',
                        color: theme.finance.warning,
                      )
                    else if (m.profitCushionPct != null)
                      _Pill(
                        text: '盈利安全垫 ${m.profitCushionPct}%',
                        color: theme.finance.success,
                      ),
                    const SizedBox(height: 6),
                    Text(
                      pos.isClosed
                          ? (pos.closedAt != null ? '清仓 ${pos.closedAt}' : '已清仓')
                          : '本轮 ${m.currentRoundHoldingDays > 0 ? m.currentRoundHoldingDays : m.holdingDays}天 · 组合 ${m.portfolioWeightPct}%',
                      textAlign: TextAlign.right,
                      style: theme.monoStyle(fontSize: 10.5, color: dimInk),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: theme.divider),
          const SizedBox(height: 6),
          for (var r = 0; r < items.length; r += 3) ...[
            if (r > 0) Divider(height: 1, thickness: 0.7, color: theme.divider),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < 3; c++) ...[
                    if (c > 0)
                      VerticalDivider(width: 1, thickness: 0.7, color: theme.divider),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              items[r + c].$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: dimInk),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                items[r + c].$2,
                                maxLines: 1,
                                style: theme.monoStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: items[r + c].$3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 持仓买卖/分红流水行（支持编辑/删除）。
class PositionTxRow extends StatelessWidget {
  const PositionTxRow({
    super.key,
    required this.tx,
    required this.privacyMode,
    required this.onEdit,
    required this.onDelete,
  });

  final InvestmentTxItem tx;
  final bool privacyMode;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${investmentEventLabel(tx.eventType)} · ${formatLocalDateTimeShort(tx.occurredAt)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '数量 ${privacyMode ? '****' : trimDecimalText(tx.quantityDelta, maxDecimals: 4)} · 单价 ${privacyMode ? '****' : trimDecimalText(tx.unitPrice, maxDecimals: 4)} · 费 ${privacyMode ? '****' : trimDecimalText(tx.fee, maxDecimals: 2)}',
                  style: theme.monoStyle(fontSize: 10.5, color: theme.textDim),
                ),
              ],
            ),
          ),
          OpticalIconAction(
            icon: LucideIcons.pencil,
            tooltip: '编辑流水',
            variant: OpticalIconActionVariant.ghost,
            size: OpticalIconActionSize.sm,
            onPressed: onEdit,
          ),
          const SizedBox(width: 2),
          OpticalIconAction(
            icon: LucideIcons.trash2,
            tooltip: '删除流水',
            variant: OpticalIconActionVariant.danger,
            size: OpticalIconActionSize.sm,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
