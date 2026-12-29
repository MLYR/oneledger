import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../accounts/accounts_tab_view.dart';
import '../investments/investments_tab_view.dart';
import '../ledger/ledger_book_view.dart';
import 'shell_state.dart';

export '../overview/overview_tab.dart' show OverviewTab;

/// 2. 账本页（顶部切换 `记账 | 投资`；`记账` 内含周块流水/预算/周期，`投资` 内含股票/基金/虚拟货币/合约）。
class LedgerInvestTab extends ConsumerWidget {
  const LedgerInvestTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final primaryTab = ref.watch(ledgerPrimaryTabProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TravelingGlassTabs(
            labels: const ['记账', '投资'],
            selectedIndex: primaryTab,
            onSelected: (i) => navigateInShell(
              ref,
              branchIndex: 1,
              ledgerPrimaryTab: i,
              ledgerBookSubTab: i == 0 ? 0 : null,
              ledgerInvestSubTab: i == 1 ? 0 : null,
            ),
          ),
        ),
        Expanded(
          child: OpticalAxisSwitcher(
            index: primaryTab,
            alignment: Alignment.center,
            child: primaryTab == 0
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 116),
                    children: const [LedgerBookView()],
                  )
                : const InvestmentsTabView(),
          ),
        ),
      ],
    );
  }
}

/// 3. 账户页（资产汇总 / 分组卡片 / 划转 / 对账 / 详情二级页）。
class AccountsTab extends StatelessWidget {
  const AccountsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const AccountsTabView();
  }
}
