import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../shared/optical_state_widgets.dart';
import '../shell/shell_state.dart';
import 'investment_providers.dart';
import 'views/futures_view.dart';
import 'widgets/closed_positions_section.dart';
import 'widgets/holding_category_footer.dart';
import 'widgets/holding_compact_list.dart';
import 'widgets/holding_trade_sheet.dart';
import 'widgets/investment_summary_header.dart';

/// 投资持仓与币安合约主视图（嵌入账本 → 投资 Tab）。
class InvestmentsTabView extends ConsumerWidget {
  const InvestmentsTabView({super.key});

  static const _stockFilters = <(String, String)>[
    ('all', '全部股票'),
    ('CN_STOCK', 'A股'),
    ('HK_STOCK', '港股'),
    ('US_STOCK', '美股'),
  ];

  Future<void> _refreshAll(BuildContext context, WidgetRef ref) async {
    final msg = await refreshInvestmentsAll(ref);
    if (msg != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final privacy =
        ref.watch(themeControllerProvider.select((s) => s.privacyMode));
    final investTab = ref.watch(ledgerInvestSubTabProvider);
    final stockFilter = ref.watch(stockMarketFilterProvider);
    final refreshing = ref.watch(investmentRefreshingProvider);
    final posAsync = ref.watch(positionsProvider);

    return posAsync.when(
      loading: () => ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: const [
          OpticalSkeletonView(
            preset: OpticalSkeletonPreset.heroAndList,
            caption: '正在加载持仓...',
          ),
        ],
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        child: OpticalErrorStateCard(
          message: formatFriendlyError(err, fallback: '加载持仓失败'),
          onRetry: () => ref.invalidate(positionsProvider),
        ),
      ),
      data: (resp) {
        // 按持仓品类拆分为活跃与已清仓两组（股票同步联动 A/港/美筛选），第 4 子页为币安合约。
        final stockItems = resp.items
            .where(
              (p) =>
                  !p.isClosed &&
                  p.holdingCategory == 'stock' &&
                  (stockFilter == 'all' || p.assetClass == stockFilter),
            )
            .toList(growable: false);
        final closedStockItems = resp.items
            .where(
              (p) =>
                  p.isClosed &&
                  p.holdingCategory == 'stock' &&
                  (stockFilter == 'all' || p.assetClass == stockFilter),
            )
            .toList(growable: false);
        final fundItems = resp.items
            .where((p) => !p.isClosed && p.holdingCategory == 'fund')
            .toList(growable: false);
        final closedFundItems = resp.items
            .where((p) => p.isClosed && p.holdingCategory == 'fund')
            .toList(growable: false);
        final cryptoItems = resp.items
            .where((p) => !p.isClosed && p.holdingCategory == 'crypto')
            .toList(growable: false);
        final closedCryptoItems = resp.items
            .where((p) => p.isClosed && p.holdingCategory == 'crypto')
            .toList(growable: false);
        final baseCcy = resp.summary.baseCurrency;
        final settledDate = resp.summary.latestSettledDate;

        return RefreshIndicator(
          onRefresh: () => _refreshAll(context, ref),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              if (resp.fromCache) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: theme.finance.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '当前展示离线缓存行情，下拉刷新获取最新估值。',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.finance.warning,
                    ),
                  ),
                ),
              ],
              InvestmentSummaryHeader(
                response: resp,
                privacyMode: privacy,
                refreshing: refreshing,
                onRefresh: () => _refreshAll(context, ref),
              ),
              const SizedBox(height: 12),
              TravelingGlassTabs(
                compact: true,
                labels: const ['股票', '基金', '虚拟货币', '合约'],
                selectedIndex: investTab,
                onSelected: (i) => navigateInShell(
                  ref,
                  branchIndex: 1,
                  ledgerPrimaryTab: 1,
                  ledgerInvestSubTab: i,
                ),
              ),
              const SizedBox(height: 10),
              OpticalAxisSwitcher(
                index: investTab,
                child: switch (investTab) {
                  0 => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _stockFilters.map((pair) {
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: OpticalFilterPill(
                                        label: pair.$2,
                                        selected: stockFilter == pair.$1,
                                        onTap: () => ref
                                            .read(
                                              stockMarketFilterProvider.notifier,
                                            )
                                            .state = pair.$1,
                                      ),
                                    );
                                  }).toList(growable: false),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            OpticalButton(
                              label: '建仓',
                              icon: LucideIcons.plus,
                              variant: OpticalButtonVariant.tonal,
                              size: OpticalButtonSize.xs,
                              pill: true,
                              onPressed: () => showHoldingTradeSheet(
                                context,
                                initialEventType: 'BUY',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        HoldingCompactList(
                          items: stockItems,
                          privacyMode: privacy,
                          latestSettledDate: settledDate,
                          emptyText: '当前市场暂无股票持仓',
                        ),
                        if (stockItems.isNotEmpty ||
                            closedStockItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          HoldingCategoryFooterCard(
                            title: stockFilter == 'all' ? '股票合计' : '当前筛选合计',
                            activeItems: stockItems,
                            closedItems: closedStockItems,
                            baseCurrency: baseCcy,
                            privacyMode: privacy,
                            latestSettledDate: settledDate,
                          ),
                        ],
                        if (closedStockItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          ClosedPositionsSection(
                            items: closedStockItems,
                            baseCurrency: baseCcy,
                            privacyMode: privacy,
                          ),
                        ],
                      ],
                    ),
                  1 => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: OpticalButton(
                            label: '新增基金',
                            icon: LucideIcons.plus,
                            variant: OpticalButtonVariant.tonal,
                            size: OpticalButtonSize.xs,
                            pill: true,
                            onPressed: () => showHoldingTradeSheet(
                              context,
                              initialEventType: 'BUY',
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        HoldingCompactList(
                          items: fundItems,
                          privacyMode: privacy,
                          latestSettledDate: settledDate,
                          emptyText: '当前暂无公募 / QDII 基金持仓',
                        ),
                        if (fundItems.isNotEmpty ||
                            closedFundItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          HoldingCategoryFooterCard(
                            title: '基金合计',
                            activeItems: fundItems,
                            closedItems: closedFundItems,
                            baseCurrency: baseCcy,
                            privacyMode: privacy,
                            latestSettledDate: settledDate,
                          ),
                        ],
                        if (closedFundItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          ClosedPositionsSection(
                            items: closedFundItems,
                            baseCurrency: baseCcy,
                            privacyMode: privacy,
                          ),
                        ],
                      ],
                    ),
                  2 => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: OpticalButton(
                            label: '录入现货',
                            icon: LucideIcons.plus,
                            variant: OpticalButtonVariant.tonal,
                            size: OpticalButtonSize.xs,
                            pill: true,
                            onPressed: () => showHoldingTradeSheet(
                              context,
                              initialEventType: 'BUY',
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        HoldingCompactList(
                          items: cryptoItems,
                          privacyMode: privacy,
                          latestSettledDate: settledDate,
                          emptyText: '当前暂无虚拟货币现货持仓',
                        ),
                        if (cryptoItems.isNotEmpty ||
                            closedCryptoItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          HoldingCategoryFooterCard(
                            title: '虚拟货币合计',
                            activeItems: cryptoItems,
                            closedItems: closedCryptoItems,
                            baseCurrency: baseCcy,
                            privacyMode: privacy,
                            latestSettledDate: settledDate,
                          ),
                        ],
                        if (closedCryptoItems.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          ClosedPositionsSection(
                            items: closedCryptoItems,
                            baseCurrency: baseCcy,
                            privacyMode: privacy,
                          ),
                        ],
                      ],
                    ),
                  _ => FuturesView(privacyMode: privacy),
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
