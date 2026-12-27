import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shell/shell_state.dart';
import 'views/ledger_budgets_view.dart';
import 'views/ledger_recurring_view.dart';
import 'views/ledger_timeline_view.dart';
import 'widgets/csv_import_sheet.dart';

/// 消费账本主视图：二级切换 `账单流水 | 月度预算 | 周期账单` + 右侧「CSV导入」快捷入口。
class LedgerBookView extends ConsumerWidget {
  const LedgerBookView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final subTab = ref.watch(ledgerBookSubTabProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TravelingGlassTabs(
                labels: const ['账单流水', '月度预算', '周期账单'],
                selectedIndex: subTab,
                compact: true,
                onSelected: (index) {
                  ref.read(ledgerBookSubTabProvider.notifier).state = index;
                },
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'CSV导入',
              child: Material(
                color: theme.primaryContainer,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  key: const ValueKey('ledger_csv_import_btn'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => CsvImportSheet.show(context),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: theme.primary.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.upload,
                          size: 14,
                          color: theme.primaryOnContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'CSV导入',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.primaryOnContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        switch (subTab) {
          1 => const LedgerBudgetsView(),
          2 => const LedgerRecurringView(),
          _ => const LedgerTimelineView(),
        },
      ],
    );
  }
}
