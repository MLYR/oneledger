// 底栏槽位配置、原创矢量 Glyph、中央记账圆章按钮及静态降级底栏。
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/optical_tokens.dart';

/// 底栏单个槽位定义（含 OneLedger 自研 24×24 矢量 `Glyph`）。
class OneLedgerDockItem {
  const OneLedgerDockItem({
    required this.keyId,
    required this.label,
    required this.glyph,
    required this.fallbackIcon,
    this.isAction = false,
  });

  final String keyId;
  final String label;
  final Glyph glyph;
  final IconData fallbackIcon;
  final bool isAction;
}

const List<OneLedgerDockItem> kOneLedgerDockItems = <OneLedgerDockItem>[
  OneLedgerDockItem(
    keyId: 'overview',
    label: '总览',
    fallbackIcon: Icons.bar_chart_rounded,
    glyph: Glyph([
      GlyphBox(3, 3, 21, 21, 4.5),
      GlyphBox(6.8, 12.6, 9.2, 17.4, 1, role: GlyphRole.detail),
      GlyphBox(10.8, 9.6, 13.2, 17.4, 1, role: GlyphRole.detail),
      GlyphBox(14.8, 6.8, 17.2, 17.4, 1, role: GlyphRole.detail),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'ledger_invest',
    label: '账本',
    fallbackIcon: Icons.menu_book_rounded,
    glyph: Glyph([
      GlyphBox(4, 2.8, 20, 21.2, 3.6),
      GlyphPath('M8 8.5H16M8 12.5H16M8 16.5H13', role: GlyphRole.detail),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'quick_entry',
    label: '记一笔',
    fallbackIcon: Icons.add_rounded,
    isAction: true,
    // 槽位 2 在 prism.NavigationDock 中留空，由 CenterQuickEntryButton 居中渲染突出主操作。
    glyph: Glyph([]),
  ),
  OneLedgerDockItem(
    keyId: 'accounts',
    label: '账户',
    fallbackIcon: Icons.account_balance_wallet_rounded,
    glyph: Glyph([
      GlyphBox(2.8, 5.2, 21.2, 19.2, 3.8),
      GlyphPath('M2.8 9.8H21.2', role: GlyphRole.detail),
      GlyphCircle(16.8, 14.5, 1.5, role: GlyphRole.detail, solid: true),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'settings',
    label: '设置',
    fallbackIcon: Icons.tune_rounded,
    glyph: Glyph([
      GlyphCircle(12, 12, 8.2),
      GlyphCircle(12, 12, 3.2, role: GlyphRole.detail),
      GlyphPath(
        'M12 2.2V5M12 19V21.8M2.2 12H5M19 12H21.8',
        role: GlyphRole.line,
      ),
    ]),
  ),
];

/// 中央高辨识度主操作「+」圆章按钮（无底部小字，与 4 个导航键拉开层级）。
class CenterQuickEntryButton extends StatelessWidget {
  const CenterQuickEntryButton({
    super.key = const ValueKey('dock_quick_entry_btn'),
    required this.onTap,
    this.onLongPress,
    this.size = 48,
    this.compact = false,
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final motionOff = OpticalTheme.motionOff(context);
    final diameter = compact ? 44.0 : size;

    return Semantics(
      button: true,
      label: '记一笔',
      hint: onLongPress != null ? '长按打开自动记账中心' : null,
      child: prism.ElasticPress(
        enabled: !motionOff,
        maxGrowth: 2.5,
        maxPull: 1.5,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPress: onLongPress == null
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  onLongPress!();
                },
          child: SizedBox.square(
            dimension: diameter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [theme.signal, theme.primary],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: theme.isDark ? 0.34 : 0.65),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.primary.withValues(alpha: theme.isDark ? 0.44 : 0.36),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [
                      Colors.white.withValues(alpha: theme.isDark ? 0.24 : 0.32),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.add_rounded,
                    size: compact ? 24 : 26,
                    color: theme.signalInk,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 无障碍减弱动效 / 超窄屏降级静态底栏。
class StationaryDock extends StatelessWidget {
  const StationaryDock({
    super.key,
    required this.selectedSlot,
    required this.onSelectSlot,
    this.onQuickEntryLongPress,
  });

  final int selectedSlot;
  final ValueChanged<int> onSelectSlot;
  final VoidCallback? onQuickEntryLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Row(
      children: [
        for (final (slot, item) in kOneLedgerDockItems.indexed)
          Expanded(
            child: item.isAction
                ? Center(
                    child: CenterQuickEntryButton(
                      compact: true,
                      onTap: () => onSelectSlot(slot),
                      onLongPress: onQuickEntryLongPress,
                    ),
                  )
                : Semantics(
                    button: true,
                    selected: selectedSlot == slot,
                    label: item.label,
                    child: prism.PressSurface(
                      key: ValueKey('dock_item_${item.keyId}'),
                      fill: selectedSlot == slot
                          ? theme.activeFill
                          : Colors.transparent,
                      shape: prism.AppShape.full,
                      minimum: const BoxConstraints(minWidth: 48, minHeight: 48),
                      selected: selectedSlot == slot,
                      onPressed: () => onSelectSlot(slot),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.fallbackIcon,
                            size: 20,
                            color: selectedSlot == slot
                                ? theme.activeInk
                                : theme.textDim,
                          ),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: selectedSlot == slot
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selectedSlot == slot
                                  ? theme.activeInk
                                  : theme.textDim,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
      ],
    );
  }
}
