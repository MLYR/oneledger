// 账户详情页持仓精简摘要卡与智能跳转解析器（仅显示持仓数量/市值摘要，明细引导至投资页）。
import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../investments/investment_models.dart';
import '../../shell/shell_state.dart';
import '../account_models.dart';

/// 根据账户名下活跃持仓市值最大的品类解析应跳转的投资子页索引。
///
/// 返回值：0 股票 / 1 基金 / 2 虚拟货币 / 3 合约。
int resolveAccountInvestSubTab(
  AccountSummaryItem account,
  List<PositionItem> allPositions,
) {
  final active = allPositions
      .where(
        (p) => !p.isClosed && p.accountId == account.id && p.quantity > Decimal.zero,
      )
      .toList(growable: false);
  if (active.isNotEmpty) {
    final mvByTab = <int, Decimal>{};
    for (final pos in active) {
      final tab = investSubTabForAssetClass(pos.assetClass);
      mvByTab[tab] = (mvByTab[tab] ?? Decimal.zero) + pos.marketValueBase;
    }
    var bestTab = 0;
    var bestMv = Decimal.fromInt(-1);
    for (final entry in mvByTab.entries) {
      if (entry.value > bestMv) {
        bestMv = entry.value;
        bestTab = entry.key;
      }
    }
    return bestTab;
  }
  if (account.isExchange) {
    // 交易所账户无现货但含合约权益时直达合约子页，否则落虚拟货币。
    return account.investMarketValueBase > Decimal.zero ? 3 : 2;
  }
  return 0;
}

/// 账户详情页精简持仓摘要卡（不展开逐支持仓明细，引导点击跳转至投资页）。
class AccountHoldingsCard extends StatelessWidget {
  const AccountHoldingsCard({
    super.key,
    required this.account,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onViewAllPositions,
  });

  final AccountSummaryItem account;
  final String baseCurrency;
  final bool privacyMode;
  final VoidCallback onViewAllPositions;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final mvText = MoneyUtils.formatCurrency(
      account.investMarketValueBase,
      currency: baseCurrency,
      privacyMode: privacyMode,
    );
    final hasPositions = account.positionCount > 0;
    final hasFuturesOnly =
        !hasPositions && account.investMarketValueBase > Decimal.zero;

    final title = hasPositions
        ? '名下有 ${account.positionCount} 个持仓'
        : (hasFuturesOnly ? '含合约账户权益' : '当前暂无持仓');
    final subtitle = hasPositions
        ? '持仓市值 $mvText · 前往投资页查看明细'
        : (hasFuturesOnly
            ? '合约净权益 $mvText · 前往合约页查看'
            : '前往投资页录入买卖记录');
    final actionLabel = hasFuturesOnly ? '去合约页' : '去投资页';

    return OpticalSurfaceCard(
      onTap: onViewAllPositions,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: theme.primaryContainer.withValues(
                alpha: theme.isDark ? 0.55 : 0.72,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              LucideIcons.chartCandlestick,
              size: 17,
              color: theme.primaryOnContainer,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                    if ((hasPositions || hasFuturesOnly) &&
                        account.hasEstimated)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: theme.finance.warning.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '估',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: theme.finance.warning,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.monoStyle(fontSize: 11.5, color: dimInk),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.primaryOnRaised,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                LucideIcons.chevronRight,
                size: 15,
                color: theme.primaryOnRaised,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
