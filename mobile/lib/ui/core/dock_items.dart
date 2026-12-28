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
    // 圆角仪表外框 + 负空间三阶净值柱，选中态反转切出锐利净值柱影。
    glyph: Glyph([
      GlyphBox(3, 3, 21, 21, 5.0),
      GlyphPath(
        'M7.5 16.8V12.6M12 16.8V9.4M16.5 16.8V6.8',
        role: GlyphRole.detail,
      ),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'ledger_invest',
    label: '账本',
    fallbackIcon: LucideIcons.bookOpen,
    // 精装账本轮廓 + 左侧装订书脊 + 三行记账条目。
    glyph: Glyph([
      GlyphBox(3.8, 2.8, 20.2, 21.2, 4.0),
      GlyphPath('M8.2 3.2V20.8', role: GlyphRole.detail),
      GlyphPath(
        'M11.6 9H16.8M11.6 13H16.8M11.6 17H14.8',
        role: GlyphRole.detail,
      ),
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
      GlyphBox(2.8, 5.2, 21.2, 19.2, 4.2),
      GlyphPath('M3.2 9.8H20.8', role: GlyphRole.detail),
      GlyphCircle(16.6, 14.6, 1.55, role: GlyphRole.detail, solid: true),
    ]),
  ),
  OneLedgerDockItem(
    keyId: 'settings',
    label: '设置',
    fallbackIcon: LucideIcons.slidersHorizontal,
    // 精密三轨滑块控制几何（选中时三枚圆钮同步实心填充）。
    glyph: Glyph([
      GlyphPath(
        'M3.2 6.5H6M12 6.5H20.8M3.2 12H12.5M18.5 12H20.8M3.2 17.5H7.5M13.5 17.5H20.8',
        role: GlyphRole.line,
      ),
      GlyphCircle(9.0, 6.5, 2.2),
      GlyphCircle(15.5, 12.0, 2.2),
      GlyphCircle(10.5, 17.5, 2.2),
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
