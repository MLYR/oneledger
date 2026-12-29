// 移动端已清仓持仓默认折叠区：查历史战绩、进详情改错或一键再次买入。
import 'package:decimal/decimal.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../investment_models.dart';
import 'holding_trade_sheet.dart';

/// 持仓列表最下方的「已清仓 (N)」默认折叠区块。
class ClosedPositionsSection extends StatefulWidget {
  const ClosedPositionsSection({
    super.key,
    required this.items,
    required this.baseCurrency,
    required this.privacyMode,
  });

  final List<PositionItem> items;
  final String baseCurrency;
  final bool privacyMode;

  @override
  State<ClosedPositionsSection> createState() => _ClosedPositionsSectionState();
}

class _ClosedPositionsSectionState extends State<ClosedPositionsSection> {
  bool _expanded = false;

  Color _pnlColor(OpticalThemeData theme, Decimal value) {
    if (value == Decimal.zero) return theme.text;
    return value > Decimal.zero ? theme.finance.pnlUp : theme.finance.pnlDown;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    var totalPnl = Decimal.zero;
    for (final it in widget.items) {
      totalPnl += it.realizedPnlBase + it.dividendTotalBase;
    }

    return OpticalSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('closed_positions_toggle'),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(theme.cardCornerRadius),
              bottom: _expanded
                  ? Radius.zero
                  : Radius.circular(theme.cardCornerRadius),
            ),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
              child: Row(
                children: [
                  Icon(LucideIcons.history, size: 15, color: dimInk),
                  const SizedBox(width: 6),
                  Text(
                    '已清仓 (${widget.items.length})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '战绩 ',
                    style: TextStyle(fontSize: 11, color: dimInk),
                  ),
                  Text(
                    MoneyUtils.formatCurrency(
                      totalPnl,
                      currency: widget.baseCurrency,
                      showPlus: true,
                      privacyMode: widget.privacyMode,
                    ),
                    style: theme.monoStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _pnlColor(theme, totalPnl),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _expanded ? 0 : -0.25,
                    duration: OpticalMotion.resolveFeedback(context),
                    curve: OpticalMotion.standardCurve,
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: dimInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
          OpticalExpandable(
            expanded: _expanded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: theme.divider),
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, indent: 12, color: theme.divider),
                  _ClosedRow(
                    item: widget.items[i],
                    baseCurrency: widget.baseCurrency,
                    privacyMode: widget.privacyMode,
                    pnlColor: _pnlColor(
                      theme,
                      widget.items[i].realizedPnlBase +
                          widget.items[i].dividendTotalBase,
                    ),
                    onTap: () => context.push(
                      '/investments/position/${widget.items[i].positionId}',
                    ),
                    onRebuy: () => showHoldingTradeSheet(
                      context,
                      position: widget.items[i],
                      initialEventType: 'BUY',
                    ),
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

class _ClosedRow extends StatelessWidget {
  const _ClosedRow({
    required this.item,
    required this.baseCurrency,
    required this.privacyMode,
    required this.pnlColor,
    required this.onTap,
    required this.onRebuy,
  });

  final PositionItem item;
  final String baseCurrency;
  final bool privacyMode;
  final Color pnlColor;
  final VoidCallback onTap;
  final VoidCallback onRebuy;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final total = item.realizedPnlBase + item.dividendTotalBase;
    final subParts = <String>[
      item.symbol,
      if (item.closedAt != null) '清仓 ${item.closedAt}',
      if (item.roundCount > 1) '${item.roundCount}轮',
    ];

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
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
                    subParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: dimInk),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  MoneyUtils.formatCurrency(
                    total,
                    currency: baseCurrency,
                    showPlus: true,
                    privacyMode: privacyMode,
                  ),
                  style: theme.monoStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: pnlColor,
                  ),
                ),
                Text(
                  '已实现+分红',
                  style: TextStyle(fontSize: 9.5, color: dimInk),
                ),
              ],
            ),
            const SizedBox(width: 8),
            OpticalButton(
              label: '复买',
              variant: OpticalButtonVariant.tonal,
              size: OpticalButtonSize.xs,
              pill: true,
              onPressed: onRebuy,
            ),
          ],
        ),
      ),
    );
  }
}
