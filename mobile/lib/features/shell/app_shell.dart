import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../../ui/brand/oneledger_brand_mark.dart';
import '../../ui/core/floating_dock.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import 'quick_entry_sheet.dart';

/// 全局 4-Tab（总览 / 账本[记账·投资] / 账户 / 设置）+ 中央悬浮 `+` 壳层。
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const _titles = <String>['总览', '账本', '账户', '设置'];
  static const _subtitles = <String>[
    'OneLedger · 全资产与统计',
    '消费记账 · 投资持仓与合约',
    '多账户资金与负债闭环',
    '外观、自动记账与系统偏好',
  ];

  void _openQuickEntry(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const QuickEntrySheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final settings = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);
    final pendingOutbox = ref.watch(pendingOutboxCountProvider).valueOrNull ?? 0;
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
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
                  title: _titles[currentIndex],
                  subtitle: _subtitles[currentIndex],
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
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () =>
                          ref.read(outboxSyncServiceProvider).flushPending(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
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
                            Text(
                              '待同步 $pendingOutbox 笔离线账单 · 点此补发',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.finance.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(child: navigationShell),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: FloatingGlassDock(
        currentIndex: currentIndex,
        onSelectTab: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        onQuickEntryTap: () => _openQuickEntry(context),
        onQuickEntryLongPress: () => context.push('/settings/auto-bookkeeping'),
      ),
    );
  }
}
