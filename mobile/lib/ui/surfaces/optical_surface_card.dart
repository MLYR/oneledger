// 光学玻璃卡片与折叠信息条：全站非弹窗卡片统一单层透明度，弹窗保持高不透明磨砂防透字。
import 'dart:ui' show ImageFilter;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion_tokens.dart';
import '../motion/optical_breathing_rim.dart';
import '../motion/optical_transitions.dart';
import '../theme/optical_tokens.dart';

/// 光学焦点卡片共享单层裁切底材；普通列表不分配滤镜、不捕获纹理、不复制光场。
class OpticalSurfaceCard extends StatelessWidget {
  const OpticalSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius,
    this.emphasized = false,
    this.heroHighlight = false,
    this.highlighted = false,
    this.breathing = false,
    this.focused = false,
    this.flat = false,
    this.backgroundColor,
    this.hasBackdropArtwork = false,
    this.disableBackdropBlur = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? borderRadius;
  final bool emphasized;
  final bool heroHighlight;

  /// OneLedger 别名：等价于同时开启 [heroHighlight] 与 [emphasized]。
  final bool highlighted;

  /// 当用户主题开启呼吸描边时，为卡片外层包裹 [OpticalBreathingRim]。
  final bool breathing;
  final bool focused;

  /// 低浮雕内容分组：即使在色调背景上也保留清晰阅读底面，但无阴影、无滤镜与独立折射层。
  final bool flat;

  final Color? backgroundColor;
  final bool hasBackdropArtwork;

  /// 为 `true` 时在弹窗态强制暂停 `BackdropFilter` 采样并切换为加深实底（例如外层已聚焦备注输入时）。
  final bool disableBackdropBlur;
  final VoidCallback? onTap;

  static Color inkOnPlane(BuildContext context, Color preferred) {
    if (OpticalTheme.artworkOf(context) ||
        OpticalTheme.plainSurfacesOf(context)) {
      return inkOnCard(context, preferred);
    }
    return OpticalTheme.of(context).canvasInk(preferred);
  }

  /// 浅色壁纸平面文字柔和光晕：托起无卡片底托的标题、副标题与筛选文案，避免深色发丝吞字。
  static List<Shadow>? planeTextShadows(BuildContext context) {
    final theme = OpticalTheme.of(context);
    if (theme.isDark || OpticalTheme.plainSurfacesOf(context)) return null;
    if (!OpticalTheme.artworkOf(context, fallback: theme.hasWallpaper)) {
      return null;
    }
    return [
      Shadow(color: theme.surface.withValues(alpha: 0.80), blurRadius: 8),
    ];
  }

