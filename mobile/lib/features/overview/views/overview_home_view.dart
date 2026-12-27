import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../../ui/theme/theme_controller.dart';
import '../../shared/optical_state_widgets.dart';
import '../../shell/shell_state.dart';
import '../overview_models.dart';
import '../overview_providers.dart';
import '../widgets/overview_cards.dart';
import '../widgets/overview_home_extra.dart';
import '../widgets/overview_home_hero.dart';
import '../widgets/overview_home_sections.dart';

/// 总览 · 首页视图。
class OverviewHomeView extends ConsumerWidget {
  const OverviewHomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(overviewTodayProvider);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final refreshing = ref.watch(overviewRefreshingProvider);

    return asyncData.when(
      loading: () => const OpticalSkeletonView(
        preset: OpticalSkeletonPreset.homeOverview,
        caption: '正在加载首页总览...',
      ),
      error: (err, _) => OpticalErrorStateCard(
        message: formatFriendlyError(err),
        onRetry: () => ref.read(overviewTodayProvider.notifier).refresh(),
      ),
      data: (data) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeHeroNetWorthCard(
            data: data,
            privacyMode: privacy,
            refreshing: refreshing,
            onRefresh: () => refreshOverviewAll(ref, forceRefresh: true),
            onOpenCurve: () {
              ref.read(assetViewModeProvider.notifier).state = 1;
              ref.read(overviewSubTabProvider.notifier).state = 1;
            },
          ),
          const SizedBox(height: 12),
          _MonthPulseDualCards(
            pulse: data.monthPulse,
            baseCurrency: data.baseCurrency,
            overBudgetCount: data.overBudgetCount,
            privacyMode: privacy,
            onTapExpense: () =>
                ref.read(overviewSubTabProvider.notifier).state = 3,
            onTapBudget: () {
              ref.read(ledgerPrimaryTabProvider.notifier).state = 0;
              ref.read(ledgerBookSubTabProvider.notifier).state = 1;
              ref.read(shellGoBranchCallbackProvider)?.call(1);
            },
          ),
          const SizedBox(height: 12),
          HomeAllocationCard(
            items: data.allocation,
            baseCurrency: data.baseCurrency,
            privacyMode: privacy,
            onTapCategory: (cat) => _jumpToAllocation(ref, cat),
          ),
          if (data.allocation.isNotEmpty) const SizedBox(height: 12),
          HomeRecentTxCard(
            items: data.recentTransactions,
            privacyMode: privacy,
            onSeeAll: () {
              ref.read(ledgerPrimaryTabProvider.notifier).state = 0;
              ref.read(ledgerBookSubTabProvider.notifier).state = 0;
              ref.read(shellGoBranchCallbackProvider)?.call(1);
            },
          ),
          const SizedBox(height: 12),
          HomeTopMoversCard(
            items: data.topMovers,
            baseCurrency: data.baseCurrency,
            privacyMode: privacy,
            onTapMover: (mover) => _jumpToAllocation(ref, mover.assetClass),
          ),
          if (data.topMovers.isNotEmpty) const SizedBox(height: 12),
          HomeUpcomingRecurringCard(
            items: data.upcomingRecurring,
            privacyMode: privacy,
            onTapItem: (item) {
              ref.read(openQuickEntryCallbackProvider)?.call(
                    QuickEntryPrefill(
                      txType: item.txType,
                      amount: item.amount,
                      note: item.name,
                      occurredAt: item.nextRunAt.toLocal(),
                    ),
                  );
            },
          ),
        ],
      ),
    );
  }

  /// 资产分布与涨跌榜统一跳路由：现金跳账户 Tab，其余跳「投资」对应子页。
  void _jumpToAllocation(WidgetRef ref, String assetClass) {
    final upper = assetClass.toUpperCase();
    if (upper == 'CASH') {
      ref.read(shellGoBranchCallbackProvider)?.call(2);
      return;
    }
    final investSub = switch (upper) {
      'CN_FUND' || 'CN_QDII' => 1,
      'CRYPTO' => 2,
      'CRYPTO_FUTURES' => 3,
      _ => 0,
    };
    ref.read(ledgerPrimaryTabProvider.notifier).state = 1;
    ref.read(ledgerInvestSubTabProvider.notifier).state = investSub;
    ref.read(shellGoBranchCallbackProvider)?.call(1);
  }
}

class _MonthPulseDualCards extends StatelessWidget {
  const _MonthPulseDualCards({
    required this.pulse,
    required this.baseCurrency,
    required this.overBudgetCount,
    required this.privacyMode,
    required this.onTapExpense,
    required this.onTapBudget,
  });

  final MonthPulseSummary? pulse;
  final String baseCurrency;
  final int overBudgetCount;
  final bool privacyMode;
  final VoidCallback onTapExpense;
  final VoidCallback onTapBudget;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final exp = pulse?.monthExpense ?? Decimal.zero;
    final inc = pulse?.monthIncome ?? Decimal.zero;
    final budgetLimit = pulse?.monthBudgetLimit;
    final budgetUsed = pulse?.monthBudgetUsed ?? Decimal.zero;
    final ratio = pulse?.monthBudgetRatio;
    // 进度条占比先经 Decimal 四舍五入为整数百分比并钳制 0..100，避免 double 误差。
    final progressInt = ratio != null
        ? MoneyUtils.roundHalfUp(ratio * Decimal.fromInt(100), 0)
            .toBigInt()
            .toInt()
            .clamp(0, 100)
        : 0;
    final isOver = ratio != null && ratio > Decimal.one;
    final barColor = isOver
        ? theme.finance.danger
        : (progressInt >= 80 ? theme.finance.warning : theme.primary);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: OpticalSurfaceCard(
              onTap: onTapExpense,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('本月收支', style: TextStyle(fontSize: 12, color: dimInk)),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '支 ${MoneyUtils.formatCurrency(exp, currency: baseCurrency, privacyMode: privacyMode)}',
                      maxLines: 1,
                      style: theme.monoStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '收 ${MoneyUtils.formatCurrency(inc, currency: baseCurrency, privacyMode: privacyMode)}',
                      maxLines: 1,
                      style: theme.monoStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.finance.income,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OpticalSurfaceCard(
              onTap: onTapBudget,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '月度预算',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: dimInk),
                        ),
                      ),
                      if (overBudgetCount > 0) ...[
                        const SizedBox(width: 4),
                        OverviewBadge(
                          label: '超$overBudgetCount',
                          color: theme.finance.warning,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      budgetLimit == null
                          ? '未设总预算'
                          : '${MoneyUtils.formatCurrency(budgetUsed, currency: baseCurrency, fractionDigits: 0, privacyMode: privacyMode)} / ${MoneyUtils.formatCurrency(budgetLimit, currency: baseCurrency, fractionDigits: 0, privacyMode: privacyMode)}',
                      maxLines: 1,
                      style: theme.monoStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isOver ? theme.finance.danger : theme.text,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 5,
                      child: Row(
                        children: [
                          if (progressInt > 0)
                            Expanded(
                              flex: progressInt,
                              child: ColoredBox(color: barColor),
                            ),
                          if (progressInt < 100)
                            Expanded(
                              flex: 100 - progressInt,
                              child: ColoredBox(
                                color: theme.divider.withValues(alpha: 0.45),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
