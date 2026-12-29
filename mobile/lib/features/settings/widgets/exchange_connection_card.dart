import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../settings_models.dart';

/// 单条币安只读连接卡片。
class ExchangeConnectionCard extends StatelessWidget {
  const ExchangeConnectionCard({
    super.key,
    required this.conn,
    required this.busy,
    required this.onTest,
    required this.onSync,
    required this.onEdit,
    required this.onDelete,
  });

  final ExchangeConnectionData conn;
  final bool busy;
  final VoidCallback onTest;
  final VoidCallback onSync;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final (statusText, statusColor) = switch (conn.lastSyncStatus) {
      'ok' => ('已同步', theme.finance.success),
      'partial' => ('部分成功', theme.finance.warning),
      'error' => ('同步失败', theme.finance.danger),
      _ => ('未同步', theme.textDim),
    };
    final scopes = <String>[
      if (conn.syncSpot) '现货',
      if (conn.syncEarn) '理财',
      if (conn.syncFunding) '资金',
      if (conn.syncFuturesUm) 'UM',
      if (conn.syncFuturesCm) 'CM',
    ];

    return OpticalSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                conn.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              _ConnBadge(
                label: conn.isPortfolioMargin ? '统一账户' : '经典账户',
                color: theme.primary,
              ),
              _ConnBadge(label: statusText, color: statusColor),
              if (conn.accountStatus != null && conn.accountStatus!.isNotEmpty)
                _ConnBadge(label: conn.accountStatus!, color: theme.textDim),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Key: ${conn.apiKeyMasked}  ·  资金户: ${conn.spotAccountName}',
            style: theme.monoStyle(fontSize: 11.5, color: theme.textDim),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                '净权益 ${MoneyUtils.formatCurrency(conn.actualEquityUsd, currency: 'USD')}',
                style: theme.monoStyle(fontSize: 12.5, color: theme.text),
              ),
              Text(
                '粉尘 ≥ ${MoneyUtils.formatCurrency(conn.dustThresholdUsd, currency: 'USD')}',
                style: theme.monoStyle(fontSize: 11.5, color: theme.textDim),
              ),
              Text(
                '上次 ${formatLocalDateTime(conn.lastSyncedAt)}',
                style: TextStyle(fontSize: 11.5, color: theme.textDim),
              ),
            ],
          ),
          if (scopes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: scopes
                  .map((s) => _ConnBadge(label: s, color: theme.textDim))
                  .toList(growable: false),
            ),
          ],
          if (conn.lastSyncError != null && conn.lastSyncError!.isNotEmpty) ...[
            const SizedBox(height: 10),
            _ConnAlertStrip(
              message: '同步提示：${conn.lastSyncError}',
              color: theme.finance.danger,
            ),
          ],
          if (conn.securityWarnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            _ConnAlertStrip(
              message: conn.securityWarnings.join('\n'),
              color: conn.hasHighRiskWarning
                  ? theme.finance.danger
                  : theme.finance.warning,
            ),
          ],
          const SizedBox(height: 10),
          Divider(height: 1, color: theme.divider),
          const SizedBox(height: 6),
          Row(
            children: [
              OpticalButton(
                label: '测试',
                icon: LucideIcons.shieldCheck,
                variant: OpticalButtonVariant.secondary,
                size: OpticalButtonSize.xs,
                pill: true,
                onPressed: busy ? null : onTest,
              ),
              const SizedBox(width: 6),
              OpticalButton(
                label: '立即同步',
                icon: LucideIcons.refreshCw,
                variant: OpticalButtonVariant.tonal,
                size: OpticalButtonSize.xs,
                pill: true,
                loading: busy,
                onPressed: onSync,
              ),
              const Spacer(),
              OpticalIconAction(
                icon: LucideIcons.slidersHorizontal,
                tooltip: '编辑连接',
                variant: OpticalIconActionVariant.ghost,
                size: OpticalIconActionSize.sm,
                onPressed: busy ? null : onEdit,
              ),
              const SizedBox(width: 2),
              OpticalIconAction(
                icon: LucideIcons.trash2,
                tooltip: '删除连接',
                variant: OpticalIconActionVariant.danger,
                size: OpticalIconActionSize.sm,
                onPressed: busy ? null : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConnBadge extends StatelessWidget {
  const _ConnBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

class _ConnAlertStrip extends StatelessWidget {
  const _ConnAlertStrip({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.38)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.shieldAlert, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 11.5, height: 1.4, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
