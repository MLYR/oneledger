import 'dart:async';

import 'package:flutter/services.dart';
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
import '../auto_bookkeeping/auto_bookkeeping_controller.dart';
import '../investments/investment_providers.dart';
import '../ledger/ledger_providers.dart';
import '../overview/overview_providers.dart';
import '../update/app_update_controller.dart';
import '../update/app_update_models.dart';
import '../update/app_update_prompt.dart';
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

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  // 切回前台与打开记一笔的静默保鲜防抖间隔，避免短时重复触发多余请求。
  static const _kForegroundSyncThrottle = Duration(seconds: 5);
  static const _kQuickEntrySyncThrottle = Duration(seconds: 3);
  static const _kAutoUpdateCheckInterval = Duration(minutes: 30);

  StateController<OpenQuickEntryCallback?>? _quickEntryCtrl;
  StateController<ShellGoBranchCallback?>? _goBranchCtrl;
  StateController<VoidCallback?>? _mutationHookCtrl;
  DateTime? _lastForegroundSyncAt;
  DateTime? _lastQuickEntrySyncAt;
  DateTime? _lastAutoUpdateCheckAt;
  int? _promptedUpdateVersionCode;
  bool _updatePromptVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final quickEntryCtrl = ref.read(openQuickEntryCallbackProvider.notifier);
      _quickEntryCtrl = quickEntryCtrl..state = _openQuickEntry;
      final goBranchCtrl = ref.read(shellGoBranchCallbackProvider.notifier);
      _goBranchCtrl = goBranchCtrl..state = _goBranch;
      final mutationHookCtrl = ref.read(ledgerExternalMutationHookProvider.notifier);
      _mutationHookCtrl = mutationHookCtrl..state = _onLedgerMutation;
      // 进入主壳即挂载自动记账监听，确保停留在首页也能实时接收入账与详情编辑。
      ref.read(autoBookkeepingControllerProvider);
      _maybeCheckAppUpdateSilently();
    });
  }

  /// 受 30 分钟冷却门控的静默自动检查更新（断网/非 Android/无新包均不打扰）。
  void _maybeCheckAppUpdateSilently() {
    if (!mounted || !ref.read(autoUpdateCheckEnabledProvider)) return;
    final now = DateTime.now();
    final last = _lastAutoUpdateCheckAt;
    if (last != null && now.difference(last) < _kAutoUpdateCheckInterval) return;
    _lastAutoUpdateCheckAt = now;
    unawaited(
      ref.read(appUpdateControllerProvider.notifier).checkForUpdate(silent: true),
    );
  }

  /// 检测到更高版本且未被当前会话/持久化忽略时弹出更新提示对话框。
  void _maybePromptForUpdate(AppUpdateState next) {
    if (!mounted || _updatePromptVisible) return;
    if (GoRouter.of(context).routeInformationProvider.value.uri.path == '/settings/update') return;
    final dismissed = ref.read(sharedPreferencesProvider)?.getInt(kDismissedUpdateVersionCodeKey);
    if (!shouldPromptAppUpdate(state: next, promptedVersionCode: _promptedUpdateVersionCode, dismissedVersionCode: dismissed)) return;
    _promptedUpdateVersionCode = next.remote!.versionCode;
    _updatePromptVisible = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) { _updatePromptVisible = false; return; }
      try { await presentAppUpdatePromptAndHandle(context: context, ref: ref, state: next); }
      finally { _updatePromptVisible = false; }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(
        ref.read(autoBookkeepingControllerProvider.notifier).syncOnAppResumed(),
      );
      _maybeCheckAppUpdateSilently();
      final now = DateTime.now();
      final last = _lastForegroundSyncAt;
      if (last == null || now.difference(last) >= _kForegroundSyncThrottle) {
        _lastForegroundSyncAt = now;
        // 切回前台静默刷新分类、账户、账单、持仓与总览（forceRefresh=false，不阻塞外网行情）。
        unawaited(refreshLedgerCatalogAndBook(ref));
        invalidateInvestmentSnapshots(ref);
        ref.invalidate(accountsSummaryProvider);
        unawaited(refreshOverviewAll(ref, activeOnly: true, includeCatalog: false));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  void _goBranch(int index, {bool resetLocation = false}) {
    if (!mounted) return;
    widget.navigationShell.goBranch(
      index,
      initialLocation: resetLocation || index == widget.navigationShell.currentIndex,
    );
  }

  void _selectDockTab(int index) {
    if (!mounted) return;
    if (index == 1 && ref.read(ledgerPrimaryTabProvider) == 1) {
      invalidateInvestmentSnapshots(ref);
    }
    // 任意底栏点击（含重复点击当前 Tab）一律清空返回栈并复位至默认首屏。
    selectDockBranch(ref, index);
  }

  void _onLedgerMutation() {
    if (!mounted) return;
    unawaited(refreshOverviewAll(ref));
    ref.invalidate(accountsSummaryProvider);
  }

  void _openQuickEntry(QuickEntryPrefill? prefill) {
    if (!mounted) return;
    final now = DateTime.now();
    final last = _lastQuickEntrySyncAt;
    if (last == null || now.difference(last) >= _kQuickEntrySyncThrottle) {
      _lastQuickEntrySyncAt = now;
      // 保留旧缓存立即弹出抽屉，同时静默保鲜分类与账户目录。
      refreshCatalogProviders(ref);
    }
    showOpticalBottomSheet<void>(
      context: context,
      builder: (_) => QuickEntrySheet(prefill: prefill),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final pendingOutbox = ref.watch(pendingOutboxCountProvider).valueOrNull ?? 0;
    ref.listen<AppUpdateState>(
      appUpdateControllerProvider,
      (_, next) => _maybePromptForUpdate(next),
    );
    ref.listen<QuickEntryPrefill?>(
      autoBookkeepingControllerProvider.select((s) => s.pendingEditPrefill),
      (_, next) {
        if (next == null || !mounted) return;
        ref
            .read(autoBookkeepingControllerProvider.notifier)
            .clearPendingEditPrefill();
        _openQuickEntry(next);
      },
    );
    final currentIndex = widget.navigationShell.currentIndex;
    final overviewSubTab = ref.watch(overviewSubTabProvider);
    final navHistory = ref.watch(shellNavHistoryProvider);
    final header = resolveShellHeader(currentIndex, ref);

    Widget? headerTrailing;
    if (currentIndex == 0 &&
        (overviewSubTab == 1 || overviewSubTab == 2 || overviewSubTab == 3)) {
      final modeProvider = switch (overviewSubTab) {
        2 => investViewModeProvider,
        3 => expenseViewModeProvider,
        _ => assetViewModeProvider,
      };
      final viewMode = ref.watch(modeProvider);
      headerTrailing = _HeaderViewModeToggle(
        selectedIndex: viewMode,
        onChanged: (next) => ref.read(modeProvider.notifier).state = next,
      );
    }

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
      // 阻断弹窗内呼出软键盘时底层壁纸与悬浮玻璃底栏逐帧缩放重排，根除输入法卡顿重影。
      resizeToAvoidBottomInset: false,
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
                  trailing: headerTrailing,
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

/// 统计页顶栏右上角紧凑「日历 / 曲线」光学玻璃切换胶囊。
class _HeaderViewModeToggle extends StatelessWidget {
  const _HeaderViewModeToggle({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    Widget buildOption(int index, IconData icon, String label) {
      final selected = selectedIndex == index;
      return Semantics(
        button: true,
        selected: selected,
        label: '$label统计',
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () {
              if (selectedIndex == index) return;
              HapticFeedback.selectionClick();
              onChanged(index);
            },
            child: AnimatedContainer(
              duration: OpticalMotion.resolveFeedback(context),
              curve: OpticalMotion.standardCurve,
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: selected ? theme.activeFill : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 14,
                    color: selected ? theme.activeInk : dimInk,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? theme.activeInk : dimInk,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.72 : 0.86),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.rimBorder, width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          buildOption(0, LucideIcons.calendarDays, '日历'),
          buildOption(1, LucideIcons.chartSpline, '曲线'),
        ],
      ),
    );
  }
}
