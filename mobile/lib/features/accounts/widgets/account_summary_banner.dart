import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../account_models.dart';

/// 账户总览 4-KPI 卡片与三色结构比例条。
class AccountSummaryBanner extends StatelessWidget {
  const AccountSummaryBanner({
    super.key,
    required this.summary,
    required this.privacyMode,
  });

  final AccountsSummaryResponse summary;
  final bool privacyMode;

  int _flexFor(Decimal value, Decimal total) {
    if (total <= Decimal.zero || value <= Decimal.zero) return 0;
    final bp = MoneyUtils.roundHalfUp(
      MoneyUtils.safeDivide(value, total, scale: 4) * Decimal.fromInt(1000),
      0,
    ).toBigInt().toInt();
    return bp.clamp(0, 1000);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final ccy = summary.baseCurrency;
    final totalAbs = summary.totalCashBase.abs() +
        summary.totalInvestBase.abs() +
        summary.totalLiabilityBase.abs();
    final cashFlex = _flexFor(summary.totalCashBase, totalAbs);
    final investFlex = _flexFor(summary.totalInvestBase, totalAbs);
    final debtFlex = _flexFor(summary.totalLiabilityBase, totalAbs);
    final cashPct = MoneyUtils.percentOf(summary.totalCashBase, totalAbs);
    final investPct = MoneyUtils.percentOf(summary.totalInvestBase, totalAbs);
    final debtPct = MoneyUtils.percentOf(summary.totalLiabilityBase, totalAbs);

    return OpticalSurfaceCard(
      heroHighlight: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _KpiTile(
                  label: '净资产',
                  value: MoneyUtils.formatCurrency(
                    summary.netWorthBase,
                    currency: ccy,
                    privacyMode: privacyMode,
                  ),
                  valueColor: theme.text,
                ),
              ),
              Expanded(
                child: _KpiTile(
                  label: '可用资金',
                  value: MoneyUtils.formatCurrency(
                    summary.totalCashBase,
                    currency: ccy,
                    privacyMode: privacyMode,
                  ),
                  valueColor: theme.finance.income,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _KpiTile(
                  label: '投资市值',
                  value: MoneyUtils.formatCurrency(
                    summary.totalInvestBase,
                    currency: ccy,
                    privacyMode: privacyMode,
                  ),
                  valueColor: theme.primaryOnRaised,
                ),
              ),
              Expanded(
                child: _KpiTile(
                  label: '负债待还',
                  badge: summary.totalLiabilityBase > Decimal.zero ? '待还' : null,
                  badgeColor: theme.finance.warning,
                  value: summary.totalLiabilityBase > Decimal.zero
                      ? '−${MoneyUtils.formatCurrency(summary.totalLiabilityBase, currency: ccy, privacyMode: privacyMode)}'
                      : MoneyUtils.formatCurrency(
                          Decimal.zero,
                          currency: ccy,
                          privacyMode: privacyMode,
                        ),
                  valueColor: theme.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 7,
              child: totalAbs <= Decimal.zero
                  ? ColoredBox(color: theme.divider)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (cashFlex > 0)
                          Expanded(
                            flex: cashFlex,
                            child: ColoredBox(
                              color: theme.finance.income,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (investFlex > 0)
                          Expanded(
                            flex: investFlex,
                            child: ColoredBox(
                              color: theme.primary,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (debtFlex > 0)
                          Expanded(
                            flex: debtFlex,
                            child: ColoredBox(
                              color: theme.finance.warning,
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _LegendDot(
                color: theme.finance.income,
                label:
                    '资金 ${MoneyUtils.formatPercent(cashPct, showPlus: false, fractionDigits: 1)}',
                textColor: dimInk,
              ),
              _LegendDot(
                color: theme.primary,
                label:
                    '投资 ${MoneyUtils.formatPercent(investPct, showPlus: false, fractionDigits: 1)}',
                textColor: dimInk,
              ),
              _LegendDot(
                color: theme.finance.warning,
                label:
                    '负债 ${MoneyUtils.formatPercent(debtPct, showPlus: false, fractionDigits: 1)}',
                textColor: dimInk,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.valueColor,
    this.badge,
    this.badgeColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final String? badge;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: dimInk)),
            if (badge != null && badgeColor != null) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: badgeColor!.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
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
            value,
            maxLines: 1,
            style: theme.monoStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    required this.textColor,
  });

  final Color color;
  final String label;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11, color: textColor)),
      ],
    );
  }
}
