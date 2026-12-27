import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';

/// 账单区间 3-KPI 汇总卡片（支出 / 收入 / 结余与笔数）。
class LedgerKpiSummaryCard extends StatelessWidget {
  const LedgerKpiSummaryCard({
    super.key,
    required this.expense,
    required this.income,
    required this.net,
    required this.totalCount,
    required this.baseCurrency,
    required this.privacyMode,
  });

  final Decimal expense;
  final Decimal income;
  final Decimal net;
  final int totalCount;
  final String baseCurrency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final netColor = net > Decimal.zero ? theme.finance.income : theme.text;

    return OpticalSurfaceCard(
      flat: true,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          _kpiColumn(
            theme,
            label: '支出',
            value: MoneyUtils.formatCurrency(
              expense,
              currency: baseCurrency,
              privacyMode: privacyMode,
            ),
            color: theme.text,
            dimInk: dimInk,
          ),
          _divider(theme),
          _kpiColumn(
            theme,
            label: '收入',
            value: MoneyUtils.formatCurrency(
              income,
              currency: baseCurrency,
              showPlus: income > Decimal.zero,
              privacyMode: privacyMode,
            ),
            color: income > Decimal.zero ? theme.finance.income : theme.text,
            dimInk: dimInk,
          ),
          _divider(theme),
          _kpiColumn(
            theme,
            label: '结余 · $totalCount笔',
            value: MoneyUtils.formatCurrency(
              net,
              currency: baseCurrency,
              showPlus: net > Decimal.zero,
              privacyMode: privacyMode,
            ),
            color: netColor,
            dimInk: dimInk,
          ),
        ],
      ),
    );
  }

  Widget _divider(OpticalThemeData theme) => Container(
        width: 1,
        height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        color: theme.divider,
      );

  Widget _kpiColumn(
    OpticalThemeData theme, {
    required String label,
    required String value,
    required Color color,
    required Color dimInk,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: dimInk),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.monoStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
