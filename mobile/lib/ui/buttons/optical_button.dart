// 统一光学玻璃按钮原语：提供 OpticalButton 与 OpticalIconAction，兼容独立单测且无需 prism.Theme 祖先。
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion_tokens.dart';
import '../theme/optical_tokens.dart';

/// 光学按钮视觉语义层级。
enum OpticalButtonVariant { primary, tonal, secondary, ghost, danger }

/// 光学按钮尺寸阶梯（高度严格收敛，避免挤压卡片与列表文字）。
enum OpticalButtonSize { xs, sm, md, lg }

/// 光学图标按钮视觉语义层级。
enum OpticalIconActionVariant { ghost, surface, tonal, danger }

/// 光学图标按钮尺寸阶梯。
enum OpticalIconActionSize { sm, md, lg }

/// 统一光学玻璃文本/图标按钮。
class OpticalButton extends StatefulWidget {
  const OpticalButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.variant = OpticalButtonVariant.primary,
    this.size = OpticalButtonSize.md,
    this.pill = false,
    this.expand = false,
    this.loading = false,
    this.muted = false,
    this.solidDanger = false,
    this.accentColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final OpticalButtonVariant variant;
  final OpticalButtonSize size;
  final bool pill;
  final bool expand;
  final bool loading;
  final bool muted;
  final bool solidDanger;
  final Color? accentColor;

  @override
  State<OpticalButton> createState() => _OpticalButtonState();
}

class _OpticalButtonState extends State<OpticalButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final disabled = widget.onPressed == null || widget.loading;
    final elastic = OpticalTheme.elasticOf(context) && !disabled;

    final (height, padH, fontSize, iconSize) = switch (widget.size) {
      OpticalButtonSize.xs => (30.0, 10.0, 11.5, 13.0),
      OpticalButtonSize.sm => (34.0, 12.0, 12.5, 14.0),
      OpticalButtonSize.md => (40.0, 15.0, 13.5, 15.5),
      OpticalButtonSize.lg => (44.0, 18.0, 14.5, 16.5),
    };

    final radius = widget.pill
        ? 999.0
        : switch (widget.size) {
            OpticalButtonSize.xs => 9.0,
            OpticalButtonSize.sm => 10.0,
            _ => theme.buttonRadius,
          };

    final (bg, fg, borderColor, borderWidth, splash) = _resolveColors(theme);
    final borderRadius = BorderRadius.circular(radius);

    final Widget? leading = widget.loading
        ? SizedBox(
            width: iconSize,
            height: iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: fg,
            ),
          )
        : (widget.icon != null ? Icon(widget.icon, size: iconSize, color: fg) : null);

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[
          leading,
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.15,
              fontWeight: widget.variant == OpticalButtonVariant.ghost
                  ? FontWeight.w600
                  : FontWeight.w600,
              color: fg,
            ),
          ),
        ),
        if (!widget.loading && widget.trailingIcon != null) ...[
          const SizedBox(width: 4),
          Icon(widget.trailingIcon, size: iconSize, color: fg),
        ],
      ],
    );

    final body = Opacity(
      opacity: disabled && !widget.loading ? 0.42 : 1.0,
      child: AnimatedScale(
        scale: elastic && _pressed ? 0.97 : 1.0,
        duration: OpticalMotion.resolveFeedback(context),
        curve: OpticalMotion.standardCurve,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: borderRadius,
            side: borderColor == null
                ? BorderSide.none
                : BorderSide(color: borderColor, width: borderWidth),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: borderRadius,
            splashColor: splash,
            highlightColor: splash.withValues(alpha: splash.a * 0.65),
            onHighlightChanged: disabled ? null : _setPressed,
            onTap: disabled
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    widget.onPressed?.call();
                  },
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: height,
                minWidth: widget.expand ? double.infinity : 0,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: padH, vertical: 4),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: !disabled,
      label: widget.label,
      excludeSemantics: true,
      child: widget.expand ? SizedBox(width: double.infinity, child: body) : body,
    );
  }

  (Color, Color, Color?, double, Color) _resolveColors(OpticalThemeData theme) {
    final accent = widget.accentColor;
    return switch (widget.variant) {
      OpticalButtonVariant.primary => (
          accent ?? theme.signal,
          accent != null
              ? Color(OpticalColorMath.onColorArgb(accent.toARGB32()))
              : theme.signalInk,
          Colors.white.withValues(alpha: theme.isDark ? 0.14 : 0.24),
          0.85,
          Colors.white.withValues(alpha: theme.isDark ? 0.16 : 0.22),
        ),
      OpticalButtonVariant.tonal => (
          accent != null
              ? accent.withValues(alpha: theme.isDark ? 0.20 : 0.14)
              : theme.primaryContainer.withValues(
                  alpha: theme.isDark ? 0.85 : 0.95,
                ),
          accent != null
              ? OpticalThemeData.legibleOn(
                  accent,
                  Color.alphaBlend(
                    accent.withValues(alpha: theme.isDark ? 0.20 : 0.14),
                    theme.surface,
                  ),
                )
              : theme.primaryOnContainer,
          (accent ?? theme.primary).withValues(alpha: 0.30),
          0.85,
          (accent ?? theme.primary).withValues(alpha: 0.14),
        ),
      OpticalButtonVariant.secondary => (
          theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.64 : 0.86),
          accent ?? theme.text,
          theme.rimBorder,
          0.9,
          theme.text.withValues(alpha: 0.08),
        ),
      OpticalButtonVariant.ghost => (
          Colors.transparent,
          accent ?? (widget.muted ? theme.textDim : theme.primaryOnSurface),
          null,
          0.0,
          (accent ?? theme.primary).withValues(alpha: 0.10),
        ),
      OpticalButtonVariant.danger => widget.solidDanger
          ? (
              theme.finance.danger,
              Color(OpticalColorMath.onColorArgb(theme.finance.danger.toARGB32())),
              Colors.white.withValues(alpha: 0.18),
              0.85,
              Colors.white.withValues(alpha: 0.18),
            )
          : (
              theme.finance.danger.withValues(alpha: theme.isDark ? 0.14 : 0.08),
              theme.finance.danger,
              theme.finance.danger.withValues(alpha: 0.38),
              0.85,
              theme.finance.danger.withValues(alpha: 0.14),
            ),
    };
  }
}

