import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/account_channel_badge.dart';
import '../../../ui/theme/optical_theme.dart';
import '../account_models.dart';

export 'account_summary_banner.dart';

/// 分组账户卡片（右上角汇总分组总资金，内嵌单行账户 + 行内快捷操作按钮）。
class AccountGroupCard extends StatelessWidget {
  const AccountGroupCard({
    super.key,
    required this.title,
    this.groupKind,
    required this.items,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onTapAccount,
    required this.onQuickEntry,
    required this.onTransferOrRepay,
    required this.onViewPositions,
    required this.onCalibrate,
    this.onDeleteArchived,
  });

  final String title;

  /// 分组类型：`'cash' | 'investment' | 'liability'`（未显式传入时按组内账户推断）。
  final String? groupKind;
  final List<AccountSummaryItem> items;
  final String baseCurrency;
  final bool privacyMode;
  final ValueChanged<AccountSummaryItem> onTapAccount;
  final ValueChanged<AccountSummaryItem> onQuickEntry;
  final ValueChanged<AccountSummaryItem> onTransferOrRepay;
  final ValueChanged<AccountSummaryItem> onViewPositions;
  final ValueChanged<AccountSummaryItem> onCalibrate;
  final ValueChanged<AccountSummaryItem>? onDeleteArchived;

