import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../overview_models.dart';
import 'overview_cards.dart';

/// 首页持仓异动 Top 4 卡片。
class HomeTopMoversCard extends StatelessWidget {
  const HomeTopMoversCard({
    super.key,
    required this.items,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onTapMover,
    this.onSeeAll,
  });

  final List<TopMoverItem> items;
  final String baseCurrency;
  final bool privacyMode;
  final ValueChanged<TopMoverItem> onTapMover;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final shown = items.take(4).toList(growable: false);
    if (shown.isEmpty) return const SizedBox.shrink();

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OverviewSectionHeader(
            title: '持仓异动 Top 4',
            trailingLabel: onSeeAll != null ? '全部持仓' : null,
            onTrailingTap: onSeeAll,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) Divider(height: 12, color: theme.divider),
            _MoverRow(
              item: shown[i],
              baseCurrency: baseCurrency,
              privacyMode: privacyMode,
              dimInk: dimInk,
              onTap: () => onTapMover(shown[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _MoverRow extends StatelessWidget {
  const _MoverRow({
    required this.item,
    required this.baseCurrency,
    required this.privacyMode,
    required this.dimInk,
    required this.onTap,
  });

  final TopMoverItem item;
  final String baseCurrency;
  final bool privacyMode;
  final Color dimInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final displayPnl =
        item.livePnlBase ?? item.yesterdayPnlBase ?? item.todayPnlBase;
    final pct = item.changePct ?? item.yesterdayChangePct;
    final tone = overviewPnlColor(theme, displayPnl);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      OverviewBadge(
                        label: overviewAssetClassLabel(item.assetClass),
                        color: theme.accent,
                      ),
                      if (item.isEstimated) ...[
                        const SizedBox(width: 4),
                        OverviewBadge(label: '估', color: theme.finance.warning),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${item.symbol} · ${item.livePnlBase != null ? '盘中' : '昨收'}',
                    style: TextStyle(fontSize: 11, color: dimInk),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  privacyMode
                      ? '****'
                      : MoneyUtils.formatCurrency(
                          displayPnl,
                          currency: baseCurrency,
                          showPlus: true,
                        ),
                  style: theme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: tone,
                  ),
                ),
                if (pct != null)
                  Text(
                    MoneyUtils.formatPercent(pct, privacyMode: privacyMode),
                    style: theme.monoStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: tone,
                    ),
                  ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// 首页待到期周期提醒卡片。
class HomeUpcomingRecurringCard extends StatelessWidget {
  const HomeUpcomingRecurringCard({
    super.key,
    required this.items,
    required this.privacyMode,
    required this.onTapItem,
  });

  final List<UpcomingRecurringItem> items;
  final bool privacyMode;
  final ValueChanged<UpcomingRecurringItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OverviewSectionHeader(title: '待到期周期提醒'),
          const SizedBox(height: 8),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 10, color: theme.divider),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTapItem(items[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.calendarClock,
                      size: 16,
                      color: theme.finance.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            items[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: theme.text,
                            ),
                          ),
                          Text(
                            '到期 ${formatLocalMd(items[i].nextRunAt)} · 点此预填记账',
                            style: TextStyle(fontSize: 11, color: dimInk),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      privacyMode
                          ? '****'
                          : MoneyUtils.formatCurrency(
                              items[i].amount,
                              currency: items[i].currency,
                            ),
                      style: theme.monoStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
