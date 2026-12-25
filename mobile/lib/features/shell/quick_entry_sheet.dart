import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';

/// 中央悬浮 `+` 呼出的手动记一笔半屏抽屉（不含 AI 记一笔）。
class QuickEntrySheet extends StatefulWidget {
  const QuickEntrySheet({super.key});

  @override
  State<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends State<QuickEntrySheet> {
  int _txTypeIndex = 0;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
      child: OpticalSurfaceCard(
        borderRadius: theme.cornerRadius + 4,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.textDim.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '手动记一笔',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  key: const Key('quick_entry_auto_bookkeeping_chip'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push('/settings/auto-bookkeeping');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: theme.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.scanLine,
                          size: 13,
                          color: theme.primaryOnContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '自动记账',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: theme.primaryOnContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(LucideIcons.x, size: 20, color: theme.textDim),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TravelingGlassTabs(
              labels: const ['支出', '收入', '转账'],
              selectedIndex: _txTypeIndex,
              onSelected: (i) => setState(() => _txTypeIndex = i),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: theme.surfaceRaised,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.divider),
              ),
              child: Row(
                children: [
                  Text(
                    '¥',
                    style: theme.monoStyle(
                      fontSize: 22,
                      color: theme.textDim,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '0.00',
                    style: theme.monoStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'P2-M3 接入数字计算键盘、记忆常用账户、两级分类宫格与离线 Outbox 防重队列。',
              style: TextStyle(fontSize: 12.5, color: theme.textDim),
            ),
          ],
        ),
      ),
    );
  }
}
