import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/core_providers.dart';
import '../../ui/brand/oneledger_brand_mark.dart';
import '../../ui/core/floating_dock.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../accounts/account_providers.dart';
import '../ledger/ledger_providers.dart';
import '../overview/overview_providers.dart';
import 'quick_entry_sheet.dart';
import 'shell_state.dart';

/// 全局 4-Tab（总览 / 账本[记账·投资] / 账户 / 设置）+ 中央悬浮 `+` 壳层。
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  StateController<OpenQuickEntryCallback?>? _quickEntryCtrl;
  StateController<ShellGoBranchCallback?>? _goBranchCtrl;
  StateController<VoidCallback?>? _mutationHookCtrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final quickEntryCtrl = ref.read(openQuickEntryCallbackProvider.notifier);
      _quickEntryCtrl = quickEntryCtrl..state = _openQuickEntry;
      final goBranchCtrl = ref.read(shellGoBranchCallbackProvider.notifier);
      _goBranchCtrl = goBranchCtrl..state = _goBranch;
      final mutationHookCtrl = ref.read(ledgerExternalMutationHookProvider.notifier);
      _mutationHookCtrl = mutationHookCtrl..state = _onLedgerMutation;
    });
  }

  @override
  void dispose() {
    // 仅在仍为本实例注入的回调时清空，防止路由重建竞态误清下一壳层实例。
    if (_quickEntryCtrl?.state == _openQuickEntry) {
      _quickEntryCtrl?.state = null;
    }
    if (_goBranchCtrl?.state == _goBranch) {
      _goBranchCtrl?.state = null;
    }
    if (_mutationHookCtrl?.state == _onLedgerMutation) {
      _mutationHookCtrl?.state = null;
    }
    super.dispose();
  }

  void _goBranch(int index) {
    if (!mounted) return;
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  void _selectDockTab(int index) {
    if (!mounted) return;
    final current = widget.navigationShell.currentIndex;
    if (index == current) {
      _goBranch(index);
      return;
    }
    navigateInShell(ref, branchIndex: index);
  }

  void _onLedgerMutation() {
    if (!mounted) return;
    unawaited(refreshOverviewAll(ref));
    ref.invalidate(accountsSummaryProvider);
  }

  void _openQuickEntry(QuickEntryPrefill? prefill) {
    if (!mounted) return;
    showOpticalBottomSheet<void>(
      context: context,
      builder: (_) => QuickEntrySheet(prefill: prefill),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final settings = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);
    final pendingOutbox = ref.watch(pendingOutboxCountProvider).valueOrNull ?? 0;
    final currentIndex = widget.navigationShell.currentIndex;
    final navHistory = ref.watch(shellNavHistoryProvider);
    final header = resolveShellHeader(currentIndex, ref);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(shellCurrentBranchProvider) != currentIndex) {
        ref.read(shellCurrentBranchProvider.notifier).state = currentIndex;
      }
    });

    return PopScope(
      canPop: navHistory.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          popShellNavHistory(ref);
        }
      },
      child: Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                OpticalPageBar(
                  leading: const OneLedgerBrandMark(size: 34),
                  title: header.title,
                  subtitle: header.subtitle,
                  trailing: OpticalCircleButton(
                    icon: settings.privacyMode
                        ? LucideIcons.eyeOff
                        : LucideIcons.eye,
                    tooltip: settings.privacyMode ? '关闭隐私隐藏' : '开启隐私隐藏',
                    active: settings.privacyMode,
                    onPressed: controller.togglePrivacyMode,
                  ),
                ),
                if (pendingOutbox > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Semantics(
                      button: true,
                      label: '同步待发离线账单',
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () =>
                              ref.read(outboxSyncServiceProvider).flushPending(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: theme.finance.warning.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: theme.finance.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.cloudUpload,
                                  size: 14,
                                  color: theme.finance.warning,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    '待同步 $pendingOutbox 笔离线账单 · 点此补发',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: theme.finance.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(child: widget.navigationShell),
              ],
            ),
          ),
        ],
      ),
      // 底部方案 C：4 导航槽 + 中央独立 `+` 圆章（短按记一笔，长按直达自动记账中心）。
      bottomNavigationBar: FloatingGlassDock(
        currentIndex: currentIndex,
        onSelectTab: _selectDockTab,
        onQuickEntryTap: () => _openQuickEntry(null),
        onQuickEntryLongPress: () => context.push('/settings/auto-bookkeeping'),
      ),
      ),
    );
  }
}
