import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/account_channel_badge.dart';
import '../../../ui/theme/optical_theme.dart';
import '../account_models.dart';
import 'account_detail_parts.dart';

/// 账户详情顶部余额与快捷操作卡片。
class AccountDetailHeroCard extends StatelessWidget {
  const AccountDetailHeroCard({
    super.key,
    required this.account,
    required this.baseCurrency,
    required this.inflow,
    required this.outflow,
    required this.privacyMode,
    required this.onQuickEntry,
    required this.onTransferOrRepay,
    required this.onViewPositions,
    required this.onReconcile,
  });

  final AccountSummaryItem account;
  final String baseCurrency;
  final Decimal inflow;
  final Decimal outflow;
  final bool privacyMode;
  final VoidCallback onQuickEntry;
  final VoidCallback onTransferOrRepay;
  final VoidCallback onViewPositions;
  final VoidCallback onReconcile;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final hasDebt = account.isLiability && account.debtAmount > Decimal.zero;
    final balStr = account.isLiability && account.currentBalance < Decimal.zero
        ? '−${MoneyUtils.formatCurrency(account.debtAmount, currency: account.currency, privacyMode: privacyMode)}'
        : MoneyUtils.formatCurrency(
            account.currentBalance,
            currency: account.currency,
            privacyMode: privacyMode,
          );

    return OpticalSurfaceCard(
      heroHighlight: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AccountChannelBadge(
                accountType: account.accountType,
                size: 30,
                borderRadius: 9,
              ),
              const SizedBox(width: 8),
              Text(
                account.isLiability ? '当前待还余额' : '当前账户余额',
                style: TextStyle(fontSize: 11.5, color: dimInk),
              ),
              if (hasDebt) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: theme.finance.warning.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '待还',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: theme.finance.warning,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              balStr,
              style: theme.monoStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: theme.text,
              ),
            ),
          ),
          if (account.isInvestment) ...[
            const SizedBox(height: 3),
            Text(
              '总资产(含持仓) ${MoneyUtils.formatCurrency(account.totalAssetBase, currency: baseCurrency, privacyMode: privacyMode)} · 持仓 ${account.positionCount} 项',
              style: theme.monoStyle(fontSize: 11.5, color: dimInk),
            ),
          ],
          const SizedBox(height: 12),
          AccountIntervalStats(
            inflow: inflow,
            outflow: outflow,
            currency: account.currency,
            privacyMode: privacyMode,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _QuickBtn(
                icon: LucideIcons.plus,
                label: '记一笔',
                onTap: onQuickEntry,
              ),
              _QuickBtn(
                icon: account.isLiability
                    ? LucideIcons.banknoteArrowUp
                    : LucideIcons.arrowLeftRight,
                label: account.isLiability ? '一键还款' : '资金划转',
                onTap: onTransferOrRepay,
              ),
              if (account.isInvestment)
                _QuickBtn(
                  icon: LucideIcons.chartCandlestick,
                  label: '看持仓',
                  onTap: onViewPositions,
                ),
              _QuickBtn(
                icon: LucideIcons.scale,
                label: '校准对账',
                onTap: onReconcile,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickBtn extends StatelessWidget {
  const _QuickBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: theme.surfaceRaised
                .withValues(alpha: theme.isDark ? 0.72 : 0.90),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: theme.rimBorder, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: theme.primaryOnRaised),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
