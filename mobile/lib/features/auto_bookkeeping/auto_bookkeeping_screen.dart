import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../core/money/money_utils.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_providers.dart';
import 'auto_bookkeeping_controller.dart';
import 'auto_bookkeeping_models.dart';
import 'widgets/auto_control_card.dart';
import 'widgets/auto_diagnostics_card.dart';
import 'widgets/auto_permission_card.dart';
import 'widgets/auto_rule_editor_sheet.dart';

/// 自动记账中心页面（双链路：无障碍+通知栏 + 截屏离线 OCR + 诊断面板）。
class AutoBookkeepingScreen extends ConsumerStatefulWidget {
  const AutoBookkeepingScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  ConsumerState<AutoBookkeepingScreen> createState() =>
      _AutoBookkeepingScreenState();
}

class _AutoBookkeepingScreenState extends ConsumerState<AutoBookkeepingScreen>
    with WidgetsBindingObserver {
  final List<Timer> _resumeTimers = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    for (final timer in _resumeTimers) {
      timer.cancel();
    }
    _resumeTimers.clear();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 立即刷新一次并在 350ms / 900ms 延迟复检，兼容国产 ROM 异步服务绑定。
      final notifier = ref.read(autoBookkeepingControllerProvider.notifier);
      unawaited(notifier.syncOnAppResumed());
      for (final timer in _resumeTimers) {
        timer.cancel();
      }
      _resumeTimers
        ..clear()
        ..add(Timer(const Duration(milliseconds: 350), () {
          if (mounted) unawaited(notifier.refreshPermissions());
        }))
        ..add(Timer(const Duration(milliseconds: 900), () {
          if (mounted) unawaited(notifier.refreshPermissions());
        }));
    }
  }

  Future<void> _openRuleEditor({
    AutoRule? rule,
    required List<AccountOption> accounts,
    required List<CategoryNode> categories,
  }) async {
    final notifier = ref.read(autoBookkeepingControllerProvider.notifier);
    final saved = await AutoRuleEditorSheet.show(
      context,
      initialRule: rule,
      accounts: accounts,
      categories: categories,
      onDelete: rule != null ? () => notifier.deleteRule(rule.ruleId) : null,
    );
    if (saved != null) await notifier.upsertRule(saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final state = ref.watch(autoBookkeepingControllerProvider);
    final controller = ref.read(autoBookkeepingControllerProvider.notifier);
    final bridge = ref.read(autoBookkeepingBridgeProvider);
    final accounts = ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories = ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                OpticalPageBar(
                  title: '自动记账中心',
                  subtitle: '无障碍 · 通知栏 · 截屏离线 OCR',
                  onBack: widget.onBack ?? () => Navigator.of(context).maybePop(),
                  trailing: OpticalCircleButton(
                    icon: LucideIcons.refreshCw,
                    tooltip: '刷新权限与诊断',
                    onPressed: controller.syncOnAppResumed,
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      MediaQuery.viewPaddingOf(context).bottom + 28,
                    ),
                    children: [
                      AutoPermissionCard(
                        permissions: state.permissions,
                        onOpenAccessibility: bridge.openAccessibilitySettings,
                        onOpenNotificationListener: bridge.openNotificationListenerSettings,
                        onOpenOverlay: bridge.openOverlaySettings,
                        onOpenNotifications: bridge.openNotificationSettings,
                        onOpenBatteryOptimization: bridge.openBatteryOptimizationSettings,
                      ),
                      const SizedBox(height: 12),
                      AutoControlCard(
                        state: state,
                        accounts: accounts,
                        onUpdateConfig: controller.updateConfig,
                        onPickScreenshot: controller.pickAndRecognizeScreenshot,
                        onTriggerScreenOcr: controller.triggerScreenCaptureOcr,
                        onSimulateWechat: controller.simulateWechatCapture,
                      ),
                      if (state.pendingConfirmDraft != null) ...[
                        const SizedBox(height: 12),
                        _buildPendingCard(theme, state.pendingConfirmDraft!, state.isSubmitting, controller),
                      ],
                      const SizedBox(height: 16),
                      _buildSectionHeader(
                        theme,
                        '本地规则（${state.rules.length}）',
                        actionLabel: '+ 新增',
                        onAction: () => _openRuleEditor(accounts: accounts, categories: categories),
                        secondaryLabel: '恢复默认',
                        onSecondary: controller.resetDefaultRules,
                      ),
                      const SizedBox(height: 8),
                      for (final rule in state.rules) ...[
                        _buildRuleCard(theme, rule, controller, accounts, categories),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 12),
                      _buildSectionHeader(theme, '最近捕获记录（${state.records.length}）'),
                      const SizedBox(height: 8),
                      if (state.records.isEmpty)
                        OpticalSurfaceCard(
                          flat: true,
                          child: Text(
                            '暂无捕获记录。可在上方点击「选截图识图」「立即截屏识别」或「模拟微信支付 ¥38.50 动账捕获」立即验证。',
                            style: TextStyle(fontSize: 12.5, height: 1.45, color: theme.textDim),
                          ),
                        )
                      else
                        for (final record in state.records) ...[
                          _buildRecordCard(theme, record),
                          const SizedBox(height: 8),
                        ],
                      const SizedBox(height: 12),
                      AutoDiagnosticsCard(
                        entries: state.diagnostics,
                        onClear: controller.clearDiagnostics,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingCard(
    OpticalThemeData theme, AutoParsedDraft draft,
    bool isSubmitting, AutoBookkeepingController controller,
  ) => OpticalSurfaceCard(
        highlighted: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  '${draft.isPossibleDuplicate ? "疑似重复 · " : "待确认 · "}${draft.ruleName}',
                  style: TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w600,
                    color: draft.isPossibleDuplicate ? theme.finance.warning : theme.primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(draft.note, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.text)),
                if (draft.accountName != null || draft.categoryName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${draft.accountName ?? "默认账户"} · ${draft.categoryName ?? "待选分类"}',
                      style: TextStyle(fontSize: 11.5, color: theme.textDim),
                    ),
                  ),
              ])),
              Text(
                draft.displayAmount,
                style: theme.monoStyle(
                  fontSize: 18, fontWeight: FontWeight.w700,
                  color: draft.txType == AutoTxDirection.income ? theme.finance.income : theme.text,
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OpticalButton(
                label: '忽略', variant: OpticalButtonVariant.ghost,
                size: OpticalButtonSize.sm, muted: true,
                onPressed: isSubmitting ? null : () => controller.ignorePendingDraft(draft.eventId),
              ),
              const SizedBox(width: 8),
              OpticalButton(
                label: isSubmitting ? '入账中...' : '1秒入账',
                variant: OpticalButtonVariant.primary, size: OpticalButtonSize.sm,
                loading: isSubmitting,
                onPressed: () => controller.confirmPendingDraft(draft.eventId),
              ),
            ]),
          ],
        ),
      );

  Widget _buildSectionHeader(
    OpticalThemeData theme, String title, {
    String? actionLabel, VoidCallback? onAction,
    String? secondaryLabel, VoidCallback? onSecondary,
  }) =>
      Row(children: [
        Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: theme.text)),
        const Spacer(),
        if (secondaryLabel != null && onSecondary != null)
          OpticalButton(
            label: secondaryLabel, variant: OpticalButtonVariant.ghost,
            size: OpticalButtonSize.xs, muted: true, onPressed: onSecondary,
          ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(width: 4),
          OpticalButton(
            label: actionLabel, variant: OpticalButtonVariant.tonal,
            size: OpticalButtonSize.xs, pill: true, onPressed: onAction,
          ),
        ],
      ]);

  Widget _buildRuleCard(
    OpticalThemeData theme, AutoRule rule,
    AutoBookkeepingController controller,
    List<AccountOption> accounts, List<CategoryNode> categories,
  ) {
    final limit = rule.maxAmount != null ? ' · ≤${MoneyUtils.formatCurrency(rule.maxAmount!)}' : '';
    final catTag = rule.defaultCategoryName != null ? ' · ${rule.defaultCategoryName}' : '';
    return OpticalSurfaceCard(
      onTap: () => _openRuleEditor(rule: rule, accounts: accounts, categories: categories),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(rule.name, style: TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600,
            color: rule.enabled ? theme.text : theme.textDim,
          )),
          const SizedBox(height: 3),
          Text(
            '${rule.channelLabel} · ${rule.sourceAppLabel} · ${rule.action.displayName}$limit$catTag',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: theme.textDim),
          ),
        ])),
        prism.Switch(value: rule.enabled, onChanged: (v) => controller.toggleRule(rule.ruleId, v)),
      ]),
    );
  }

  Widget _buildRecordCard(OpticalThemeData theme, AutoCaptureRecord record) {
    final color = switch (record.status) {
      AutoCaptureStatus.savedOnline => theme.finance.success,
      AutoCaptureStatus.queuedOffline => theme.finance.warning,
      AutoCaptureStatus.pendingConfirm => theme.primary,
      _ => theme.textDim,
    };
    final amount = record.draft?.amount ?? record.event.amountHint;
    final t = record.handledAt;
    final timeStr =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

    return OpticalSurfaceCard(
      flat: true,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(record.draft?.note ?? record.event.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: theme.text)),
          const SizedBox(height: 3),
          Text('$timeStr · ${record.event.channel.displayName} · ${record.message ?? record.status.displayName}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: theme.textDim)),
        ])),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (amount != null)
            Text(MoneyUtils.formatCurrency(amount), style: theme.monoStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          Text(record.status.displayName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        ]),
      ]),
    );
  }
}
