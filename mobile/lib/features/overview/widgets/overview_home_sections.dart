import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../overview_models.dart';
import 'overview_cards.dart';

/// 资产分布分段条与图例卡片。
class HomeAllocationCard extends StatelessWidget {
  const HomeAllocationCard({
    super.key,
    required this.items,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onTapCategory,
  });

  final List<AssetAllocationItem> items;
  final String baseCurrency;
  final bool privacyMode;
  final ValueChanged<String> onTapCategory;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final palette = deriveOverviewPalette(theme);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final visible = items.where((e) => e.amount > Decimal.zero).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OverviewSectionHeader(title: '资产分布'),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 10,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0)
                      SizedBox(
                        width: 1.5,
                        child: ColoredBox(
                          color: theme.surface.withValues(alpha: 0.72),
                        ),
                      ),
                    Expanded(
                      flex: _ratioToFlex(visible[i].ratio),
                      child: GestureDetector(
                        onTap: () => onTapCategory(visible[i].category),
                        child: ColoredBox(
                          color: palette[i % palette.length],
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (var i = 0; i < visible.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => onTapCategory(visible[i].category),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.bubble.withValues(
                        alpha: theme.isDark ? 0.45 : 0.72,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: theme.rimBorder, width: 0.7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: palette[i % palette.length],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          visible[i].label,
                          style: TextStyle(fontSize: 11, color: theme.text),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          MoneyUtils.formatPercent(
                            visible[i].ratio,
                            isAlreadyPercent: false,
                            fractionDigits: 1,
                            showPlus: false,
                            privacyMode: privacyMode,
                          ),
                          style: theme.monoStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: dimInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static int _ratioToFlex(Decimal ratio) {
    final scaled = MoneyUtils.roundHalfUp(ratio * Decimal.fromInt(1000), 0);
    final raw = scaled.toBigInt().toInt();
    return raw < 12 ? 12 : raw;
  }
}

/// 首页近期流水卡（最新 5 笔）。
class HomeRecentTxCard extends StatelessWidget {
  const HomeRecentTxCard({
    super.key,
    required this.items,
    required this.privacyMode,
    required this.onSeeAll,
    required this.onTapItem,
  });

  final List<RecentTxItem> items;
  final bool privacyMode;
  final VoidCallback onSeeAll;
  final ValueChanged<RecentTxItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final shown = items.take(5).toList(growable: false);

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OverviewSectionHeader(
            title: '近期流水',
            trailingLabel: '全部流水',
            onTrailingTap: onSeeAll,
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  '暂无近期收支记录',
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ),
            )
          else
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) Divider(height: 12, color: theme.divider),
              _RecentTxRow(
                item: shown[i],
                privacyMode: privacyMode,
                onTap: () => onTapItem(shown[i]),
              ),
            ],
        ],
      ),
    );
  }
}

class _RecentTxRow extends StatelessWidget {
  const _RecentTxRow({
    required this.item,
    required this.privacyMode,
    required this.onTap,
  });

  final RecentTxItem item;
  final bool privacyMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final isIncome = item.txType == 'income';
    final isTransfer = item.txType == 'transfer';
    final label = item.categoryName?.isNotEmpty == true
        ? item.categoryName!
        : (item.note?.isNotEmpty == true
            ? item.note!
            : (isIncome ? '收入' : (isTransfer ? '转账' : '支出')));
    final amtColor = isIncome
        ? theme.finance.income
        : (isTransfer ? dimInk : theme.text);
    final prefix = isIncome ? '+' : (isTransfer ? '' : '−');

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (isIncome ? theme.finance.income : theme.primary)
                      .withValues(alpha: theme.isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isIncome
                      ? LucideIcons.arrowDownLeft
                      : (isTransfer
                          ? LucideIcons.arrowLeftRight
                          : LucideIcons.receiptText),
                  size: 16,
                  color: isIncome ? theme.finance.income : theme.primaryOnSurface,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.note?.isNotEmpty == true && item.note != label
                          ? '$label · ${item.note}'
                          : label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.text,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${item.accountName} · ${formatLocalMdHm(item.occurredAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: dimInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                privacyMode
                    ? '****'
                    : '$prefix${MoneyUtils.formatCurrency(item.amount.abs(), currency: item.currency)}',
                style: theme.monoStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: amtColor,
                ),
              ),
              const SizedBox(width: 2),
              Icon(LucideIcons.chevronRight, size: 14, color: dimInk),
            ],
          ),
        ),
      ),
    );
  }
}
