import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../accounts/account_providers.dart';
import '../shared/line_curve_chart.dart';
import '../shared/optical_state_widgets.dart';
import 'investment_models.dart';
import 'investment_providers.dart';
import 'position_detail_models.dart';
import 'widgets/holding_trade_sheet.dart';
import 'widgets/position_detail_panels.dart';
import 'widgets/position_detail_sections.dart';
import 'widgets/qdii_config_sheet.dart';

/// 全屏持仓全景详情二级页（左上角显示具体标的名称 + 返回键）。
class PositionDetailScreen extends ConsumerStatefulWidget {
  const PositionDetailScreen({
    super.key,
    required this.positionId,
  });

  final String positionId;

  @override
  ConsumerState<PositionDetailScreen> createState() =>
      _PositionDetailScreenState();
}

class _PositionDetailScreenState extends ConsumerState<PositionDetailScreen> {
  int? _calYear;
  int? _calMonth;
  DateTime? _selectedDate;
  int? _selectedPriceIdx;

  void _ensureCalendarMonth(PositionDetailData detail) {
    if (_calYear != null && _calMonth != null) return;
    if (detail.dailyPnlSeries.isNotEmpty) {
      final parsed = DateTime.tryParse(detail.dailyPnlSeries.last.date);
      if (parsed != null) {
        _calYear = parsed.year;
        _calMonth = parsed.month;
        return;
      }
    }
    final now = DateTime.now();
    _calYear = now.year;
    _calMonth = now.month;
  }

  Future<void> _deletePosition(PositionItem pos) async {
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '删除持仓',
      message: '确认删除「${pos.name}」及全部关联买卖流水？此操作不可撤销。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (confirmed != 'confirmed' || !mounted) return;
    try {
      await ref
          .read(investmentRepositoryProvider)
          .deletePosition(pos.positionId);
      ref.invalidate(positionsProvider);
      ref.invalidate(accountsSummaryProvider);
      if (mounted) context.pop();
    } on ApiException catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  Future<void> _deleteTx(InvestmentTxItem tx) async {
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '删除流水',
      message: '确认删除 ${investmentEventLabel(tx.eventType)} 流水并重算持仓成本？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (confirmed != 'confirmed' || !mounted) return;
    try {
      await ref.read(investmentRepositoryProvider).deleteInvestmentTx(tx.id);
      ref.invalidate(positionDetailProvider(widget.positionId));
      ref.invalidate(positionsProvider);
      ref.invalidate(accountsSummaryProvider);
    } on ApiException catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final privacy =
        ref.watch(themeControllerProvider.select((s) => s.privacyMode));
    final detailAsync = ref.watch(positionDetailProvider(widget.positionId));
    final pos = detailAsync.valueOrNull?.position;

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
                  title: pos?.name ?? '持仓详情',
                  subtitle: pos != null
                      ? '${pos.symbol} · ${pos.accountName} · ${pos.currency}'
                      : null,
                  onBack: () => context.pop(),
                  trailing: pos == null
                      ? null
                      : OpticalCircleButton(
                          icon: LucideIcons.trash2,
                          tooltip: '删除持仓',
                          onPressed: () => _deletePosition(pos),
                        ),
                ),
                Expanded(
                  child: detailAsync.when(
                    loading: () => ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                      children: const [
                        OpticalSkeletonView(
                          preset: OpticalSkeletonPreset.detailPage,
                          caption: '正在加载持仓详情...',
                        ),
                      ],
                    ),
                    error: (err, _) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: OpticalErrorStateCard(
                        message: formatFriendlyError(err, fallback: '加载持仓详情失败'),
                        onRetry: () => ref.invalidate(
                          positionDetailProvider(widget.positionId),
                        ),
                      ),
                    ),
                    data: (d) => _buildBody(context, theme, d, privacy),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    OpticalThemeData theme,
    PositionDetailData d,
    bool privacy,
  ) {
    _ensureCalendarMonth(d);
    final pos = d.position;
    final priceLabels = d.priceSeries
        .map(
          (p) => p.tradeDate.length >= 10
              ? p.tradeDate.substring(5)
              : p.tradeDate,
        )
        .toList(growable: false);
    final priceValues =
        d.priceSeries.map((p) => p.closePrice).toList(growable: false);

    return RefreshIndicator(
      onRefresh: () async {
        await ref
            .read(investmentRepositoryProvider)
            .fetchPositionDetail(widget.positionId, forceRefresh: true)
            .catchError((_) => d);
        ref.invalidate(positionDetailProvider(widget.positionId));
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 28,
        ),
        children: [
          PositionActionBar(
            isQdii: pos.assetClass == 'CN_QDII',
            onBuy: () => showHoldingTradeSheet(
              context,
              position: pos,
              initialEventType: 'BUY',
            ),
            onSell: () => showHoldingTradeSheet(
              context,
              position: pos,
              initialEventType: 'SELL',
            ),
            onDividend: () => showHoldingTradeSheet(
              context,
              position: pos,
              initialEventType: 'DIVIDEND_CASH',
            ),
            onMoveAccount: () async {
              final newId = await showMovePositionAccountSheet(
                context,
                position: pos,
              );
              if (newId != null &&
                  newId != widget.positionId &&
                  context.mounted) {
                context.pushReplacement('/investments/position/$newId');
              }
            },
            onConfigureQdii: () => showQdiiConfigSheet(
              context,
              assetId: pos.assetId,
              assetName: pos.name,
            ),
          ),
          const SizedBox(height: 10),
          PositionHeroMetricsCard(detail: d, privacyMode: privacy),
          const SizedBox(height: 12),
          OpticalSurfaceCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '价格走势与持仓均价',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 8),
                OpticalLineCurveChart(
                  labels: priceLabels,
                  series: [
                    CurveSeries(
                      label: '收盘/现价 (${pos.currency})',
                      color: theme.primary,
                      values: priceValues,
                    ),
                  ],
                  refLine: pos.avgCost > Decimal.zero
                      ? CurveRefLine(
                          value: pos.avgCost,
                          label:
                              '均价 ${trimDecimalText(pos.avgCost, maxDecimals: 3)}',
                          color: theme.finance.warning,
                        )
                      : null,
                  selectedIndex: _selectedPriceIdx,
                  privacyMode: privacy,
                  onSelectIndex: (idx) =>
                      setState(() => _selectedPriceIdx = idx),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          PositionCalendarCard(
            year: _calYear!,
            month: _calMonth!,
            detail: d,
            selectedDate: _selectedDate,
            privacyMode: privacy,
            onSelectDate: (date, isOtherMonth) {
              setState(() {
                if (isOtherMonth) {
                  _calYear = date.year;
                  _calMonth = date.month;
                }
                _selectedDate = date;
              });
            },
            onShiftMonth: (delta) {
              final next = DateTime(_calYear!, _calMonth! + delta, 1);
              setState(() {
                _calYear = next.year;
                _calMonth = next.month;
              });
            },
          ),
          const SizedBox(height: 12),
          OpticalSurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '交易流水 (${d.transactions.length})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
                if (d.transactions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        '暂无交易流水',
                        style: TextStyle(color: theme.textDim),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < d.transactions.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: theme.divider),
                    PositionTxRow(
                      tx: d.transactions[i],
                      privacyMode: privacy,
                      onEdit: () => showHoldingTradeSheet(
                        context,
                        position: pos,
                        editingTx: d.transactions[i],
                      ),
                      onDelete: () => _deleteTx(d.transactions[i]),
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