  String get _effectiveKind {
    if (groupKind != null) return groupKind!;
    if (items.any((a) => a.isLiability)) return 'liability';
    if (items.any((a) => a.isInvestment)) return 'investment';
    return 'cash';
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final totals = computeAccountGroupTotals(items);
    final kind = _effectiveKind;
    // 非负债分组只要组内含持仓（含支付宝基金）或投资组含可用现金，即展示资金/持仓双拆解。
    final showBreakdown = kind != 'liability' &&
        (totals.investBase > Decimal.zero ||
            (kind == 'investment' && totals.cashBase != Decimal.zero));
    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: theme.textDim,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${items.length}',
                      style: theme.monoStyle(fontSize: 11, color: theme.textDim),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          MoneyUtils.formatCurrency(
                            totals.totalAssetBase,
                            currency: baseCurrency,
                            privacyMode: privacyMode,
                          ),
                          maxLines: 1,
                          style: theme.monoStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.text,
                          ),
                        ),
                      ),
                      if (showBreakdown)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '资金 ${MoneyUtils.formatCurrency(totals.cashBase, currency: baseCurrency, privacyMode: privacyMode)} · 持仓 ${MoneyUtils.formatCurrency(totals.investBase, currency: baseCurrency, privacyMode: privacyMode)}',
                            maxLines: 1,
                            style: theme.monoStyle(
                              fontSize: 10.5,
                              color: theme.textDim,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            Divider(height: 1, color: theme.divider),
            _AccountRow(
              item: items[i],
              baseCurrency: baseCurrency,
              privacyMode: privacyMode,
              onTap: () => onTapAccount(items[i]),
              onQuickEntry: () => onQuickEntry(items[i]),
              onTransferOrRepay: () => onTransferOrRepay(items[i]),
              onViewPositions: () => onViewPositions(items[i]),
              onCalibrate: () => onCalibrate(items[i]),
              onDeleteArchived: onDeleteArchived != null
                  ? () => onDeleteArchived!(items[i])
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.item,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onTap,
    required this.onQuickEntry,
    required this.onTransferOrRepay,
    required this.onViewPositions,
    required this.onCalibrate,
    this.onDeleteArchived,
  });

  final AccountSummaryItem item;
  final String baseCurrency;
  final bool privacyMode;
  final VoidCallback onTap;
  final VoidCallback onQuickEntry;
  final VoidCallback onTransferOrRepay;
  final VoidCallback onViewPositions;
  final VoidCallback onCalibrate;
  final VoidCallback? onDeleteArchived;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final isForeign = item.currency != baseCurrency;
    final showHoldings = item.showsHoldingsView;
    final hasDebt = item.isLiability && item.debtAmount > Decimal.zero;
    // 负债负余额交由 formatCurrency 统一渲染（隐私模式下不泄露负号）。
    final displayPrimary = item.isLiability && item.currentBalance < Decimal.zero
        ? MoneyUtils.formatCurrency(
            item.currentBalance,
            currency: item.currency,
            privacyMode: privacyMode,
          )
        : MoneyUtils.formatCurrency(
            showHoldings ? item.totalAssetBase : item.currentBalance,
            currency: showHoldings ? baseCurrency : item.currency,
            privacyMode: privacyMode,
          );

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AccountChannelBadge(
                  accountType: item.accountType,
                  size: 36,
                  borderRadius: 11,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        item.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: theme.text,
                        ),
                      ),
                      _MiniTag(
                        label: accountTypeLabel(item.accountType),
                        color: theme.textDim,
                      ),
                      if (item.positionCount > 0)
                        _MiniTag(
                          label: '${item.positionCount}项持仓',
                          color: theme.primaryOnRaised,
                        )
                      else if (item.investMarketValueBase > Decimal.zero)
                        _MiniTag(
                          label: '含合约权益',
                          color: theme.primaryOnRaised,
                        ),
                      if (item.hasEstimated)
                        _MiniTag(label: '估', color: theme.finance.warning),
                      if (hasDebt)
                        _MiniTag(label: '待还', color: theme.finance.warning),
                      if (item.isArchived)
                        _MiniTag(label: '已归档', color: theme.textDim),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      displayPrimary,
                      style: theme.monoStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                    if (isForeign && !showHoldings)
                      Text(
                        '≈ ${MoneyUtils.formatCurrency(item.cashBalanceBase, currency: baseCurrency, privacyMode: privacyMode)}',
                        style: theme.monoStyle(
                          fontSize: 10.5,
                          color: theme.textDim,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 4),
                Icon(LucideIcons.chevronRight, size: 15, color: theme.textDim),
              ],
            ),
            if (showHoldings)
              Padding(
                padding: const EdgeInsets.only(left: 46, top: 3),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '资金 ${MoneyUtils.formatCurrency(item.cashBalanceBase, currency: baseCurrency, privacyMode: privacyMode)} · 持仓 ${MoneyUtils.formatCurrency(item.investMarketValueBase, currency: baseCurrency, privacyMode: privacyMode)}',
                      maxLines: 1,
                      style: theme.monoStyle(
                        fontSize: 11,
                        color: theme.textDim,
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (item.isLiability) ...[
                    OpticalButton(
                      label: '一键还款',
                      icon: LucideIcons.banknoteArrowUp,
                      variant: OpticalButtonVariant.tonal,
                      size: OpticalButtonSize.xs,
                      pill: true,
                      accentColor: theme.finance.warning,
                      onPressed: onTransferOrRepay,
                    ),
                    const SizedBox(width: 6),
                  ],
                  OpticalButton(
                    label: '记一笔',
                    icon: LucideIcons.plus,
                    variant: OpticalButtonVariant.secondary,
                    size: OpticalButtonSize.xs,
                    pill: true,
                    accentColor: theme.primaryOnRaised,
                    onPressed: onQuickEntry,
                  ),
                  if (!item.isLiability) ...[
                    const SizedBox(width: 6),
                    OpticalButton(
                      label: '划转',
                      icon: LucideIcons.arrowLeftRight,
                      variant: OpticalButtonVariant.secondary,
                      size: OpticalButtonSize.xs,
                      pill: true,
                      onPressed: onTransferOrRepay,
                    ),
                  ],
                  if (showHoldings) ...[
                    const SizedBox(width: 6),
                    OpticalButton(
                      label: '看持仓',
                      icon: LucideIcons.chartCandlestick,
                      variant: OpticalButtonVariant.secondary,
                      size: OpticalButtonSize.xs,
                      pill: true,
                      accentColor: theme.primaryOnRaised,
                      onPressed: onViewPositions,
                    ),
                  ],
                  const SizedBox(width: 6),
                  OpticalButton(
                    label: '校准',
                    icon: LucideIcons.scale,
                    variant: OpticalButtonVariant.secondary,
                    size: OpticalButtonSize.xs,
                    pill: true,
                    onPressed: onCalibrate,
                  ),
                  if (item.isArchived && onDeleteArchived != null) ...[
                    const SizedBox(width: 6),
                    OpticalButton(
                      label: '删除',
                      icon: LucideIcons.trash2,
                      variant: OpticalButtonVariant.danger,
                      size: OpticalButtonSize.xs,
                      pill: true,
                      onPressed: onDeleteArchived,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
