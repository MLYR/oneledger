import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../core/money/money_utils.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'auto_bookkeeping_controller.dart';
import 'auto_bookkeeping_models.dart';
import 'widgets/auto_permission_card.dart';
import 'widgets/auto_rule_editor_sheet.dart';

/// 自动记账中心页面（Android 原生双通道 + 本地规则引擎 + 模拟捕获）。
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
      // 立即刷新一次并在 350ms / 900ms 延迟复检，兼容国产 ROM 返回设置页后的异步服务绑定。
      final notifier = ref.read(autoBookkeepingControllerProvider.notifier);
      unawaited(notifier.refreshPermissions());
      for (final timer in _resumeTimers) {
        timer.cancel();
      }
      _resumeTimers
        ..clear()
        ..add(
          Timer(const Duration(milliseconds: 350), () {
            if (mounted) unawaited(notifier.refreshPermissions());
          }),
        )
        ..add(
          Timer(const Duration(milliseconds: 900), () {
            if (mounted) unawaited(notifier.refreshPermissions());
          }),
        );
    }
  }

  Future<void> _openRuleEditor({AutoRule? rule}) async {
    final notifier = ref.read(autoBookkeepingControllerProvider.notifier);
    final saved = await AutoRuleEditorSheet.show(
      context,
      initialRule: rule,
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
                  subtitle: '无障碍 + 通知栏双通道 · 本地规则引擎',
                  onBack: widget.onBack ?? () => Navigator.of(context).maybePop(),
                  trailing: OpticalCircleButton(
                    icon: LucideIcons.refreshCw,
                    tooltip: '刷新权限状态',
                    onPressed: controller.refreshPermissions,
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
                        onOpenNotificationListener:
                            bridge.openNotificationListenerSettings,
                        onOpenOverlay: bridge.openOverlaySettings,
                      ),
                      const SizedBox(height: 12),
                      _buildTestCard(theme, state, controller),
                      if (state.pendingConfirmDraft != null) ...[
                        const SizedBox(height: 12),
                        _buildPendingCard(
                          theme,
                          state.pendingConfirmDraft!,
                          state.isSubmitting,
                          controller,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _buildSectionHeader(
                        theme,
                        '本地规则（${state.rules.length}）',
                        actionLabel: '+ 新增',
                        onAction: () => _openRuleEditor(),
                        secondaryLabel: '恢复默认',
                        onSecondary: controller.resetDefaultRules,
                      ),
                      const SizedBox(height: 8),
                      for (final rule in state.rules) ...[
                        _buildRuleCard(theme, rule, controller),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 12),
                      _buildSectionHeader(
                        theme,
                        '最近捕获记录（${state.records.length}）',
                      ),
                      const SizedBox(height: 8),
                      if (state.records.isEmpty)
                        OpticalSurfaceCard(
                          flat: true,
                          child: Text(
                            '暂无捕获记录。点击上方「模拟微信支付 ¥38.50 动账捕获」即可验证规则匹配与入账/离线暂存链路。',
                            style: TextStyle(fontSize: 12.5, height: 1.45, color: theme.textDim),
                          ),
                        )
                      else
                        for (final record in state.records) ...[
                          _buildRecordCard(theme, record),
                          const SizedBox(height: 8),
                        ],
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

  Widget _buildTestCard(
    OpticalThemeData theme,
    AutoBookkeepingState state,
    AutoBookkeepingController controller,
  ) {
    return OpticalSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.wallet, size: 17, color: theme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  state.defaultAccountName != null
                      ? '默认入账账户：${state.defaultAccountName}'
                      : '默认入账账户：联网后自动选取首个有效账户',
                  style: TextStyle(fontSize: 12.5, color: theme.textDim),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          prism.FilledButton(
            onPressed: state.isSubmitting ? null : controller.simulateWechatCapture,
            style: prism.ButtonStyle.from(
              backgroundColor: theme.primary, foregroundColor: theme.onPrimary,
              minimumSize: const Size.fromHeight(44),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min,
              children: [Icon(LucideIcons.play, size: 16), SizedBox(width: 6), Text('模拟微信支付 ¥38.50 动账捕获')],
            ),
          ),
          if (state.feedbackMessage != null && state.feedbackMessage!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(state.feedbackMessage!, style: TextStyle(fontSize: 12, color: theme.primary)),
          ],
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
              Text('待确认 · ${draft.ruleName}',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: theme.primary)),
              const SizedBox(height: 3),
              Text(draft.note,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.text)),
            ])),
            Text(draft.displayAmount, style: theme.monoStyle(
              fontSize: 18, fontWeight: FontWeight.w700,
              color: draft.txType == AutoTxDirection.income ? theme.finance.income : theme.text,
            )),
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            prism.TextButton(
              onPressed: isSubmitting ? null : () => controller.ignorePendingDraft(draft.eventId),
              style: prism.ButtonStyle.from(foregroundColor: theme.textDim, minimumSize: const Size(64, 38)),
              child: const Text('忽略'),
            ),
            const SizedBox(width: 8),
            prism.FilledButton(
              onPressed: isSubmitting ? null : () => controller.confirmPendingDraft(draft.eventId),
              style: prism.ButtonStyle.from(
                backgroundColor: theme.primary, foregroundColor: theme.onPrimary,
                minimumSize: const Size(88, 38),
              ),
              child: Text(isSubmitting ? '入账中...' : '1秒入账'),
            ),
          ]),
        ],
      ),
    );

  Widget _buildSectionHeader(
    OpticalThemeData theme,
    String title, {
    String? actionLabel,
    VoidCallback? onAction,
    String? secondaryLabel,
    VoidCallback? onSecondary,
  }) =>
      Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: theme.text,
            ),
          ),
          const Spacer(),
          if (secondaryLabel != null && onSecondary != null)
            prism.TextButton(
              onPressed: onSecondary,
              style: prism.ButtonStyle.from(
                foregroundColor: theme.textDim,
                minimumSize: const Size(48, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              ),
              child: Text(secondaryLabel, style: const TextStyle(fontSize: 12)),
            ),
          if (actionLabel != null && onAction != null)
            prism.TextButton(
              onPressed: onAction,
              style: prism.ButtonStyle.from(
                foregroundColor: theme.primary,
                minimumSize: const Size(52, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      );

  Widget _buildRuleCard(
    OpticalThemeData theme, AutoRule rule, AutoBookkeepingController controller,
  ) {
    final limit = rule.maxAmount != null ? ' · ≤${MoneyUtils.formatCurrency(rule.maxAmount!)}' : '';
    return OpticalSurfaceCard(
      onTap: () => _openRuleEditor(rule: rule),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(rule.name, style: TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600,
            color: rule.enabled ? theme.text : theme.textDim,
          )),
          const SizedBox(height: 3),
          Text('${rule.channelLabel} · ${rule.sourceAppLabel} · ${rule.action.displayName}$limit',
              style: TextStyle(fontSize: 11.5, color: theme.textDim)),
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
    final timeStr = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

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
            Text(MoneyUtils.formatCurrency(amount),
                style: theme.monoStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          Text(record.status.displayName,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        ]),
      ]),
    );
  }
}
