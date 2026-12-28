import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../shell/shell_state.dart';
import 'views/ledger_budgets_view.dart';
import 'views/ledger_recurring_view.dart';
import 'views/ledger_timeline_view.dart';

/// 消费账本主视图：二级切换 `账单流水 | 月度预算 | 周期账单`（CSV 导入暂隐藏）。
class LedgerBookView extends ConsumerWidget {
  const LedgerBookView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subTab = ref.watch(ledgerBookSubTabProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TravelingGlassTabs(
          labels: const ['账单流水', '月度预算', '周期账单'],
          selectedIndex: subTab,
          compact: true,
          onSelected: (index) => navigateInShell(
            ref,
            branchIndex: 1,
            ledgerPrimaryTab: 0,
            ledgerBookSubTab: index,
          ),
        ),
        const SizedBox(height: 12),
        OpticalAxisSwitcher(
          index: subTab,
          child: switch (subTab) {
            1 => const LedgerBudgetsView(),
            2 => const LedgerRecurringView(),
            _ => const LedgerTimelineView(),
          },
        ),
      ],
    );
  }
}
