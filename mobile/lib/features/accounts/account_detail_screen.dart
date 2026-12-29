import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../investments/investment_providers.dart';
import '../ledger/ledger_models.dart';
import '../ledger/widgets/transaction_detail_sheet.dart';
import '../overview/overview_providers.dart';
import '../shared/cross_month_calendar.dart';
import '../shared/date_range_state.dart';
import '../shared/optical_state_widgets.dart';
import '../shared/stats_date_range_bar.dart';
import '../shell/shell_state.dart';
import 'account_models.dart';
import 'account_providers.dart';
import 'widgets/account_calibration_card.dart';
import 'widgets/account_detail_hero.dart';
import 'widgets/account_detail_parts.dart';
import 'widgets/account_form_sheet.dart';
import 'widgets/account_holdings_card.dart';
import 'widgets/account_transfer_sheet.dart';
import 'widgets/account_tx_list_card.dart';

/// 全屏账户详情二级页（左上角显示具体账户名 + 返回键）。
class AccountDetailScreen extends ConsumerStatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.accountId,
  });

  final String accountId;

  @override
  ConsumerState<AccountDetailScreen> createState() =>
      _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  DateTime? _selectedDate;
  bool _onlySelectedDay = false;
  AccountDailyHistoryData? _cachedHist;
  AccountTxPage? _cachedTxPage;

  Future<void> _reconcile(AccountSummaryItem acc) async {
    try {
      final repo = ref.read(accountRepositoryProvider);
      // 先只读对账；存在差额时弹出二次确认，确认后才执行 autoFix 修正余额。
      final res = await repo.reconcileAccount(acc.id);
      if (!mounted) return;
      if (res.isBalanced) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('账实一致，余额校验通过。')),
        );
        return;
      }
      final fix = await OpticalConfirmDialog.show(
        context,
        title: '发现余额差异',
        message:
            '当前记录 ${MoneyUtils.formatCurrency(res.recordedBalance, currency: acc.currency)}，流水重算 ${MoneyUtils.formatCurrency(res.computedBalance, currency: acc.currency)}（差额 ${MoneyUtils.formatCurrency(res.diff, currency: acc.currency, showPlus: true)}）。是否自动修正？',
        confirmLabel: '自动修正',
      );
      if (fix != 'confirmed' || !mounted) return;
      await repo.reconcileAccount(acc.id, autoFix: true);
      ref.invalidate(accountsSummaryProvider);
      ref.invalidate(accountCalibrationsProvider(acc.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已完成自动对账修正并写入校准记录。')),
        );
      }
    } on ApiException catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  void _openPositions(AccountSummaryItem acc) {
    final allPositions = ref.read(positionsProvider).valueOrNull?.items ?? const [];
    final targetSubTab = resolveAccountInvestSubTab(acc, allPositions);
    context.pop();
    navigateInShell(
      ref,
      branchIndex: 1,
      ledgerPrimaryTab: 1,
      ledgerInvestSubTab: targetSubTab,
    );
  }

  Future<void> _openTxDetail(AccountTxSummary item) async {
    final tx = LedgerTransaction(
      id: item.id, txType: item.txType, accountId: item.accountId,
      toAccountId: item.toAccountId, categoryId: item.categoryId,
      amount: item.amount.abs(), currency: item.currency,
      toAmount: item.toAmount, occurredAt: item.occurredAt.toLocal(),
      note: item.note, source: item.source, createdAt: item.occurredAt.toLocal(),
    );
    final changed = await TransactionDetailSheet.show(context, transaction: tx);
    if (changed == true && mounted) {
      ref.invalidate(accountsSummaryProvider);
      ref.invalidate(accountDailyHistoryProvider);
      ref.invalidate(accountDetailTxProvider);
      await refreshOverviewAll(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final privacy =
        ref.watch(themeControllerProvider.select((s) => s.privacyMode));
    final summaryAsync = ref.watch(accountsSummaryProvider);
    final range = ref.watch(accountDetailRangeProvider);
    final viewMode = ref.watch(accountDetailViewModeProvider);
    final today = DateRangeFilter.dateOnly(DateTime.now());
    final gridDates =
        CrossMonthCalendar.buildGridDates(range.calendarYear, range.calendarMonth);
    final gridFirst = gridDates.first;
    final gridLast = gridDates.last.isAfter(today) ? today : gridDates.last;
    // 日历视图直查当前 6×7 网格（≤42天）；曲线视图钳制 ≤366 天防后端 400。
    final clampedEnd = range.end.isAfter(today) ? today : range.end;
    final histEnd = viewMode == 0 ? gridLast : clampedEnd;
    final rawStart = viewMode == 0
        ? gridFirst
        : (histEnd.difference(range.start).inDays > 365
            ? DateTime(histEnd.year, histEnd.month, histEnd.day - 365)
            : range.start);
    final safeHistStart = rawStart.isAfter(histEnd) ? histEnd : rawStart;
    final historyAsync = ref.watch(accountDailyHistoryProvider((accountId: widget.accountId, start: safeHistStart, end: histEnd)));
    final txAsync = ref.watch(accountDetailTxProvider((accountId: widget.accountId, start: range.start, end: range.end)));
    final calibrationsAsync = ref.watch(accountCalibrationsProvider(widget.accountId));
    // 缓存上一份成功数据，切月重载时不卸载日历杜绝闪烁。
    if (historyAsync.valueOrNull != null) _cachedHist = historyAsync.valueOrNull;
    if (txAsync.valueOrNull != null) _cachedTxPage = txAsync.valueOrNull;
    final summary = summaryAsync.valueOrNull;
    final account = summary?.items.where((a) => a.id == widget.accountId).firstOrNull;
    if (account != null && account.showsHoldingsView) {
      // 轻度预热持仓缓存以供「去投资页」按实际持仓最大品类智能跳转。
      ref.watch(positionsProvider);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            child: Column(
              children: [
                OpticalPageBar(
                  title: account?.name ?? '账户详情',
                  subtitle: account != null
                      ? '${accountTypeLabel(account.accountType)} · ${account.currency}'
                      : null,
                  onBack: () => context.pop(),
                  trailing: account == null
                      ? null
                      : OpticalCircleButton(
                          icon: LucideIcons.slidersHorizontal,
                          tooltip: '编辑账户',
                          onPressed: () async {
                            final res = await showAccountFormSheet(
                              context,
                              editing: account,
                            );
                            if (res == 'deleted' && context.mounted) {
                              context.pop();
                            }
                          },
                        ),
                ),
                Expanded(
                  child: account == null
                      ? (summaryAsync.isLoading
                          ? ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                              children: const [
                                OpticalSkeletonView(
                                  preset: OpticalSkeletonPreset.detailPage,
                                  caption: '正在加载账户详情...',
                                ),
                              ],
                            )
                          : Padding(
                              padding: const EdgeInsets.all(16),
                              child: OpticalEmptyStateCard(
                                icon: LucideIcons.wallet,
                                title: '未找到该账户',
                                subtitle: '该账户可能已被归档或移除',
                              ),
                            ))
                      : _buildBody(
                          context: context,
                          theme: theme,
                          account: account,
                          allAccounts: summary?.items ?? const [],
                          baseCurrency: summary?.baseCurrency ?? 'CNY',
                          privacy: privacy,
                          range: range,
                          viewMode: viewMode,
                          historyAsync: historyAsync,
                          txAsync: txAsync,
                          calibrationsAsync: calibrationsAsync,
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required OpticalThemeData theme,
    required AccountSummaryItem account,
    required List<AccountSummaryItem> allAccounts,
    required String baseCurrency,
    required bool privacy,
    required DateRangeFilter range,
    required int viewMode,
    required AsyncValue<AccountDailyHistoryData> historyAsync,
    required AsyncValue<AccountTxPage> txAsync,
    required AsyncValue<List<AccountCalibrationItem>> calibrationsAsync,
  }) {
    final allTxs = (txAsync.valueOrNull ?? _cachedTxPage)?.items ??
        const <AccountTxSummary>[];
    final rangeTxs = allTxs.where((tx) {
      final d = tx.localDate;
      return !d.isBefore(range.start) && !d.isAfter(range.end);
    }).toList(growable: false);
    final displayedTxs = (_onlySelectedDay && _selectedDate != null)
        ? rangeTxs.where((tx) => tx.localDate == _selectedDate).toList()
        : rangeTxs;

    final histData = historyAsync.valueOrNull ?? _cachedHist;
    final series = histData?.points ?? const <AccountDailyPoint>[];
    // 区间入/出账汇总仍严格按用户选中的自然范围过滤，不受日历补齐的邻月网格影响。
    final rangePoints = series.where((p) {
      return !p.date.isBefore(range.start) && !p.date.isAfter(range.end);
    }).toList(growable: false);

    var inflow = Decimal.zero;
    var outflow = Decimal.zero;
    if (rangePoints.isNotEmpty) {
      for (final p in rangePoints) {
        inflow += p.inflow;
        outflow += p.outflow;
      }
    } else {
      for (final tx in rangeTxs) {
        if (tx.signedDelta > Decimal.zero) {
          inflow += tx.signedDelta;
        } else if (tx.signedDelta < Decimal.zero) {
          outflow += tx.signedDelta.abs();
        }
      }
    }

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(accountsSummaryProvider);
        ref.invalidate(accountDailyHistoryProvider);
        ref.invalidate(accountDetailTxProvider);
        ref.invalidate(accountCalibrationsProvider(account.id));
        if (account.showsHoldingsView) {
          ref.invalidate(positionsProvider);
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 28,
        ),
        children: [
          // 统一置顶时钟时间范围栏，切周/月/年/自定义或全部历史即时联动全页指标。
          StatsDateRangeBar(
            filter: range,
            onChanged: (next) {
              ref.read(accountDetailRangeProvider.notifier).state = next;
              setState(() {
                _selectedDate = null;
                _onlySelectedDay = false;
              });
            },
          ),
          const SizedBox(height: 10),
          AccountDetailHeroCard(
            account: account,
            baseCurrency: baseCurrency,
            inflow: inflow,
            outflow: outflow,
            privacyMode: privacy,
            onQuickEntry: () => ref
                .read(openQuickEntryCallbackProvider)
                ?.call(QuickEntryPrefill(txType: 'expense', accountId: account.id)),
            onTransferOrRepay: () => showAccountTransferSheet(
              context,
              accounts: allAccounts,
              fromAccount: account.isLiability ? null : account,
              toAccount: account.isLiability ? account : null,
              isRepayment: account.isLiability,
            ),
            onViewPositions: () => _openPositions(account),
            onReconcile: () => _reconcile(account),
          ),
          const SizedBox(height: 12),
          if (account.showsHoldingsView) ...[
            AccountHoldingsCard(
              account: account,
              baseCurrency: baseCurrency,
              privacyMode: privacy,
              onViewAllPositions: () => _openPositions(account),
            ),
            const SizedBox(height: 12),
          ],
          TravelingGlassTabs(
            compact: true,
            labels: const ['日历统计', '曲线统计'],
            selectedIndex: viewMode,
            onSelected: (i) =>
                ref.read(accountDetailViewModeProvider.notifier).state = i,
          ),
          const SizedBox(height: 10),
          AccountStatsCard(
            viewMode: viewMode,
            range: range,
            series: viewMode == 0 ? series : rangePoints,
            selectedDate: _selectedDate,
            isInvestment: account.showsHoldingsView,
            currency: account.currency,
            baseCurrency: baseCurrency,
            privacyMode: privacy,
            isLoading: historyAsync.isLoading || historyAsync.isRefreshing,
            onSelectDate: (date, isOtherMonth) {
              if (isOtherMonth) {
                ref.read(accountDetailRangeProvider.notifier).state = range.isAll
                    ? range.copyWith(calendarYear: date.year, calendarMonth: date.month)
                    : DateRangeFilter.forMonth(date.year, date.month);
              }
              setState(() {
                _selectedDate = date;
                _onlySelectedDay = true;
              });
            },
            onShiftMonth: (delta) {
              ref.read(accountDetailRangeProvider.notifier).state =
                  range.shiftMonth(delta);
              setState(() {
                _selectedDate = null;
                _onlySelectedDay = false;
              });
            },
          ),
          const SizedBox(height: 12),
          AccountCalibrationCard(
            calibrationsAsync: calibrationsAsync,
            currency: account.currency,
            privacyMode: privacy,
            onCalibrate: () => showAccountFormSheet(
              context,
              editing: account,
              focusCalibration: true,
            ),
          ),
          const SizedBox(height: 12),
          AccountTxListCard(
            displayedTxs: displayedTxs,
            txAsync: txAsync,
            hasCache: _cachedTxPage != null,
            privacyMode: privacy,
            selectedDate: _selectedDate,
            onlySelectedDay: _onlySelectedDay,
            onToggleOnlySelectedDay: () =>
                setState(() => _onlySelectedDay = !_onlySelectedDay),
            onTapTx: _openTxDetail,
          ),
        ],
      ),
    );
  }
}
