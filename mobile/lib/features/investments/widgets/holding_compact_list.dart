import 'package:decimal/decimal.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/optical_state_widgets.dart';
import '../investment_models.dart';

// 表头与数据行共用列宽权重与间距：收窄左对齐「总市值」缩小空隙，加宽「持有」并固定 6dp 列间距。
const List<int> _colFlex = <int>[17, 19, 19, 24, 21];
const double _colGap = 6.0;

/// 紧凑统一 5 列持仓列表（单张容器 + 共享表头 + 横线分隔，零独立方块卡片）。
class HoldingCompactList extends StatelessWidget {
  const HoldingCompactList({
    super.key,
    required this.items,
    required this.privacyMode,
    this.latestSettledDate,
    this.emptyText = '当前分组暂无持仓',
  });

  final List<PositionItem> items;
  final bool privacyMode;
  final String? latestSettledDate;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final colHeaders = <String>[
      '总市值', settledMetricLabel(latestSettledDate, short: true), '今日', '持有', '累计',
    ];
    if (items.isEmpty) {
      return OpticalEmptyStateCard(
        icon: LucideIcons.chartCandlestick,
        title: emptyText,
        subtitle: '点击右上角按钮录入持仓或从交易所同步',
      );
    }

    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
            child: Row(
              children: [
                for (var i = 0; i < colHeaders.length; i++) ...[
                  if (i > 0) const SizedBox(width: _colGap),
                  Expanded(
                    flex: _colFlex[i],
                    child: Text(
                      colHeaders[i],
                      textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: dimInk,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            Divider(height: 1, color: theme.divider),
            _CompactHoldingRow(
              item: items[i],
              privacyMode: privacyMode,
              latestSettledDate: latestSettledDate,
              onTap: () =>
                  context.push('/investments/position/${items[i].positionId}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactHoldingRow extends StatelessWidget {
  const _CompactHoldingRow({
    required this.item,
    required this.privacyMode,
    this.latestSettledDate,
    required this.onTap,
  });

  final PositionItem item;
  final bool privacyMode;
  final String? latestSettledDate;
  final VoidCallback onTap;

  Color _pnlColor(OpticalThemeData theme, Decimal? value) {
    if (value == null || value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  String _compactSigned(Decimal value) {
    if (privacyMode) return '****';
    final abs = value.abs();
    final sign = value > Decimal.zero ? '+' : (value < Decimal.zero ? '−' : '');
    if (abs >= Decimal.fromInt(100000)) {
      return '$sign${MoneyUtils.safeDivide(abs, Decimal.fromInt(10000), scale: 1).toStringAsFixed(1)}w';
    }
    return MoneyUtils.formatAmount(
      value,
      fractionDigits: abs >= Decimal.fromInt(1000) ? 0 : 2,
      showPlus: true,
    );
  }

  String _compactMv(Decimal value) {
    if (privacyMode) return '****';
    if (value >= Decimal.fromInt(1000000)) {
      return '${MoneyUtils.safeDivide(value, Decimal.fromInt(10000), scale: 1).toStringAsFixed(1)}w';
    }
    return MoneyUtils.formatAmount(
      value,
      fractionDigits: value >= Decimal.fromInt(1000) ? 0 : 2,
    );
  }

  String _pctText(Decimal? pct) {
    if (pct == null) return '--';
    return MoneyUtils.formatPercent(
      pct,
      fractionDigits: 2,
      privacyMode: privacyMode,
    );
  }

  String _quantityText() {
    if (privacyMode) return '****';
    final qty = item.quantity;
    final digits = item.holdingCategory == 'stock'
        ? (qty == qty.truncate() ? 0 : 2)
        : (item.holdingCategory == 'fund' ? 2 : 4);
    final formatted = MoneyUtils.formatAmount(qty, fractionDigits: digits);
    final trimmed = formatted.contains('.')
        ? formatted.replaceFirst(RegExp(r'\.?0+$'), '')
        : formatted;
    return '$trimmed${item.quantityUnitLabel}';
  }

  String _avgCostText() {
    if (privacyMode) return '****';
    final digits = item.avgCost < Decimal.fromInt(10) ? 3 : 2;
    return MoneyUtils.formatAmount(
      item.avgCost,
      fractionDigits: digits,
      withCommas: false,
    );
  }

  String _priceText() {
    if (privacyMode) return '****';
    final digits = item.latestPrice < Decimal.fromInt(10) ? 3 : 2;
    return MoneyUtils.formatAmount(
      item.latestPrice,
      fractionDigits: digits,
      withCommas: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final isPending = item.liveStatus == 'pending_nav';
    final isClosedNoLive =
        item.liveStatus == 'closed' && item.livePnlBase == null;
    final todayMain = isPending
        ? '待公布'
        : isClosedNoLive
            ? closedNoLiveLabel(item: item, latestSettledDate: latestSettledDate)
            : (item.livePnlBase != null
                ? _compactSigned(item.livePnlBase!)
                : '--');
    final todaySub = isPending
        ? 'T+1'
        : isClosedNoLive
            ? '--'
            : _pctText(item.liveChangePct);
    final todayColor = isPending
        ? theme.finance.warning
        : isClosedNoLive
            ? theme.textDim
            : _pnlColor(theme, item.livePnlBase);

    final isFund = item.holdingCategory == 'fund';
    final nameWidget = Text(
      item.name,
      maxLines: isFund ? 2 : null,
      overflow: isFund ? TextOverflow.ellipsis : null,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: theme.text,
        height: 1.25,
      ),
    );
    final metaWidgets = <Widget>[
      _SmallBadge(label: item.categoryBadge, color: theme.primaryOnRaised),
      Text(
        item.symbol,
        style: theme.monoStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: theme.textDim),
      ),
      if (item.roundCount > 1)
        _SmallBadge(label: '第${item.roundCount}轮', color: theme.accent),
      if (item.isEstimated)
        _SmallBadge(label: '估', color: theme.finance.warning),
    ];

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: isFund
                      ? nameWidget
                      : Wrap(
                          spacing: 5,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [nameWidget, ...metaWidgets],
                        ),
                ),
                const SizedBox(width: 4),
                Icon(LucideIcons.chevronRight, size: 15, color: theme.textDim),
              ],
            ),
            if (isFund) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 5,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: metaWidgets,
              ),
            ],
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  flex: _colFlex[0],
                  child: _MetricCell(
                    main: _compactMv(item.marketValueBase),
                    sub: _priceText(),
                    mainColor: theme.text,
                    align: CrossAxisAlignment.start,
                  ),
                ),
                const SizedBox(width: _colGap),
                Expanded(
                  flex: _colFlex[1],
                  child: _MetricCell(
                    main: item.yesterdayPnlBase != null
                        ? _compactSigned(item.yesterdayPnlBase!)
                        : '--',
                    sub: _pctText(item.yesterdayChangePct),
                    mainColor: _pnlColor(theme, item.yesterdayPnlBase),
                  ),
                ),
                const SizedBox(width: _colGap),
                Expanded(
                  flex: _colFlex[2],
                  child: _MetricCell(
                    main: todayMain,
                    sub: todaySub,
                    mainColor: todayColor,
                  ),
                ),
                const SizedBox(width: _colGap),
                Expanded(
                  flex: _colFlex[3],
                  child: _MetricCell(
                    main: _quantityText(),
                    sub: _avgCostText(),
                    mainColor: theme.text,
                  ),
                ),
                const SizedBox(width: _colGap),
                Expanded(
                  flex: _colFlex[4],
                  child: _MetricCell(
                    main: _compactSigned(item.cumulativePnlBase),
                    sub: _pctText(item.cumulativePnlPct),
                    mainColor: _pnlColor(theme, item.cumulativePnlBase),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.main,
    required this.sub,
    required this.mainColor,
    this.align = CrossAxisAlignment.end,
  });

  final String main;
  final String sub;
  final Color mainColor;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final textAlign = align == CrossAxisAlignment.start
        ? Alignment.centerLeft
        : Alignment.centerRight;
    return Column(
      crossAxisAlignment: align,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: textAlign,
          child: Text(
            main,
            maxLines: 1,
            style: theme.monoStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: mainColor,
            ),
          ),
        ),
        const SizedBox(height: 1.5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: textAlign,
          child: Text(
            sub,
            maxLines: 1,
            style: theme.monoStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: dimInk,
            ),
          ),
        ),
      ],
    );
  }
}

class _SmallBadge extends StatelessWidget {
  const _SmallBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color,
          height: 1.2,
        ),
      ),
    );
  }
}
