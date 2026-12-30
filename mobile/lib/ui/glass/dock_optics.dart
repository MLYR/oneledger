// 共享 `prism_ui` 底栏的液态玻璃胶囊与折射透镜 Shader 材质契约。
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/hct/hct.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/optical_tokens.dart';
import 'optical_glass_host.dart';

/// 复用 `prism_ui` 浮动底栏的胶囊与透镜材质契约。
/// 原生底栏私有透镜绑定了图标+文案与抬手跳转语义；此处仅共享其 pill/lens Shader，
/// 避免给设置项手势误加导航语义、惯性抛甩或重复挂载第二套玻璃宿主。
class DockOptics {
  DockOptics._(
    this.colors,
    this.liquid,
    this.plain,
    this.theme,
    this.isOverlay,
    this.artwork,
  );

  static final Map<Record, DockOptics> _cache = <Record, DockOptics>{};

  factory DockOptics.of(BuildContext context, {required bool enabled}) {
    final theme = OpticalTheme.of(context);
    final plain = OpticalTheme.plainSurfacesOf(context);
    final isOverlay = OpticalTheme.isOverlayOf(context);
    final artwork = OpticalTheme.artworkOf(context, fallback: theme.hasWallpaper);
    final liquid =
        enabled &&
        OpticalTheme.brilliantOf(context) &&
        !OpticalTheme.motionOff(context) &&
        prism.LiquidGlassScope.of(context) &&
        !OpticalGlassGroup.isNested(context) &&
        !OpticalGlassHost.usesFrost(context);
    final colors = prism.Theme.of(context).colorScheme;
    final key = (
      colors.brightness,
      colors.primary.toARGB32(),
      colors.onPrimary.toARGB32(),
      colors.secondary.toARGB32(),
      colors.surface.toARGB32(),
      colors.surfaceBright.toARGB32(),
      colors.surfaceContainerLowest.toARGB32(),
      colors.surfaceContainerLow.toARGB32(),
      colors.surfaceContainer.toARGB32(),
      colors.surfaceContainerHigh.toARGB32(),
      colors.surfaceContainerHighest.toARGB32(),
      colors.onSurfaceVariant.toARGB32(),
      colors.shadow.toARGB32(),
      theme.bubble.toARGB32(),
      theme.bubbleInk.toARGB32(),
      theme.surfaceOpacityPercent,
      theme.backdropScrimAlpha,
      theme.isDark,
      liquid,
      plain,
      isOverlay,
      artwork,
    );
    final cached = _cache[key];
    if (cached != null) return cached;
    if (_cache.length >= 16) _cache.clear();
    return _cache[key] = DockOptics._(
      colors,
      liquid,
      plain,
      theme,
      isOverlay,
      artwork,
    );
  }

  final prism.ColorScheme colors;
  final bool liquid, plain, isOverlay, artwork;
  final OpticalThemeData theme;

  static const padding = 4.0;
  static const growth = 8.0;
  static const liftTime = Duration(milliseconds: 250);
  static const travelTime = Duration(milliseconds: 400);
  static final travel = _DockSpring(travelTime, .15);
  static final lift = _DockSpring(liftTime, 0);

  late final _level = prism.SurfaceLevel.floatingOf(colors);
  late final _lens = prism.LiquidGlassStyle.lens(colors);
  late final Color _platter = _selectionColor();

  Color _selectionColor() {
    if (plain) return colors.primary;
    if (!liquid) return _level.next.colorOf(colors);
    final secondary = Hct.fromInt(colors.secondary.toARGB32());
    final tone = colors.brightness == Brightness.dark ? 4.0 : 90.0;
    return Color(Hct.from(secondary.hue, secondary.chroma, tone).toInt())
        .withValues(alpha: .85);
  }

  /// 切换栏轨道填充色：非弹窗态与普通小卡完全一致，不再叠硬编码 48% 雾面玻璃。
  Color get _railFill {
    if (isOverlay) {
      return theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.55 : 0.75);
    }
    final cardFill = theme.effectiveCardSurface(hasBackdropArtwork: artwork);
    return plain ? Color.alphaBlend(cardFill, theme.surface) : cardFill;
  }

  late final Color _track = Color.alphaBlend(_railFill, theme.background);
  late final Color outsideInk = plain
      ? theme.bubbleInk
      : theme.cardInk(
          colors.onSurfaceVariant,
          plain: false,
          art: artwork,
          hero: false,
          plates: false,
          frosted: false,
        );
  // 仅修正低对比度强调色并锁定明暗极性：小号标签文案在浅色壁纸上也保持清晰锐利。
  late final Color selectedInk = plain
      ? colors.onPrimary
      : OpticalThemeData.legibleOn(
          colors.primary,
          Color.alphaBlend(_platter, _track),
          minimum: 5,
          toward:
              theme.isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
        );
  late final Color liftedInk = _liftedInk();

  Color _liftedInk() {
    final gain = prism.LiquidGlassStyle.lensContent(colors).brightness;
    final c = selectedInk;
    return Color.from(
      alpha: c.a,
      red: math.min(c.r * gain, 1),
      green: math.min(c.g * gain, 1),
      blue: math.min(c.b * gain, 1),
    );
  }

  Widget rail(Offset center, double lift) {
    // 切换栏轨道统一走单层透明底面 + 细描边，与页面普通小卡视觉透明度严格保持一致。
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: StadiumBorder(
          side: BorderSide(
            color: plain
                ? theme.controlBorder
                : theme.text.withValues(alpha: .115),
            width: .8,
          ),
        ),
        color: _railFill,
      ),
    );
  }

  /// 渲染滑块/标签的折射透镜标记；Shader 必须透视真实轨道而非不透明主色块，阴影置于裁切外层。
  Widget marker(double lift, {Key? key, required Widget child}) {
    final raised = liquid && lift > 0;
    return DecoratedBox(
      key: key,
      decoration: ShapeDecoration(
        shape: prism.AppShape.full,
        color: raised
            ? _platter.withValues(alpha: _platter.a * (1 - lift))
            : _platter,
      ),
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          if (raised)
            prism.LiquidGlassGroup(
              child: prism.LiquidGlass(
                key: const ValueKey('dock_control_lens'),
                style: _lens.scale(lift),
                shadows: [
                  BoxShadow(
                    color: colors.shadow.withValues(
                      alpha: .055 * (theme.isDark ? 3 : 1) * lift,
                    ),
                    blurRadius: 5,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
            ),
          child,
        ],
      ),
    );
  }
}

/// 在有界隐式时钟上复用与底栏一致的物理弹簧曲线；手指拖拽时直接绕过时钟避免滞后。
class _DockSpring extends Curve {
  _DockSpring(Duration duration, double bounce)
    : seconds = duration.inMicroseconds / Duration.microsecondsPerSecond,
      simulation = SpringSimulation(
        SpringDescription.withDurationAndBounce(
          duration: duration,
          bounce: bounce,
        ),
        0,
        1,
        0,
      );

  final double seconds;
  final SpringSimulation simulation;

  @override
  double transformInternal(double t) => simulation.x(t * seconds);
}
