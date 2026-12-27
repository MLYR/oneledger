import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../accounts/account_models.dart';
import '../futures_models.dart';
import '../position_detail_models.dart';

/// 呼出合约仓位全维度详情抽屉。
Future<void> showFuturesPositionDetailSheet(
  BuildContext context, {
  required FuturesPositionItem pos,
  required String baseCurrency,
  required bool privacyMode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FuturesDetailSheet(
      pos: pos,
      baseCurrency: baseCurrency,
      privacyMode: privacyMode,
    ),
  );
}

class _FuturesDetailSheet extends StatelessWidget {
  const _FuturesDetailSheet({
    required this.pos,
    required this.baseCurrency,
    required this.privacyMode,
  });

  final FuturesPositionItem pos;
  final String baseCurrency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final sideColor = pos.isLong ? theme.finance.pnlUp : theme.finance.pnlDown;
    final pnlColor = pos.unrealizedPnlUsd > Decimal.zero
        ? theme.finance.pnlUp
        : (pos.unrealizedPnlUsd < Decimal.zero
            ? theme.finance.pnlDown
            : theme.text);

    String usd(Decimal v, {bool plus = false}) => MoneyUtils.formatCurrency(
          v,
          currency: 'USD',
          showPlus: plus,
          privacyMode: privacyMode,
        );

    String px(Decimal? v) => v == null
        ? '--'
        : (privacyMode ? '****' : trimDecimalText(v, maxDecimals: 6));

    final rows = <(String, String, Color?)>[
      ('账户 / 市场', '${pos.connectionLabel} · ${pos.marketType}', null),
      ('保证金模式 / 资产', '${pos.marginType.toUpperCase()} · ${pos.marginAsset}', null),
      ('持仓数量', privacyMode ? '****' : trimDecimalText(pos.positionAmt, maxDecimals: 6), null),
      ('名义价值', usd(pos.notionalUsd), null),
      ('开仓均价', px(pos.entryPrice), null),
      ('标记价格', px(pos.markPrice), null),
      ('盈亏平衡价', px(pos.breakEvenPrice), null),
      ('预估强平价', px(pos.liquidationPrice), theme.finance.warning),
      ('初始保证金', usd(pos.initialMarginUsd), null),
      ('维持保证金', usd(pos.maintMarginUsd), null),
      ('挂单占用保证金', usd(pos.openOrderInitialMarginUsd), null),
      (
        '委买 / 委卖名义',
        '${usd(pos.bidNotionalUsd)} / ${usd(pos.askNotionalUsd)}',
        null,
      ),
      (
        'ROE 收益率',
        pos.roePct != null
            ? MoneyUtils.formatPercent(pos.roePct!, privacyMode: privacyMode)
            : '--',
        pnlColor,
      ),
      ('未实现盈亏 (USD)', usd(pos.unrealizedPnlUsd, plus: true), pnlColor),
      (
        '未实现盈亏 ($baseCurrency)',
        MoneyUtils.formatCurrency(
          pos.unrealizedPnlBase,
          currency: baseCurrency,
          showPlus: true,
          privacyMode: privacyMode,
        ),
        pnlColor,
      ),
      ('仓位更新时间', formatLocalDateTimeShort(pos.positionUpdatedAt), null),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottom + 12),
      child: OpticalSurfaceCard(
        borderRadius: theme.cornerRadius + 4,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    pos.symbol,
                    style: theme.monoStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: sideColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '${pos.isLong ? '多' : '空'} ${pos.leverage}x',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: sideColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(LucideIcons.x, size: 19, color: theme.textDim),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) Divider(height: 1, color: theme.divider),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Text(
                        rows[i].$1,
                        style: TextStyle(fontSize: 12, color: theme.textDim),
                      ),
                      const Spacer(),
                      Text(
                        rows[i].$2,
                        style: theme.monoStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: rows[i].$3 ?? theme.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
