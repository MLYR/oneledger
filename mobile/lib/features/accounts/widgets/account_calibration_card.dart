import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../account_models.dart';

/// 账户详情页「校准记录」卡片，展示每次手动校准与自动对账修正历史。
class AccountCalibrationCard extends StatelessWidget {
  const AccountCalibrationCard({
    super.key,
    required this.calibrationsAsync,
    required this.currency,
    required this.privacyMode,
    required this.onCalibrate,
  });

  final AsyncValue<List<AccountCalibrationItem>> calibrationsAsync;
  final String currency;
  final bool privacyMode;
  final VoidCallback onCalibrate;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final items = calibrationsAsync.valueOrNull ?? const <AccountCalibrationItem>[];

    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '校准记录',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${items.length}',
                style: theme.monoStyle(fontSize: 11.5, color: dimInk),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(48, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onCalibrate,
                icon: const Icon(LucideIcons.scale, size: 13),
                label: const Text('去校准', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (calibrationsAsync.isLoading && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  '正在加载校准记录...',
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                '暂无余额校准记录。每次手动校准或自动对账修正都会留痕于此。',
                style: TextStyle(fontSize: 12, color: dimInk, height: 1.4),
              ),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: theme.divider),
              _CalibrationRow(
                item: items[i],
                currency: currency,
                privacyMode: privacyMode,
              ),
            ],
        ],
      ),
    );
  }
}

class _CalibrationRow extends StatelessWidget {
  const _CalibrationRow({
    required this.item,
    required this.currency,
    required this.privacyMode,
  });

  final AccountCalibrationItem item;
  final String currency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final isPos = item.delta > Decimal.zero;
    final deltaColor = isPos ? theme.finance.income : theme.text;
    final sourceColor =
        item.source == 'reconcile_fix' ? theme.finance.warning : theme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: sourceColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  item.sourceLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: sourceColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                formatLocalDateTimeShort(item.calibratedAt),
                style: theme.monoStyle(fontSize: 10.5, color: dimInk),
              ),
              const Spacer(),
              Text(
                MoneyUtils.formatCurrency(
                  item.delta,
                  currency: item.currency.isNotEmpty ? item.currency : currency,
                  showPlus: true,
                  privacyMode: privacyMode,
                ),
                style: theme.monoStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: deltaColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${MoneyUtils.formatCurrency(item.previousBalance, currency: currency, privacyMode: privacyMode)} → ${MoneyUtils.formatCurrency(item.newBalance, currency: currency, privacyMode: privacyMode)}',
            style: theme.monoStyle(fontSize: 11.5, color: theme.text),
          ),
          if (item.note != null && item.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.note!.trim(),
              style: TextStyle(fontSize: 11.5, color: dimInk),
            ),
          ],
        ],
      ),
    );
  }
}
