// 极速记账独立贴键悬浮输入条：独占 `MediaQuery.viewInsetsOf` 订阅，仅通过 GPU 位移贴合系统输入法上沿。
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/optical_theme.dart';

/// 将记一笔输入条与底层分类底板解耦的独立贴键容器。
///
/// 软键盘弹起/收起动画期间仅执行 `Transform.translate`（零重排、不卸载重建 `child` 内的 `TextField`），
/// 并在贴键上抬后于底边下方铺设实底延伸裙边，消除合成帧偏差导致的 1px 露缝撕裂感。
class QuickEntryImeInputTray extends StatefulWidget {
  const QuickEntryImeInputTray({
    super.key,
    required this.restingBottom,
    required this.restingHorizontalPadding,
    required this.maxLift,
    required this.noteFocused,
    required this.onImeDismissed,
    required this.child,
  });

  /// 静止态输入条底边距屏幕底部距离（包含安全区、外留白与自绘键盘高度）。
  final double restingBottom;

  /// 静止态输入条左右水平内边距，用于与底层卡片托盘像素级重合。
  final double restingHorizontalPadding;

  /// 允许的最大上抬距离，防止极矮屏越出顶部命中区域。
  final double maxLift;

  /// 备注输入框当前是否持有焦点。
  final bool noteFocused;

  /// 系统输入法被手势或系统收起键压回 0 时触发的失焦回调。
  final VoidCallback onImeDismissed;

  /// 外部构建好的输入条（通常已包 `RepaintBoundary`），动画帧内复用同一实例不重建 `TextField`。
  final Widget child;

  @override
  State<QuickEntryImeInputTray> createState() => _QuickEntryImeInputTrayState();
}

class _QuickEntryImeInputTrayState extends State<QuickEntryImeInputTray> {
  bool _imeWasVisible = false;
  bool _dismissQueued = false;

  void _syncImeDismissState(double viewInset) {
    if (viewInset > 48) {
      _imeWasVisible = true;
      _dismissQueued = false;
    } else if (_imeWasVisible && viewInset == 0 && widget.noteFocused) {
      _imeWasVisible = false;
      if (!_dismissQueued) {
        _dismissQueued = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _dismissQueued = false;
          if (mounted && widget.noteFocused) {
            widget.onImeDismissed();
          }
        });
      }
    } else if (!widget.noteFocused && viewInset == 0) {
      _imeWasVisible = false;
      _dismissQueued = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final viewInset = MediaQuery.viewInsetsOf(context).bottom;
    _syncImeDismissState(viewInset);

    final rawLift = math.max(0.0, viewInset - widget.restingBottom);
    final lift = rawLift.clamp(0.0, widget.maxLift);
    final imeActive = widget.noteFocused || viewInset > 0;
    // 贴键上抬时在底边下方延长实底裙边（位于系统输入法窗口下层），遮住高速滚动时的偶发露缝。
    final bleedHeight = lift > 0 ? math.min(viewInset, 48.0) : 0.0;
    final dockBg = theme.surface;
    final hPad = imeActive ? 12.0 : widget.restingHorizontalPadding;

    // 严禁在 imeActive 切换时增减 widget.child 祖先层级，保持 TextField 与 EditableText 引用恒定。
    return Transform.translate(
      key: const ValueKey('quick_entry_ime_tray'),
      offset: Offset(0, -lift),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (bleedHeight > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: -bleedHeight,
              height: bleedHeight,
              child: IgnorePointer(
                child: ColoredBox(color: dockBg),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: imeActive ? dockBg : Colors.transparent,
              border: imeActive
                  ? Border(
                      top: BorderSide(color: theme.rimBorder, width: 0.9),
                    )
                  : null,
              boxShadow: imeActive
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: theme.isDark ? 0.32 : 0.10,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, -4),
                      ),
                    ]
                  : null,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 8),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

/// 记一笔底板与悬浮输入条共享的静止几何常数（避免两处硬编码漂移）。
abstract final class QuickEntrySheetGeometry {
  static const double outerHorizontal = 8.0;
  static const double outerBottomExtra = 8.0;
  static const double cardPadH = 12.0;
  static const double cardPadTop = 8.0;
  static const double cardPadBottom = 10.0;
  static const double trayPad = 8.0;
  static const double trayBorder = 0.8;

  /// `QuickEntryKeypad` 固定高度：`4 * 48 + 3 * 7 = 213dp`。
  static const double keypadHeight = 213.0;

  static double outerBottom(double viewPadBottom) =>
      viewPadBottom + outerBottomExtra;

  static double restingBottom(double viewPadBottom) =>
      outerBottom(viewPadBottom) +
      cardPadBottom +
      trayBorder +
      trayPad +
      keypadHeight;

  static const double restingHorizontal =
      outerHorizontal + cardPadH + trayBorder + trayPad;

  static const EdgeInsets cardPadding =
      EdgeInsets.fromLTRB(cardPadH, cardPadTop, cardPadH, cardPadBottom);

  static EdgeInsets outerPadding(double viewPadBottom) =>
      EdgeInsets.fromLTRB(outerHorizontal, 0, outerHorizontal, outerBottom(viewPadBottom));
}

/// 聚焦备注输入时覆盖在固定分类与键盘底板上的半透明暗化遮罩（点击立即收起输入法而不关闭抽屉）。
class QuickEntryImeScrim extends StatelessWidget {
  const QuickEntryImeScrim({
    super.key,
    required this.visible,
    required this.borderRadius,
    required this.onDismiss,
  });

  final bool visible;
  final double borderRadius;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: GestureDetector(
            key: const ValueKey('quick_entry_ime_scrim'),
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 140),
              opacity: visible ? 1.0 : 0.0,
              child: ColoredBox(
                color: Colors.black.withValues(
                  alpha: theme.isDark ? 0.54 : 0.42,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部固定键盘托盘外壳（顶部预留与悬浮输入条严格等高的占位槽，键盘永久挂载避免重排）。
class QuickEntryKeypadTray extends StatelessWidget {
  const QuickEntryKeypadTray({
    super.key,
    required this.inputSlotHeight,
    required this.keypad,
  });

  final double inputSlotHeight;
  final Widget keypad;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(QuickEntrySheetGeometry.trayPad),
      decoration: BoxDecoration(
        // 底部键盘托盘跟随弹出层不透明度按比例缩放，防止低透明设定下显得过实。
        color: theme.surface.withValues(
          alpha: (theme.overlayOpacityPercent / 100.0 * 0.65).clamp(0.10, 0.72),
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.rimBorder,
          width: QuickEntrySheetGeometry.trayBorder,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 与顶层悬浮输入条等高的静止占位槽，保证收起键盘时布局严丝合缝。
          SizedBox(height: inputSlotHeight),
          const SizedBox(height: 8),
          keypad,
        ],
      ),
    );
  }
}

/// 记一笔底板顶部居中拖拽手柄条。
class QuickEntryDragHandle extends StatelessWidget {
  const QuickEntryDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: theme.textDim.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
