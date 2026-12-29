// 持仓详情分轮交易流水卡片：按清仓/复买轮次分组展示每轮战绩与交易行。
import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../position_detail_models.dart';
import 'position_detail_sections.dart';

/// 按持仓轮次（最新轮在上）分组呈现交易流水，无轮次数据时回退平铺展示。
class PositionRoundsTxCard extends StatelessWidget {
  const PositionRoundsTxCard({
    super.key,
    required this.detail,
    required this.privacyMode,
    required this.onEditTx,
    required this.onDeleteTx,
  });

  final PositionDetailData detail;
  final bool privacyMode;
  final ValueChanged<InvestmentTxItem> onEditTx;
  final ValueChanged<InvestmentTxItem> onDeleteTx;

  Color _pnlColor(OpticalThemeData theme, Decimal value) {
    if (value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final txs = detail.transactions;
    final rounds = detail.rounds;
    final ccy = detail.position.baseCurrency;
    final txById = <String, InvestmentTxItem>{
      for (final tx in txs) tx.id: tx,
    };

    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            rounds.isNotEmpty
                ? '分轮交易流水（共 ${rounds.length} 轮 · ${txs.length} 笔）'
                : '交易流水 (${txs.length})',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: theme.text,
            ),
          ),
          if (txs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text('暂无交易流水', style: TextStyle(color: dimInk)),
              ),
            )
          else if (rounds.isEmpty)
            for (var i = 0; i < txs.length; i++) ...[
              if (i > 0) Divider(height: 1, color: theme.divider),
              PositionTxRow(
                tx: txs[i],
                privacyMode: privacyMode,
                onEdit: () => onEditTx(txs[i]),
                onDelete: () => onDeleteTx(txs[i]),
              ),
            ]
          else
            for (var rIdx = 0; rIdx < rounds.length; rIdx++) ...[
              if (rIdx > 0) const SizedBox(height: 10) else const SizedBox(height: 8),
              _RoundBlock(
                round: rounds[rIdx],
                txs: rounds[rIdx].txIds
                    .map((id) => txById[id])
                    .whereType<InvestmentTxItem>()
                    .toList()
                  ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
                baseCurrency: ccy,
                privacyMode: privacyMode,
                pnlColor: _pnlColor(theme, rounds[rIdx].totalPnlBase),
                onEditTx: onEditTx,
                onDeleteTx: onDeleteTx,
              ),
            ],
        ],
      ),
    );
  }
}

class _RoundBlock extends StatelessWidget {
  const _RoundBlock({
    required this.round,
    required this.txs,
    required this.baseCurrency,
    required this.privacyMode,
    required this.pnlColor,
    required this.onEditTx,
    required this.onDeleteTx,
  });

  final PositionRoundItem round;
  final List<InvestmentTxItem> txs;
  final String baseCurrency;
  final bool privacyMode;
  final Color pnlColor;
  final ValueChanged<InvestmentTxItem> onEditTx;
  final ValueChanged<InvestmentTxItem> onDeleteTx;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final statusColor = round.isOpen ? theme.finance.success : dimInk;
    final dateText =
        '${round.startedAt}${round.endedAt != null ? ' ~ ${round.endedAt}' : ' 至今'} · ${round.holdingDays}天';

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        color: theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.35 : 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.divider, width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '第 ${round.roundNo} 轮',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  round.isOpen ? '持仓中' : '已清仓',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              const Spacer(),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${MoneyUtils.formatCurrency(round.totalPnlBase, currency: baseCurrency, showPlus: true, privacyMode: privacyMode)}${round.returnPct != null ? ' (${MoneyUtils.formatPercent(round.returnPct!, privacyMode: privacyMode)})' : ''}',
                    style: theme.monoStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: pnlColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            dateText,
            style: theme.monoStyle(fontSize: 10, color: dimInk),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < txs.length; i++) ...[
            Divider(height: 1, color: theme.divider),
            PositionTxRow(
              tx: txs[i],
              privacyMode: privacyMode,
              onEdit: () => onEditTx(txs[i]),
              onDelete: () => onDeleteTx(txs[i]),
            ),
          ],
        ],
      ),
    );
  }
}