  // 按真实合成层堆栈校准前景文字对比度；壁纸位图内容任意，因此结合实际 scrim 的明暗极值兜底。
  static Color inkOnCard(
    BuildContext context,
    Color preferred, {
    bool hero = false,
  }) {
    final theme = OpticalTheme.of(context);
    final plain = OpticalTheme.plainSurfacesOf(context) ||
        OpticalTheme.isOverlayOf(context);
    if (plain) {
      return theme.cardInk(
        preferred,
        plain: true,
        art: false,
        hero: false,
        plates: false,
        frosted: false,
      );
    }
    final art = OpticalTheme.artworkOf(context, fallback: theme.hasWallpaper);
    // 非弹窗卡片已统一走单层 effectiveCardSurface，对比度按真实单层底色测算。
    return theme.cardInk(
      preferred,
      plain: false,
      art: art,
      hero: hero,
      plates: false,
      frosted: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final radius = borderRadius ?? theme.cardCornerRadius;
    final isOverlay = OpticalTheme.isOverlayOf(context);
    final plain = OpticalTheme.plainSurfacesOf(context);
    final art = OpticalTheme.artworkOf(context, fallback: hasBackdropArtwork);
    final effectiveEmphasized = emphasized || highlighted;
    // 弹窗与底部抽屉强制使用高不透明磨砂底面防止透字；
    // 全站非弹窗卡片（含焦点 Hero 卡）统一使用单层 effectiveCardSurface，与普通小卡透明度完全一致。
    final baseOverlay = backgroundColor ?? theme.effectiveOverlaySurface;
    final fill =
        backgroundColor ?? theme.effectiveCardSurface(hasBackdropArtwork: art);
    final corners = BorderRadius.circular(radius);
    final inner = Padding(padding: padding, child: child);
    final content = Material(
      type: MaterialType.transparency,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: corners,
              child: inner,
            )
          : inner,
    );
    Widget card = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(
          color: focused
              ? theme.focusRing
              : plain
              ? theme.controlBorder
              : isOverlay
              ? theme.text.withValues(alpha: theme.isDark ? 0.16 : 0.12)
              : effectiveEmphasized
              ? theme.signal.withValues(alpha: .36)
              : theme.text.withValues(
                  alpha: !theme.isDark && art
                      ? (flat ? .10 : .16)
                      : (flat ? .07 : .115),
                ),
          width: focused ? 2 : (isOverlay ? 1.0 : .8),
        ),
      ),
      child: ClipRRect(
        borderRadius: corners,
        // 弹窗将背景层拆为独立兄弟组件 _OverlayCardBackdrop，隔离 viewInsets 订阅，避免软键盘动画逐帧重建内容与 TextField。
        child: isOverlay
            ? Stack(
                fit: StackFit.passthrough,
                children: [
                  Positioned.fill(
                    child: _OverlayCardBackdrop(
                      baseFill: baseOverlay,
                      forceOpaque: disableBackdropBlur,
                    ),
                  ),
                  content,
                ],
              )
            : ColoredBox(
                color: plain ? Color.alphaBlend(fill, theme.surface) : fill,
                child: content,
              ),
      ),
    );
    if (isOverlay) {
      card = RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: theme.isDark ? 0.42 : 0.16),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: card,
        ),
      );
    }
    if (breathing && theme.breathingRim && !OpticalTheme.motionOff(context)) {
      card = OpticalBreathingRim(
        isRunning: true,
        accentColor: theme.telemetryGlow,
        staticBorderColor: theme.rimBorder,
        borderRadius: radius,
        reduceMotion: OpticalTheme.motionOff(context),
        child: card,
      );
    }
    return card;
  }
}

/// 弹窗卡片独立背景层：独占 `MediaQuery.viewInsetsOf` 订阅，软键盘开合时仅切换背景材质不重建兄弟内容与输入框。
class _OverlayCardBackdrop extends StatelessWidget {
  const _OverlayCardBackdrop({
    required this.baseFill,
    required this.forceOpaque,
  });

  final Color baseFill;
  final bool forceOpaque;

  @override
  Widget build(BuildContext context) {
    final imeOpen = forceOpaque || MediaQuery.viewInsetsOf(context).bottom > 0;
    if (imeOpen) {
      return ColoredBox(
        color: baseFill.withValues(alpha: (baseFill.a + 0.08).clamp(0.0, 0.98)),
      );
    }
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: ColoredBox(color: baseFill),
    );
  }
}

/// 用于参考说明的紧凑折叠条：即使详情折叠，标题栏仍保留当前状态摘要。
class OpticalDisclosure extends StatefulWidget {
  const OpticalDisclosure({
    super.key,
    required this.title,
    required this.detail,
    required this.icon,
    this.status,
    this.initiallyOpen = false,
    this.embedded = false,
  });
  final String title;
  final String detail;
  final IconData icon;
  final String? status;
  final bool initiallyOpen;
  final bool embedded;

  @override
  State<OpticalDisclosure> createState() => _OpticalDisclosureState();
}

class _OpticalDisclosureState extends State<OpticalDisclosure> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final ink = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final details = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 18, 16),
      child: Text(
        widget.detail,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: ink, height: 1.6),
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(theme.cardCornerRadius),
            focusColor: theme.focusRing.withValues(alpha: .24),
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                spacing: 12,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: _open ? theme.primaryContainer : theme.bubble,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 36,
                      child: Icon(
                        widget.icon,
                        size: 19,
                        color: _open
                            ? theme.primaryOnContainer
                            : theme.bubbleAccent,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 3,
                      children: [
                        Text(
                          widget.title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: theme.text,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                        ),
                        if (widget.status != null)
                          Text(
                            widget.status!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: ink),
                          ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? .5 : 0,
                    duration: OpticalMotion.resolveFeedback(context),
                    curve: OpticalMotion.standardCurve,
                    child: Icon(
                      LucideIcons.chevronDown,
                      color: ink,
                      size: 19,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        OpticalExpandable(expanded: _open, child: details),
      ],
    );
    if (widget.embedded) return body;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: OpticalSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: body,
      ),
    );
  }
}
