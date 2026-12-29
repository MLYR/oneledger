// 持仓详情走势卡片：支持在「价格走势与持仓均价」与真实历史「持仓市值曲线」间切换（全链路纯 Decimal）。
import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/line_curve_chart.dart';
import '../../shared/optical_state_widgets.dart';
import '../position_detail_models.dart';

/// 持仓历史市值序列结果。
class PositionMarketValueSeries {
  const PositionMarketValueSeries({
    required this.labels,
    required this.values,
  });

  final List<String> labels;
  final List<Decimal> values;
}

/// 按买卖加减仓流水逐日重放真实历史持有份额 × 当日收盘价 × 汇率（折算主币种）。
///
/// 跳过首笔建仓前的全 0 头部日期；无流水记录时回退使用当前持有份额。
PositionMarketValueSeries buildPositionMarketValueSeries(
  PositionDetailData detail,
) {
  final pos = detail.position;
  final prices = detail.priceSeries;
  if (prices.isEmpty) {
    return const PositionMarketValueSeries(labels: [], values: []);
  }
  final fx = pos.currentFxRate > Decimal.zero ? pos.currentFxRate : Decimal.one;
  final sortedTxs = List<InvestmentTxItem>.from(detail.transactions)
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

  String shortLabel(String tradeDate) =>
      tradeDate.length >= 10 ? tradeDate.substring(5) : tradeDate;

  if (sortedTxs.isEmpty) {
    return PositionMarketValueSeries(
      labels: prices.map((p) => shortLabel(p.tradeDate)).toList(growable: false),
      values: prices
          .map((p) => pos.quantity * p.closePrice * fx)
          .toList(growable: false),
    );
  }

  final labels = <String>[];
  final values = <Decimal>[];
  var qty = Decimal.zero;
  var txIdx = 0;
  var started = false;

  for (final pt in prices) {
    final dayKey = pt.tradeDate.length >= 10
        ? pt.tradeDate.substring(0, 10)
        : pt.tradeDate;
    while (txIdx < sortedTxs.length) {
      final txLocal = sortedTxs[txIdx].occurredAt.toLocal();
      final txDay =
          '${txLocal.year.toString().padLeft(4, '0')}-${txLocal.month.toString().padLeft(2, '0')}-${txLocal.day.toString().padLeft(2, '0')}';
      if (txDay.compareTo(dayKey) > 0) break;
      qty = _applyQtyEvent(qty, sortedTxs[txIdx]);
      txIdx++;
    }
    if (!started) {
      if (qty <= Decimal.zero) continue;
      started = true;
    }
    labels.add(shortLabel(pt.tradeDate));
    values.add(qty * pt.closePrice * fx);
  }

  if (labels.isEmpty) {
    // 若全部流水日期晚于历史收盘价序列，退回显示末点当前市值避免空白。
    return PositionMarketValueSeries(
      labels: [shortLabel(prices.last.tradeDate)],
      values: [pos.marketValueBase],
    );
  }
  return PositionMarketValueSeries(labels: labels, values: values);
}

Decimal _applyQtyEvent(Decimal currentQty, InvestmentTxItem tx) {
  switch (tx.eventType) {
    case 'INITIAL':
    case 'BUY':
    case 'DIVIDEND_REINVEST':
    case 'AIRDROP':
      return currentQty + tx.quantityDelta.abs();
    case 'SELL':
      final next = currentQty - tx.quantityDelta.abs();
      return next < Decimal.zero ? Decimal.zero : next;
    case 'SPLIT':
      return tx.quantityDelta > Decimal.zero
          ? currentQty * tx.quantityDelta
          : currentQty;
    case 'ADJUST':
      final next = currentQty + tx.quantityDelta;
      return next < Decimal.zero ? Decimal.zero : next;
    default:
      // DIVIDEND_CASH 等现金事件不影响持有份额。
      return currentQty;
  }
}

/// 持仓详情走势卡片：支持在「价格」与「市值」两条曲线间即时切换。
class PositionTrendChartCard extends StatefulWidget {
  const PositionTrendChartCard({
    super.key,
    required this.detail,
    required this.privacyMode,
  });

  final PositionDetailData detail;
  final bool privacyMode;

  @override
  State<PositionTrendChartCard> createState() => _PositionTrendChartCardState();
}

class _PositionTrendChartCardState extends State<PositionTrendChartCard> {
  // 0: 价格走势与持仓均价；1: 持仓市值走势（折算主币种）
  int _mode = 0;
  int? _selectedIdx;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final pos = widget.detail.position;
    final priceLabels = widget.detail.priceSeries
        .map(
          (p) => p.tradeDate.length >= 10
              ? p.tradeDate.substring(5)
              : p.tradeDate,
        )
        .toList(growable: false);
    final priceValues = widget.detail.priceSeries
        .map((p) => p.closePrice)
        .toList(growable: false);
    final mvSeries = _mode == 1
        ? buildPositionMarketValueSeries(widget.detail)
        : null;

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _mode == 0 ? '价格走势与持仓均价' : '持仓市值走势',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OpticalFilterPill(
                label: '价格',
                selected: _mode == 0,
                onTap: () => setState(() {
                  _mode = 0;
                  _selectedIdx = null;
                }),
              ),
              const SizedBox(width: 6),
              OpticalFilterPill(
                label: '市值',
                selected: _mode == 1,
                onTap: () => setState(() {
                  _mode = 1;
                  _selectedIdx = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OpticalFadeThrough(
            contentKey: ValueKey('pos_trend_mode_$_mode'),
            child: _mode == 0
                ? OpticalLineCurveChart(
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
                    selectedIndex: _selectedIdx,
                    privacyMode: widget.privacyMode,
                    onSelectIndex: (idx) => setState(() => _selectedIdx = idx),
                  )
                : OpticalLineCurveChart(
                    labels: mvSeries!.labels,
                    series: [
                      CurveSeries(
                        label: '持仓市值 (${pos.baseCurrency})',
                        color: theme.accent,
                        values: mvSeries.values,
                      ),
                    ],
                    refLine: pos.costBasisBase > Decimal.zero
                        ? CurveRefLine(
                            value: pos.costBasisBase,
                            label:
                                '成本 ${trimDecimalText(pos.costBasisBase, maxDecimals: 0)}',
                            color: theme.finance.warning,
                          )
                        : null,
                    selectedIndex: _selectedIdx,
                    privacyMode: widget.privacyMode,
                    onSelectIndex: (idx) => setState(() => _selectedIdx = idx),
                  ),
          ),
        ],
      ),
    );
  }
}
