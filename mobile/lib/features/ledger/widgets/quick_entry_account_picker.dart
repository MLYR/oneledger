// 极速记账账户选择底部抽屉：展示渠道微标、账户名、当前余额与勾选态。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/account_channel_badge.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';

/// 弹出轻量光学玻璃账户选择抽屉，点选后返回选中账户 ID。
Future<String?> showQuickEntryAccountPicker({
  required BuildContext context,
  required List<AccountOption> accounts,
  required String? selectedId,
  String title = '选择账户',
}) {
  return showOpticalBottomSheet<String>(
    context: context,
    // 使用 Builder 读取 showOpticalBottomSheet 注入的 OpticalTheme 子树上下文，避免读取到外层 sheetCtx。
    builder: (_) => Builder(
      builder: (ctx) {
        final theme = OpticalTheme.of(ctx);
        final dimInk =
            OpticalSurfaceCard.inkOnCard(ctx, theme.textDim, hero: true);
        final padBottom = opticalSheetBottomPadding(ctx, extra: 12);
        return Padding(
          padding: EdgeInsets.fromLTRB(10, 0, 10, padBottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.60,
            ),
            child: OpticalSurfaceCard(
              borderRadius: theme.cornerRadius + 6,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: accounts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final acc = accounts[i];
                        final isSel = acc.id == selectedId;
                        return Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            key: ValueKey('pick_account_${acc.id}'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.of(ctx).pop(acc.id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? theme.primaryContainer.withValues(
                                        alpha: theme.isDark ? 0.45 : 0.70,
                                      )
                                    : theme.surfaceRaised,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSel ? theme.primary : theme.rimBorder,
                                  width: isSel ? 1.1 : 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  AccountChannelBadge(
                                    accountType: acc.accountType,
                                    size: 34,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          acc.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: theme.text,
                                          ),
                                        ),
                                        Text(
                                          acc.typeLabel,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: dimInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    MoneyUtils.formatCurrency(
                                      acc.currentBalance,
                                      currency: acc.currency,
                                    ),
                                    style: theme.monoStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (isSel) ...[
                                    const SizedBox(width: 6),
                                    Icon(
                                      LucideIcons.check,
                                      size: 16,
                                      color: theme.primaryOnSurface,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
