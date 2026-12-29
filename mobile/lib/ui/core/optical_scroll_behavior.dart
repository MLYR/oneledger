// OneLedger 全局滚动行为：禁用会推入 ImageFilterLayer 截断 prism_ui 背景采样的 Android 拉伸效果。
import 'package:material_ui/material_ui.dart';

/// 全局滚动行为：保留 `RefreshIndicator` 下拉刷新能力，同时移除 Android 默认拉伸滤镜。
///
/// Android Material 3 默认套用的 `StretchingOverscrollIndicator` 在下拉时会激活
/// `ImageFiltered(ImageFilterLayer)`，导致 `prism_ui` 的 `_LiquidGlassHostLayer` 将其视作
/// 离屏图层并中断壁纸背景采样，引起液态玻璃卡片/分段栏下拉瞬间闪烁变色。
class OneLedgerScrollBehavior extends MaterialScrollBehavior {
  const OneLedgerScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
