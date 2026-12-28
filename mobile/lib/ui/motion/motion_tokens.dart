// 移动端统一动效 Token 与分级无障碍降级策略（遵循 Impeccable Operate + Native 规范）。
import 'package:flutter/widgets.dart';

import '../theme/optical_theme.dart';

/// 全局动效运行档位：将“弹性物理”“应用内减少动效”与“系统移除动画”彻底解耦。
enum OpticalMotionTier {
  /// 全功能：允许物理弹性按压、弹簧过冲、方向滑切与核心金额滚动。
  full,

  /// 平滑无弹性：保留方向滑切、展开与金额滚动，仅去除弹簧过冲与弹性按压。
  calm,

  /// 分级减弱动效（应用内开关）：停用所有位移/滚动/循环帧并降级底栏，保留 120ms 柔和淡切维持状态可感知性。
  reduced,

  /// 零动画帧（系统 `MediaQuery.disableAnimations` 开启）：全站严格退回 `Duration.zero`。
  off,
}

/// OneLedger 移动端统一动效时长、曲线与降级解析器（SSOT）。
///
/// 规则口径：
/// - 即时微反馈 130ms；常规状态与日历/曲线切换 200ms；同级 Tab 滑切 220ms（退场 160ms）；
/// - 弹层/弹窗退场快于进场（Dialog 260/170ms、BottomSheet 300/200ms）；
/// - 核心金额平滑滚动 320ms（唯一高光动效）；
/// - 默认指数减速曲线 `Cubic(0.16, 1.0, 0.3, 1.0)`，杜绝线性生硬感与滥用弹跳。
abstract final class OpticalMotion {
  /// 即时反馈时长（胶囊选中、折叠箭头旋转、轻量徽标切换）。
  static const Duration feedback = Duration(milliseconds: 130);

  /// 常规状态与原地视图切换时长（日历↔曲线、骨架屏→实数据、周块展开）。
  static const Duration state = Duration(milliseconds: 200);

  /// 同级 Tab 方向感知 Shared-Axis 进场时长。
  static const Duration axisIn = Duration(milliseconds: 220);

  /// 同级 Tab 方向感知 Shared-Axis 退场时长（快于进场，减少拖泥带水）。
  static const Duration axisOut = Duration(milliseconds: 160);

  /// 模态对话框进/退时长（退快于进）。
  static const Duration dialogIn = Duration(milliseconds: 260);
  static const Duration dialogOut = Duration(milliseconds: 170);

  /// 底部抽屉进/退时长（退快于进）。
  static const Duration sheetIn = Duration(milliseconds: 300);
  static const Duration sheetOut = Duration(milliseconds: 200);

  /// 全站唯一高光动效：总览与顶部主 KPI 核心金额平滑滚动时长。
  static const Duration rolling = Duration(milliseconds: 320);

  /// 应用内“减少动效”保留的极短柔和淡切时长（移除位移后仍保留状态变化感知）。
  static const Duration reducedFade = Duration(milliseconds: 120);

  /// 自信落位的自然指数减速曲线（进场 / 滑切 / 金额滚动）。
  static const Curve enterCurve = Cubic(0.16, 1.0, 0.3, 1.0);

  /// 干脆收尾曲线（退场 / 遮罩关闭）。
  static const Curve exitCurve = Cubic(0.4, 0.0, 1.0, 1.0);

  /// 通用轻量状态过渡曲线（微反馈 / 折叠箭头 / 胶囊色变）。
  static const Curve standardCurve = Curves.easeOutCubic;

  /// 解析当前上下文生效的动效档位。
  static OpticalMotionTier tierOf(BuildContext context) {
    if (OpticalTheme.systemDisableAnimationsOf(context)) {
      return OpticalMotionTier.off;
    }
    if (OpticalTheme.appReduceMotionOf(context)) {
      return OpticalMotionTier.reduced;
    }
    return OpticalTheme.elasticOf(context)
        ? OpticalMotionTier.full
        : OpticalMotionTier.calm;
  }

  /// 是否允许物理弹性按压与弹簧过冲（仅 `full` 档允许）。
  static bool elasticAllowed(BuildContext context) =>
      tierOf(context) == OpticalMotionTier.full;

  /// 是否允许空间位移、高度缩放与金额滚动（`full` / `calm` 档允许；`reduced` / `off` 档禁用）。
  static bool spatialAllowed(BuildContext context) {
    final tier = tierOf(context);
    return tier == OpticalMotionTier.full || tier == OpticalMotionTier.calm;
  }

  /// 按当前档位解析实际运行时长：
  /// - `off`：严格 `Duration.zero`；
  /// - `reduced`：默认退回 [reducedFade]（或调用方指定的 [reduced]）；
  /// - `full` / `calm`：返回 [normal]。
  static Duration resolveDuration(
    BuildContext context,
    Duration normal, {
    Duration? reduced,
  }) {
    return switch (tierOf(context)) {
      OpticalMotionTier.off => Duration.zero,
      OpticalMotionTier.reduced => reduced ?? reducedFade,
      OpticalMotionTier.full || OpticalMotionTier.calm => normal,
    };
  }

  static Duration resolveFeedback(BuildContext context) =>
      resolveDuration(context, feedback, reduced: reducedFade);

  static Duration resolveState(BuildContext context) =>
      resolveDuration(context, state, reduced: reducedFade);

  static Duration resolveAxisIn(BuildContext context) =>
      resolveDuration(context, axisIn, reduced: reducedFade);

  static Duration resolveAxisOut(BuildContext context) =>
      resolveDuration(context, axisOut, reduced: reducedFade);

  static Duration resolveDialogIn(BuildContext context) =>
      resolveDuration(context, dialogIn, reduced: reducedFade);

  static Duration resolveDialogOut(BuildContext context) =>
      resolveDuration(context, dialogOut, reduced: reducedFade);

  static Duration resolveSheetIn(BuildContext context) =>
      resolveDuration(context, sheetIn, reduced: reducedFade);

  static Duration resolveSheetOut(BuildContext context) =>
      resolveDuration(context, sheetOut, reduced: reducedFade);

  static Duration resolveRolling(BuildContext context) =>
      spatialAllowed(context) ? rolling : Duration.zero;
}
