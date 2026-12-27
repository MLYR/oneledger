import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../accounts/account_models.dart';
import '../investment_providers.dart';

/// 合约成交历史列表。
class FuturesTradesList extends ConsumerWidget {
  const FuturesTradesList({super.key, required this.privacyMode});

  final bool privacyMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final async = ref.watch(futuresTradesProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text('加载成交失败', style: TextStyle(color: theme.textDim)),
      data: (page) {
        if (page.items.isEmpty) {
          return OpticalSurfaceCard(
            child: Center(
              child: Text('暂无成交历史', style: TextStyle(color: theme.textDim)),
            ),
          );
        }
        return OpticalSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '已实现 ${MoneyUtils.formatCurrency(page.totalRealizedUsd, currency: 'USD', showPlus: true, privacyMode: privacyMode)} · 手续费 ${MoneyUtils.formatCurrency(page.totalCommissionUsd, currency: 'USD', privacyMode: privacyMode)}',
                  style: theme.monoStyle(fontSize: 11, color: theme.textDim),
                ),
              ),
              for (final t in page.items) ...[
                Divider(height: 1, color: theme.divider),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${t.symbol} · ${t.side} · ${formatLocalDateTimeShort(t.tradedAt)}',
                          style: theme.monoStyle(fontSize: 11.5),
                        ),
                      ),
                      Text(
                        MoneyUtils.formatCurrency(
                          t.realizedPnlUsd,
                          currency: 'USD',
                          showPlus: true,
                          privacyMode: privacyMode,
                        ),
                        style: theme.monoStyle(
                          fontSize: 12,
                          color: t.realizedPnlUsd >= Decimal.zero
                              ? theme.finance.pnlUp
                              : theme.finance.pnlDown,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// 合约资金费率与盈亏流水列表。
class FuturesIncomesList extends ConsumerWidget {
  const FuturesIncomesList({super.key, required this.privacyMode});

  final bool privacyMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final async = ref.watch(futuresIncomesProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text('加载流水失败', style: TextStyle(color: theme.textDim)),
      data: (page) {
        if (page.items.isEmpty) {
          return OpticalSurfaceCard(
            child: Center(
              child: Text(
                '暂无资金费率 / 盈亏流水',
                style: TextStyle(color: theme.textDim),
              ),
            ),
          );
        }
        return OpticalSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '资费 ${MoneyUtils.formatCurrency(page.fundingFeeUsd, currency: 'USD', showPlus: true, privacyMode: privacyMode)} · 净盈亏 ${MoneyUtils.formatCurrency(page.netPnlUsd, currency: 'USD', showPlus: true, privacyMode: privacyMode)}',
                  style: theme.monoStyle(fontSize: 11, color: theme.textDim),
                ),
              ),
              for (final item in page.items) ...[
                Divider(height: 1, color: theme.divider),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.symbol.isEmpty ? 'ACCOUNT' : item.symbol} · ${item.incomeType} · ${formatLocalDateTimeShort(item.occurredAt)}',
                          style: theme.monoStyle(fontSize: 11.5),
                        ),
                      ),
                      Text(
                        MoneyUtils.formatCurrency(
                          item.incomeUsd,
                          currency: 'USD',
                          showPlus: true,
                          privacyMode: privacyMode,
                        ),
                        style: theme.monoStyle(
                          fontSize: 12,
                          color: item.incomeUsd >= Decimal.zero
                              ? theme.finance.pnlUp
                              : theme.finance.pnlDown,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