/// 统一紧凑光学图标按钮（替代 48×48 实心块默认 IconButton 与零散私有步进钮）。
class OpticalIconAction extends StatefulWidget {
  const OpticalIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.variant = OpticalIconActionVariant.ghost,
    this.size = OpticalIconActionSize.md,
    this.loading = false,
    this.circular = false,
    this.iconColor,
  });

  /// 弹窗/抽屉右上角标准关闭按钮。
  const OpticalIconAction.close({
    super.key,
    required this.onPressed,
    this.tooltip = '关闭',
    this.size = OpticalIconActionSize.md,
  })  : icon = LucideIcons.x,
        variant = OpticalIconActionVariant.ghost,
        loading = false,
        circular = true,
        iconColor = null;

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final OpticalIconActionVariant variant;
  final OpticalIconActionSize size;
  final bool loading;
  final bool circular;
  final Color? iconColor;

  @override
  State<OpticalIconAction> createState() => _OpticalIconActionState();
}

class _OpticalIconActionState extends State<OpticalIconAction> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final disabled = widget.onPressed == null || widget.loading;
    final elastic = OpticalTheme.elasticOf(context) && !disabled;

    final (boxSize, iconSize, radius) = switch (widget.size) {
      OpticalIconActionSize.sm => (30.0, 15.0, 9.0),
      OpticalIconActionSize.md => (34.0, 17.0, 10.0),
      OpticalIconActionSize.lg => (40.0, 19.0, 12.0),
    };

    final (bg, fg, borderColor, splash) = switch (widget.variant) {
      OpticalIconActionVariant.ghost => (
          Colors.transparent,
          widget.iconColor ?? theme.textDim,
          null,
          theme.text.withValues(alpha: 0.08),
        ),
      OpticalIconActionVariant.surface => (
          theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.64 : 0.86),
          widget.iconColor ?? theme.text,
          theme.rimBorder,
          theme.text.withValues(alpha: 0.08),
        ),
      OpticalIconActionVariant.tonal => (
          theme.primaryContainer.withValues(alpha: theme.isDark ? 0.85 : 0.95),
          widget.iconColor ?? theme.primaryOnContainer,
          theme.primary.withValues(alpha: 0.30),
          theme.primary.withValues(alpha: 0.14),
        ),
      OpticalIconActionVariant.danger => (
          Colors.transparent,
          widget.iconColor ?? theme.finance.danger,
          null,
          theme.finance.danger.withValues(alpha: 0.12),
        ),
    };

    final shape = widget.circular
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: borderColor == null
                ? BorderSide.none
                : BorderSide(color: borderColor, width: 0.85),
          );

    final finalShape = widget.circular && borderColor != null
        ? CircleBorder(side: BorderSide(color: borderColor, width: 0.85))
        : shape;

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: !disabled,
        label: widget.tooltip,
        excludeSemantics: true,
        child: Opacity(
          opacity: disabled && !widget.loading ? 0.38 : 1.0,
          child: AnimatedScale(
            scale: elastic && _pressed ? 0.92 : 1.0,
            duration: OpticalMotion.resolveFeedback(context),
            curve: OpticalMotion.standardCurve,
            child: Material(
              color: bg,
              shape: finalShape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: finalShape,
                splashColor: splash,
                highlightColor: splash.withValues(alpha: splash.a * 0.65),
                onHighlightChanged: disabled ? null : _setPressed,
                onTap: disabled
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        widget.onPressed?.call();
                      },
                child: SizedBox.square(
                  dimension: boxSize,
                  child: Center(
                    child: widget.loading
                        ? SizedBox(
                            width: iconSize - 1,
                            height: iconSize - 1,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: fg,
                            ),
                          )
                        : Icon(widget.icon, size: iconSize, color: fg),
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
