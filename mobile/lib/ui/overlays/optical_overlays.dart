// 光学玻璃弹窗与确认框：继承当前主题上下文、支持 Esc 关闭并恢复触发控件焦点。
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../buttons/optical_button.dart';
import '../motion/motion_tokens.dart';
import '../surfaces/optical_surface_card.dart';
import '../theme/optical_tokens.dart';

/// 底部抽屉安全留白（同时避开系统导航栏/手势条与软键盘，拆细订阅避免无关指标变更触发重建）。
double opticalSheetBottomPadding(BuildContext context, {double extra = 12}) {
  final viewInset = MediaQuery.viewInsetsOf(context).bottom;
  final viewPad = MediaQuery.viewPaddingOf(context).bottom;
  return math.max(viewInset, viewPad) + extra;
}

/// 在根导航器弹出光学玻璃底部抽屉（高于悬浮底栏、进慢退快并完整透传 OpticalTheme）。
Future<T?> showOpticalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final optical = OpticalTheme.of(context);
  final plain = OpticalTheme.plainSurfacesOf(context);
  final plates = OpticalTheme.platesOf(context);
  final frosted = OpticalTheme.frostedOf(context);
  final appReduce = OpticalTheme.appReduceMotionOf(context);
  final elastic = OpticalTheme.elasticOf(context);
  final artwork = OpticalTheme.artworkOf(context);
  final backdropMode = OpticalTheme.backdropModeOf(context);
  final wallpaperBlur = OpticalTheme.wallpaperBlurOf(context);
  final enterDuration = OpticalMotion.resolveSheetIn(context);
  final exitDuration = OpticalMotion.resolveSheetOut(context);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    sheetAnimationStyle: AnimationStyle(
      duration: enterDuration,
      reverseDuration: exitDuration,
    ),
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: optical.isDark ? 0.62 : 0.44),
    builder: (sheetCtx) => OpticalTheme(
      data: optical,
      preferPlainSurfaces: plain,
      plateTransmission: plates,
      frosted: frosted,
      reduceMotion: appReduce,
      elasticMotion: elastic,
      artworkVisible: artwork,
      backdropMode: backdropMode,
      wallpaperBlurSigma: wallpaperBlur,
      isOverlay: true,
      child: builder(sheetCtx),
    ),
  );
}

/// 弹出继承 [OpticalTheme] 的模态对话框（进慢退快缩放淡入、可选禁点遮罩/Esc/返回键并恢复焦点）。
Future<T?> showOpticalDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) async {
  final optical = OpticalTheme.of(context);
  final plain = OpticalTheme.plainSurfacesOf(context);
  final plates = OpticalTheme.platesOf(context);
  final frosted = OpticalTheme.frostedOf(context);
  final appReduce = OpticalTheme.appReduceMotionOf(context);
  final elastic = OpticalTheme.elasticOf(context);
  final allowSpatial = OpticalMotion.spatialAllowed(context);
  final enterDuration = OpticalMotion.resolveDialogIn(context);
  final exitDuration = OpticalMotion.resolveDialogOut(context);
  final artwork = OpticalTheme.artworkOf(context);
  final backdropMode = OpticalTheme.backdropModeOf(context);
  final wallpaperBlur = OpticalTheme.wallpaperBlurOf(context);
  final triggerFocus = FocusManager.instance.primaryFocus;
  final result = await Navigator.of(context, rootNavigator: true).push<T>(
    _OpticalDialogRoute<T>(
      barrierColor: Colors.black.withValues(alpha: optical.isDark ? 0.64 : 0.46),
      dismissible: barrierDismissible,
      enterDuration: enterDuration,
      exitDuration: exitDuration,
      allowSpatial: allowSpatial,
      pageBuilder: (dialogCtx) => OpticalTheme(
        data: optical,
        preferPlainSurfaces: plain,
        plateTransmission: plates,
        frosted: frosted,
        reduceMotion: appReduce,
        elasticMotion: elastic,
        artworkVisible: artwork,
        backdropMode: backdropMode,
        wallpaperBlurSigma: wallpaperBlur,
        isOverlay: true,
        child: OpticalDialogShell(
          dismissible: barrierDismissible,
          child: builder(dialogCtx),
        ),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (triggerFocus != null &&
        triggerFocus.context != null &&
        triggerFocus.canRequestFocus) {
      triggerFocus.requestFocus();
    }
  });
  return result;
}

/// 独立控制进/退时长的光学对话框路由（退场快于进场，减弱动效下去除缩放仅留淡切）。
class _OpticalDialogRoute<T> extends PopupRoute<T> {
  _OpticalDialogRoute({
    required Color barrierColor,
    required this.dismissible,
    required this.enterDuration,
    required this.exitDuration,
    required this.allowSpatial,
    required this.pageBuilder,
  }) : _barrierColor = barrierColor;

  final Color _barrierColor;
  final bool dismissible;
  final Duration enterDuration;
  final Duration exitDuration;
  final bool allowSpatial;
  final WidgetBuilder pageBuilder;

  @override
  Color get barrierColor => _barrierColor;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String get barrierLabel => '关闭弹窗';

  @override
  Duration get transitionDuration => enterDuration;

  @override
  Duration get reverseTransitionDuration => exitDuration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) =>
      pageBuilder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (enterDuration == Duration.zero) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: OpticalMotion.enterCurve,
      reverseCurve: OpticalMotion.exitCurve,
    );
    if (!allowSpatial) {
      return FadeTransition(opacity: curved, child: child);
    }
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}

/// 弹窗键盘快捷键外壳：可关闭态将 Escape 键映射为 `DismissIntent`，强制弹窗禁用返回与 Escape。
class OpticalDialogShell extends StatelessWidget {
  const OpticalDialogShell({
    super.key,
    required this.child,
    this.onDismiss,
    this.dismissible = true,
  });

  final Widget child;
  final VoidCallback? onDismiss;
  final bool dismissible;

  @override
  Widget build(BuildContext context) {
    if (!dismissible) {
      return PopScope(
        canPop: false,
        child: FocusScope(autofocus: true, child: child),
      );
    }
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              if (onDismiss != null) {
                onDismiss!();
              } else {
                Navigator.of(context).maybePop();
              }
              return null;
            },
          ),
        },
        child: FocusScope(autofocus: true, child: child),
      ),
    );
  }
}

/// 高对比度光学玻璃确认对话框。
class OpticalConfirmDialog extends StatelessWidget {
  const OpticalConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = '确认',
    this.cancelLabel = '取消',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = '确认',
    String cancelLabel = '取消',
    bool destructive = false,
  }) {
    return showOpticalDialog<String>(
      context: context,
      builder: (_) => OpticalConfirmDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          emphasized: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: theme.text,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: OpticalSurfaceCard.inkOnCard(
                        context,
                        theme.textDim,
                        hero: true,
                      ),
                    ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OpticalButton(
                    label: cancelLabel,
                    variant: OpticalButtonVariant.ghost,
                    size: OpticalButtonSize.md,
                    muted: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  OpticalButton(
                    label: confirmLabel,
                    variant: destructive
                        ? OpticalButtonVariant.danger
                        : OpticalButtonVariant.primary,
                    size: OpticalButtonSize.md,
                    solidDanger: destructive,
                    onPressed: () => Navigator.of(context).pop('confirmed'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
