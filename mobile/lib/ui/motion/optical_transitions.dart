// 原生 Flutter 连续性过渡原语：方向感知 Shared-Axis、原地 Fade-Through 与同步折叠容器。
import 'package:flutter/widgets.dart';

import 'motion_tokens.dart';

/// 方向感知的同级子页切换器（Material 3 Shared-Axis 轻量短距版本）。
///
/// 配合顶部 `TravelingGlassTabs` 使用：索引增大时新页从右侧微滑淡入，减小时从左侧微滑淡入；
/// 在应用内“减少动效”下自动去除横向位移、保留 120ms 柔和淡切；系统禁用动画时直出零开销。
class OpticalAxisSwitcher extends StatefulWidget {
  const OpticalAxisSwitcher({
    super.key,
    required this.index,
    required this.child,
    this.slideFraction = 0.045,
    this.alignment = Alignment.topCenter,
  });

  final int index;
  final Widget child;

  /// 水平位移占容器宽度的比例（默认 4.5%，在 390dp 手机上约 17.5dp，轻快不眩晕）。
  final double slideFraction;
  final AlignmentGeometry alignment;

  @override
  State<OpticalAxisSwitcher> createState() => _OpticalAxisSwitcherState();
}

class _OpticalAxisSwitcherState extends State<OpticalAxisSwitcher> {
  late int _lastIndex;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    // 显式在 initState 锁定初始槽位，防止 late 懒求值在首次切 Tab 时误判方向。
    _lastIndex = widget.index;
  }

  @override
  void didUpdateWidget(covariant OpticalAxisSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != _lastIndex) {
      _direction = widget.index >= _lastIndex ? 1 : -1;
      _lastIndex = widget.index;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tier = OpticalMotion.tierOf(context);
    final keyedChild = KeyedSubtree(
      key: ValueKey<int>(widget.index),
      child: widget.child,
    );
    if (tier == OpticalMotionTier.off) return keyedChild;

    final allowSpatial = OpticalMotion.spatialAllowed(context);
    final currentKey = ValueKey<int>(widget.index);

    return ClipRect(
      child: AnimatedSwitcher(
        duration: OpticalMotion.resolveAxisIn(context),
        reverseDuration: OpticalMotion.resolveAxisOut(context),
        switchInCurve: OpticalMotion.enterCurve,
        switchOutCurve: OpticalMotion.exitCurve,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: widget.alignment,
          children: [
            ...previousChildren,
            ?currentChild,
          ],
        ),
        transitionBuilder: (child, animation) {
          if (!allowSpatial) {
            return FadeTransition(opacity: animation, child: child);
          }
          final incoming = child.key == currentKey;
          final beginOffset = incoming
              ? Offset(widget.slideFraction * _direction, 0)
              : Offset(-widget.slideFraction * _direction, 0);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: beginOffset,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: keyedChild,
      ),
    );
  }
}

/// 原地 Fade-Through 过渡器（用于日历↔曲线切换、骨架屏→实数据衔接，避免与横向手势冲突）。
///
/// 正常模式下以 0.985 极轻缩放配合交叉淡入；“减少动效”下自动去除缩放仅留 120ms 淡切；
/// 系统禁用动画时直接返回子组件。
class OpticalFadeThrough extends StatelessWidget {
  const OpticalFadeThrough({
    super.key,
    required this.contentKey,
    required this.child,
    this.scaleBegin = 0.985,
    this.alignment = Alignment.topCenter,
  });

  final Key contentKey;
  final Widget child;
  final double scaleBegin;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final tier = OpticalMotion.tierOf(context);
    final keyedChild = KeyedSubtree(key: contentKey, child: child);
    if (tier == OpticalMotionTier.off) return keyedChild;

    final allowSpatial = OpticalMotion.spatialAllowed(context);

    return AnimatedSwitcher(
      duration: OpticalMotion.resolveState(context),
      reverseDuration: OpticalMotion.resolveDuration(
        context,
        const Duration(milliseconds: 145),
      ),
      switchInCurve: OpticalMotion.enterCurve,
      switchOutCurve: OpticalMotion.exitCurve,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: alignment,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      transitionBuilder: (child, animation) {
        if (!allowSpatial) {
          return FadeTransition(opacity: animation, child: child);
        }
        final incoming = child.key == contentKey;
        if (!incoming) {
          return FadeTransition(opacity: animation, child: child);
        }
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: scaleBegin, end: 1.0).animate(animation),
            alignment: Alignment.topCenter,
            child: child,
          ),
        );
      },
      child: keyedChild,
    );
  }
}

/// 手风琴折叠容器（与标题箭头旋转同步展开/收起，收起态卸载内容子树杜绝隐藏点击穿透）。
class OpticalExpandable extends StatelessWidget {
  const OpticalExpandable({
    super.key,
    required this.expanded,
    required this.child,
  });

  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tier = OpticalMotion.tierOf(context);
    final body = expanded
        ? KeyedSubtree(key: const ValueKey('opt_exp_open'), child: child)
        : const SizedBox.shrink(key: ValueKey('opt_exp_closed'));

    if (tier == OpticalMotionTier.off) return body;

    if (!OpticalMotion.spatialAllowed(context)) {
      return AnimatedSwitcher(
        duration: OpticalMotion.reducedFade,
        switchInCurve: OpticalMotion.standardCurve,
        switchOutCurve: OpticalMotion.exitCurve,
        child: body,
      );
    }

    return ClipRect(
      child: AnimatedSize(
        duration: OpticalMotion.state,
        reverseDuration: OpticalMotion.axisOut,
        curve: OpticalMotion.enterCurve,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: OpticalMotion.feedback,
          switchInCurve: OpticalMotion.standardCurve,
          switchOutCurve: OpticalMotion.exitCurve,
          child: body,
        ),
      ),
    );
  }
}
