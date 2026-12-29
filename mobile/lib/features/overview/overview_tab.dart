import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shell/shell_state.dart';
import 'overview_providers.dart';
import 'views/overview_asset_view.dart';
import 'views/overview_expense_view.dart';
import 'views/overview_home_view.dart';
import 'views/overview_invest_view.dart';

/// 总览主入口 Tab（4 子页：首页 / 总览 / 投资 / 收支，支持下拉强制刷新）。
class OverviewTab extends ConsumerWidget {
  const OverviewTab({super.key});

  static const _labels = <String>['首页', '总览', '投资', '收支'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final subTab = ref.watch(overviewSubTabProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TravelingGlassTabs(
            compact: true,
            labels: _labels,
            selectedIndex: subTab,
            onSelected: (i) =>
                navigateInShell(ref, branchIndex: 0, overviewSubTab: i),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: theme.primary,
            backgroundColor: theme.surface,
            onRefresh: () => refreshOverviewAll(ref, forceRefresh: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 116),
              children: [
                OpticalAxisSwitcher(
                  index: subTab,
                  child: switch (subTab) {
                    1 => const OverviewAssetView(),
                    2 => const OverviewInvestView(),
                    3 => const OverviewExpenseView(),
                    _ => const OverviewHomeView(),
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
