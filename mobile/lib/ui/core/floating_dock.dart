// 液态玻璃浮动底栏（方案 C）：封装 `prism.NavigationDock` 槽位映射与多宽度自适应降级。
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/icons/icons.dart' show Glyph;
import 'package:prism_ui/prism_ui.dart' as prism;

import '../glass/optical_glass_host.dart';
import '../theme/optical_tokens.dart';
import 'dock_items.dart';

export 'dock_items.dart'
    show CenterQuickEntryButton, OneLedgerDockItem, kOneLedgerDockItems;

/// 基于 `prism.NavigationDock` 的滑动放大折射液态玻璃底栏（方案 C）。
///
/// 槽位顺序：总览(0) / 账本(1) / 独立主色圆章「+」(2) / 账户(3) / 设置(4)。
/// 长按中央「+」圆章直达自动记账中心；侧边拖拽经过槽位 2 松手时弹回原业务 Tab。
class FloatingGlassDock extends StatefulWidget {
  const FloatingGlassDock({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.onQuickEntryTap,
    this.onQuickEntryLongPress,
    this.tierOverride,
    this.gpuRefractionEnabled = true,
    this.embedded = false,
    this.onResolvedTier,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onQuickEntryTap;
  final VoidCallback? onQuickEntryLongPress;
  final OpticalGlassTier? tierOverride;
  final bool gpuRefractionEnabled;
  final bool embedded;
  final ValueChanged<OpticalGlassResolution>? onResolvedTier;

  @override
  State<FloatingGlassDock> createState() => _FloatingGlassDockState();
}

class _FloatingGlassDockState extends State<FloatingGlassDock> {
  static final _destinations = [
    for (final item in kOneLedgerDockItems)
      item.isAction
          ? const prism.NavigationDockDestination(glyph: Glyph([]), label: '')
          : prism.NavigationDockDestination(glyph: item.glyph, label: item.label),
  ];

  static const _dockShadowRoom = 8.0;
  int _springBackTick = 0;

  // 将 4 个业务分支索引（0..3）映射到跳过中央槽位 2 的 5 槽底栏索引。
  int get _dockIndex =>
      widget.currentIndex >= 2 ? widget.currentIndex + 1 : widget.currentIndex;

  void _handleSelect(int slot) {
    // 槽位 2 为独立记账按钮；触发自增状态刷新以保持同一 Widget Key 弹性回弹原选中槽位。
    if (slot == 2) {
      widget.onQuickEntryTap();
      setState(() => _springBackTick += 1);
      return;
    }
    final branch = slot > 2 ? slot - 1 : slot;
    if (branch != widget.currentIndex) {
      widget.onSelectTab(branch);
    }
  }

  Widget _buildCenterButton({double size = 48}) => CenterQuickEntryButton(
        size: size,
        onTap: () => _handleSelect(2),
        onLongPress: widget.onQuickEntryLongPress,
      );

  @override
  Widget build(BuildContext context) {
    final resolution = OpticalGlassHost.resolve(context, widget.tierOverride);
    widget.onResolvedTier?.call(OpticalGlassHost.rendered(resolution));
    final still = OpticalTheme.motionOff(context);
    final liquid = widget.gpuRefractionEnabled &&
        resolution.effectiveTier == OpticalGlassTier.full &&
        prism.LiquidGlassScope.of(context) &&
        !OpticalTheme.plainSurfacesOf(context);
    final selectedSlot = _dockIndex;
    assert(_springBackTick >= 0);

    if (widget.embedded) {
      return prism.LiquidGlassScope(
        enabled: liquid && !still,
        quality: prism.LiquidGlassQuality.standard,
        child: SizedBox(
          height: 62,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 396,
              height: 62,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  prism.FloatingNavigationBar(
                    destinations: _destinations,
                    selectedIndex: selectedSlot,
                    onSelected: _handleSelect,
                  ),
                  _buildCenterButton(size: 44),
                ],
              ),
            ),
          ),
        ),
      );
    }

    const paneKey = ValueKey('floating_glass_dock_pane');
    final bottomPad = MediaQuery.paddingOf(context).bottom > 0
        ? MediaQuery.paddingOf(context).bottom + 8
        : 14.0;
    if (still) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad),
        child: OpticalGlassPane(
          key: paneKey,
          tierOverride: widget.tierOverride,
          padding: const EdgeInsets.all(4),
          borderRadius: BorderRadius.circular(28),
          child: StationaryDock(
            selectedSlot: selectedSlot,
            onSelectSlot: _handleSelect,
            onQuickEntryLongPress: widget.onQuickEntryLongPress,
          ),
        ),
      );
    }

    return prism.LiquidGlassScope(
      enabled: liquid,
      quality: prism.LiquidGlassQuality.standard,
      child: ConstrainedBox(
        key: paneKey,
        constraints: const BoxConstraints(maxWidth: 560),
        child: LayoutBuilder(
          builder: (context, box) {
            const barWidth = 396.0;
            const dockWidth = barWidth + 42;
            final barHeight = prism.NavigationDock.heightOf(context);
            final dockStack = Stack(
              clipBehavior: Clip.none,
              children: [
                prism.NavigationDock(
                  destinations: _destinations,
                  selectedIndex: selectedSlot,
                  onSelected: _handleSelect,
                ),
                Positioned(
                  top: _dockShadowRoom + (barHeight - 48.0) / 2,
                  left: 0,
                  right: 0,
                  child: Center(child: _buildCenterButton()),
                ),
              ],
            );

            // 宽度足够时使用完整折射底栏，中窄屏等比缩放，极窄屏退回静态玻璃底栏。
            if (box.maxWidth >= dockWidth) {
              return dockStack;
            }
            if (box.maxWidth >= 390) {
              return FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: dockWidth, child: dockStack),
              );
            }
            final edge = box.maxWidth < 334 ? 0.0 : 16.0;
            final width = box.maxWidth - 2 * edge;
            if (width < 251) {
              return Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, bottomPad),
                child: OpticalGlassPane(
                  tierOverride: widget.tierOverride,
                  padding: const EdgeInsets.all(4),
                  borderRadius: BorderRadius.circular(28),
                  child: StationaryDock(
                    selectedSlot: selectedSlot,
                    onSelectSlot: _handleSelect,
                    onQuickEntryLongPress: widget.onQuickEntryLongPress,
                  ),
                ),
              );
            }
            final scale = width / barWidth;
            final text = MediaQuery.textScalerOf(context).scale(10);
            return Padding(
              padding: EdgeInsets.fromLTRB(edge, 8, edge, bottomPad),
              child: RepaintBoundary(
                child: SizedBox(
                  width: width,
                  height: barHeight,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: barWidth,
                      height: barHeight / scale,
                      child: MediaQuery.withClampedTextScaling(
                        minScaleFactor: text / (10 * scale),
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            prism.FloatingNavigationBar(
                              destinations: _destinations,
                              selectedIndex: selectedSlot,
                              onSelected: _handleSelect,
                            ),
                            _buildCenterButton(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
