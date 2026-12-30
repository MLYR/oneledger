// 底栏槽位配置、原创矢量 Glyph、中央记账圆章按钮及静态降级底栏。
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
    fallbackIcon: LucideIcons.chartColumn,
    // 方向 C 圆角仪表框 + 三阶净值柱 + 实心焦点圆点。
    glyph: Glyph([
      GlyphBox(3.5, 3.5, 20.5, 20.5, 4.2),
      GlyphPath(
        'M8 16.5V13.2M12 16.5V8.8M16 16.5V11',
        role: GlyphRole.detail,
      ),
      GlyphCircle(8, 9, 1.35, role: GlyphRole.detail, solid: true),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'ledger_invest',
    label: '账本',
    fallbackIcon: LucideIcons.bookOpen,
    // 方向 C 精装账本轮廓 + 装订书脊 + 三行条目 + 实心焦点圆点。
    glyph: Glyph([
      GlyphBox(4.2, 3, 19.8, 21, 3.2),
      GlyphPath('M8.2 3.2V20.8', role: GlyphRole.detail),
      GlyphPath(
        'M11.4 8.5H16.8M11.4 12.2H16.8M11.4 15.8H14',
        role: GlyphRole.detail,
      ),
      GlyphCircle(16.4, 15.8, 1.2, role: GlyphRole.detail, solid: true),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'quick_entry',
    label: '记一笔',
    fallbackIcon: LucideIcons.plus,
    isAction: true,
    // 槽位 2 在 prism.NavigationDock 中留空，由 CenterQuickEntryButton 居中渲染突出主操作。
    glyph: Glyph([]),
  ),
  OneLedgerDockItem(
    keyId: 'accounts',
    label: '账户',
    fallbackIcon: LucideIcons.wallet,
    glyph: Glyph([
      GlyphBox(3, 5.2, 21, 19, 3.2),
      GlyphPath('M3.2 9.8H20.8', role: GlyphRole.detail),
      GlyphCircle(16.4, 14.4, 1.55, role: GlyphRole.detail, solid: true),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'settings',
    label: '设置',
    fallbackIcon: LucideIcons.slidersHorizontal,
    // 方向 C 精密三轨滑块（中轨采用唯一实心焦点圆点）。
    glyph: Glyph([
      GlyphPath(
        'M3.5 6.8H6.5M11.8 6.8H20.5M3.5 12H12.2M17.5 12H20.5M3.5 17.2H8M13.2 17.2H20.5',
        role: GlyphRole.line,
      ),
      GlyphCircle(9.2, 6.8, 2.0),
      GlyphCircle(14.9, 12.0, 2.2, solid: true),
      GlyphCircle(10.6, 17.2, 2.0),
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
    final elastic = OpticalTheme.elasticOf(context);
    final diameter = compact ? 44.0 : size;

    return Semantics(
      button: true,
      label: '记一笔',
      hint: onLongPress != null ? '长按打开自动记账中心' : null,
      child: prism.ElasticPress(
        enabled: elastic,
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
                    LucideIcons.plus,
                    size: compact ? 23 : 25,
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
