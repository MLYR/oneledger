// 极速记账抽屉配套区块：单行顶栏、转账双户面板、一体化备注金额栏与账户选择器。
import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/account_channel_badge.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';

export 'quick_entry_account_picker.dart';

/// 记一笔抽屉单行顶栏：左关闭｜中支出/收入/转账滑块｜右自动记账入口。
class QuickEntryTopBar extends StatelessWidget {
  const QuickEntryTopBar({
    super.key,
    required this.txTypeIndex,
    required this.onTypeChanged,
  });

  final int txTypeIndex;
  final ValueChanged<int> onTypeChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        OpticalIconAction.close(
          size: OpticalIconActionSize.md,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: TravelingGlassTabs(
            labels: const ['支出', '收入', '转账'],
            compact: true,
            refractionEnabled: false,
            selectedIndex: txTypeIndex,
            onSelected: onTypeChanged,
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: '自动记账',
          child: OpticalButton(
            key: const Key('quick_entry_auto_bookkeeping_chip'),
            label: '自动',
            icon: LucideIcons.scanLine,
            variant: OpticalButtonVariant.tonal,
            size: OpticalButtonSize.xs,
            pill: true,
            onPressed: () {
              Navigator.of(context).pop();
              context.push('/settings/auto-bookkeeping');
            },
          ),
        ),
      ],
    );
  }
}

/// 转账模式中部主舞台：转出 / 转入双光学玻璃大卡 + 一键对调。
class QuickEntryTransferBoard extends StatelessWidget {
  const QuickEntryTransferBoard({
    super.key,
    required this.fromAccount,
    required this.toAccount,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
  });

  final AccountOption? fromAccount;
  final AccountOption? toAccount;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _accountCard(context, theme, '转出账户', fromAccount, onPickFrom),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: OpticalIconAction(
                  icon: LucideIcons.arrowUpDown,
                  tooltip: '对调账户',
                  variant: OpticalIconActionVariant.tonal,
                  size: OpticalIconActionSize.md,
                  circular: true,
                  onPressed: onSwap,
                ),
              ),
            ),
            _accountCard(context, theme, '转入账户', toAccount, onPickTo),
          ],
        ),
      ),
    );
  }

  Widget _accountCard(
    BuildContext context,
    OpticalThemeData theme,
    String role,
    AccountOption? account,
    VoidCallback onTap,
  ) {
    final dimInk =
        OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    return OpticalSurfaceCard(
      flat: true,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          AccountChannelBadge(
            accountType: account?.accountType ?? 'bank',
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(role, style: TextStyle(fontSize: 11, color: dimInk)),
                const SizedBox(height: 2),
                Text(
                  account?.name ?? '点击选择账户',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
              ],
            ),
          ),
          if (account != null) ...[
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(account.currency, style: TextStyle(fontSize: 10.5, color: dimInk)),
                Text(
                  MoneyUtils.formatCurrency(
                    account.currentBalance,
                    currency: account.currency,
                  ),
                  style: theme.monoStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(width: 4),
          Icon(LucideIcons.chevronRight, size: 16, color: dimInk),
        ],
      ),
    );
  }
}

/// 底部键盘上方一体化单手输入条：左账户圆钮 + 右胶囊（备注输入 | 实时金额）。
class QuickEntryInputBar extends StatelessWidget {
  const QuickEntryInputBar({
    super.key,
    required this.txType,
    required this.activeAccount,
    required this.summaryLabel,
    this.errorText,
    required this.noteController,
    this.noteFocusNode,
    this.onSubmitted,
    required this.currency,
    required this.expression,
    required this.evaluated,
    required this.hasOperator,
    required this.onPickAccount,
  });

  final String txType;
  final AccountOption? activeAccount;
  final String? summaryLabel;
  final String? errorText;
  final TextEditingController noteController;
  final FocusNode? noteFocusNode;
  final ValueChanged<String>? onSubmitted;
  final String currency;
  final String expression;
  final Decimal evaluated;
  final bool hasOperator;
  final VoidCallback onPickAccount;

  /// 返回输入条固定占位高度（顶部单行摘要/错误行 + 46dp 账户与输入胶囊），确保底层占位槽与悬浮层严丝合缝。
  static double slotHeightFor(double textScale) =>
      (20.0 * textScale.clamp(1.0, 1.35)).ceilToDouble() + 46.0;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk =
        OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final symbol = MoneyUtils.currencySymbol(currency);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
    final statusHeight = (20.0 * textScale).ceilToDouble();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 固定顶部摘要/错误行高度，避免校验报错显隐导致悬浮输入条跳动。
        SizedBox(
          height: statusHeight,
          child: Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 2),
            child: errorText != null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      errorText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: theme.finance.danger),
                    ),
                  )
                : (summaryLabel != null && summaryLabel!.isNotEmpty
                    ? Row(
                        children: [
                          Expanded(
                            child: Text(
                              summaryLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: dimInk),
                            ),
                          ),
                          if (hasOperator)
                            Text(
                              '= $symbol${MoneyUtils.formatAmount(evaluated, fractionDigits: 2)}',
                              style: theme.monoStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.primaryOnSurface,
                              ),
                            ),
                        ],
                      )
                    : const SizedBox.shrink()),
          ),
        ),
        Row(
          children: [
            Tooltip(
              message: activeAccount?.name ?? '选择账户',
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const ValueKey('quick_entry_account_btn'),
                  customBorder: const CircleBorder(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onPickAccount();
                  },
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.surfaceRaised,
                      border: Border.all(color: theme.rimBorder, width: 0.9),
                    ),
                    child: txType == 'transfer'
                        ? Icon(
                            LucideIcons.arrowLeftRight,
                            size: 18,
                            color: theme.primaryOnSurface,
                          )
                        : AccountChannelIcon(
                            accountType: activeAccount?.accountType ?? 'wallet',
                            size: 20,
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: theme.surfaceRaised,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: theme.primary.withValues(alpha: 0.28),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: TextField(
                        controller: noteController,
                        focusNode: noteFocusNode,
                        textInputAction: TextInputAction.done,
                        onSubmitted: onSubmitted,
                        style: TextStyle(fontSize: 13.5, color: theme.text),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: '点击输入备注...',
                          hintStyle: TextStyle(fontSize: 13, color: dimInk),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 132),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          expression.isEmpty ? '${symbol}0.00' : '$symbol$expression',
                          maxLines: 1,
                          style: theme.monoStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: expression.isEmpty ? dimInk : theme.text,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
