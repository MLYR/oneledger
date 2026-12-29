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
    final showHoldings = account.showsHoldingsView;
    final hasDebt = account.isLiability && account.debtAmount > Decimal.zero;
    final balStr = showHoldings
        ? MoneyUtils.formatCurrency(
            account.totalAssetBase,
            currency: baseCurrency,
            privacyMode: privacyMode,
          )
        : MoneyUtils.formatCurrency(
            account.currentBalance,
            currency: account.currency,
            privacyMode: privacyMode,
          );
    final isForeign = account.currency != baseCurrency;
    final countSuffix =
        account.positionCount > 0 ? ' (${account.positionCount}项)' : '';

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
              Flexible(
                child: Text(
                  showHoldings
                      ? '账户总资产 ($baseCurrency)'
                      : (account.isLiability ? '当前待还余额' : '当前账户余额'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: dimInk),
                ),
              ),
              if (showHoldings && account.hasEstimated) ...[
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
                    '估',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: theme.finance.warning,
                    ),
                  ),
                ),
              ],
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
          if (showHoldings) ...[
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '可用资金 ${MoneyUtils.formatCurrency(account.cashBalanceBase, currency: baseCurrency, privacyMode: privacyMode)} · 持仓市值 ${MoneyUtils.formatCurrency(account.investMarketValueBase, currency: baseCurrency, privacyMode: privacyMode)}$countSuffix',
                maxLines: 1,
                style: theme.monoStyle(fontSize: 11.5, color: dimInk),
              ),
            ),
            if (isForeign) ...[
              const SizedBox(height: 2),
              Text(
                '原币可用资金 ${MoneyUtils.formatCurrency(account.currentBalance, currency: account.currency, privacyMode: privacyMode)}',
                style: theme.monoStyle(fontSize: 11, color: dimInk),
              ),
            ],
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
            spacing: 6,
            runSpacing: 6,
            children: [
              OpticalButton(
                label: '记一笔',
                icon: LucideIcons.plus,
                variant: OpticalButtonVariant.tonal,
                size: OpticalButtonSize.xs,
                pill: true,
                onPressed: onQuickEntry,
              ),
              OpticalButton(
                label: account.isLiability ? '一键还款' : '资金划转',
                icon: account.isLiability
                    ? LucideIcons.banknoteArrowUp
                    : LucideIcons.arrowLeftRight,
                variant: OpticalButtonVariant.secondary,
                size: OpticalButtonSize.xs,
                pill: true,
                accentColor: account.isLiability ? theme.finance.warning : null,
                onPressed: onTransferOrRepay,
              ),
              if (showHoldings)
                OpticalButton(
                  label: '看持仓',
                  icon: LucideIcons.chartCandlestick,
                  variant: OpticalButtonVariant.secondary,
                  size: OpticalButtonSize.xs,
                  pill: true,
                  onPressed: onViewPositions,
                ),
              OpticalButton(
                label: '校准对账',
                icon: LucideIcons.scale,
                variant: OpticalButtonVariant.secondary,
                size: OpticalButtonSize.xs,
                pill: true,
                onPressed: onReconcile,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
