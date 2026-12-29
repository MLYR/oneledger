import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../../shared/optical_state_widgets.dart';
import '../account_models.dart';
import 'account_detail_parts.dart';

/// 账户详情页底部的账户流水列表卡片（独立拆分以控制详情页体积）。
class AccountTxListCard extends StatelessWidget {
  const AccountTxListCard({
    super.key,
    required this.displayedTxs,
    required this.txAsync,
    required this.hasCache,
    required this.privacyMode,
    required this.selectedDate,
    required this.onlySelectedDay,
    required this.onToggleOnlySelectedDay,
    this.onTapTx,
  });

  final List<AccountTxSummary> displayedTxs;
  final AsyncValue<AccountTxPage> txAsync;
  final bool hasCache;
  final bool privacyMode;
  final DateTime? selectedDate;
  final bool onlySelectedDay;
  final VoidCallback onToggleOnlySelectedDay;
  final ValueChanged<AccountTxSummary>? onTapTx;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '账户流水',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${displayedTxs.length}',
                style: theme.monoStyle(fontSize: 11.5, color: theme.textDim),
              ),
              const Spacer(),
              if (selectedDate != null)
                OpticalFilterPill(
                  label: onlySelectedDay
                      ? '仅看 ${DateRangeFilter.formatMd(selectedDate!)}'
                      : '全部',
                  selected: onlySelectedDay,
                  onTap: onToggleOnlySelectedDay,
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (txAsync.isLoading && !hasCache)
            const OpticalSkeletonView(
              preset: OpticalSkeletonPreset.listPage,
              caption: '正在加载账户流水...',
            )
          else if (displayedTxs.isEmpty)
            const OpticalEmptyStateCard(
              compact: true,
              icon: LucideIcons.receiptText,
              title: '当前范围暂无账户流水',
            )
          else
            for (var i = 0; i < displayedTxs.length; i++) ...[
              if (i > 0) Divider(height: 1, color: theme.divider),
              AccountTxRow(
                tx: displayedTxs[i],
                privacyMode: privacyMode,
                onTap: onTapTx != null ? () => onTapTx!(displayedTxs[i]) : null,
              ),
            ],
        ],
      ),
    );
  }
}
