// 光学玻璃弹窗与确认框：继承当前主题上下文、支持 Esc 关闭并恢复触发控件焦点。
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../surfaces/optical_surface_card.dart';
import '../theme/optical_tokens.dart';

/// 底部抽屉安全留白（同时避开系统导航栏/手势条与软键盘）。
double opticalSheetBottomPadding(BuildContext context, {double extra = 12}) {
  final mq = MediaQuery.of(context);
  return math.max(mq.viewInsets.bottom, mq.viewPadding.bottom) + extra;
}

/// 在根导航器弹出光学玻璃底部抽屉（高于悬浮底栏并完整透传 OpticalTheme）。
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
  final motionOff = OpticalTheme.motionOff(context);
  final artwork = OpticalTheme.artworkOf(context);
  final backdropMode = OpticalTheme.backdropModeOf(context);
  final wallpaperBlur = OpticalTheme.wallpaperBlurOf(context);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: optical.isDark ? 0.62 : 0.44),
    builder: (sheetCtx) => OpticalTheme(
      data: optical,
      preferPlainSurfaces: plain,
      plateTransmission: plates,
      frosted: frosted,
      reduceMotion: motionOff,
      artworkVisible: artwork,
      backdropMode: backdropMode,
      wallpaperBlurSigma: wallpaperBlur,
      isOverlay: true,
      child: builder(sheetCtx),
    ),
  );
}

/// 弹出继承 [OpticalTheme] 的模态对话框，支持 Esc 键关闭并在退出后恢复触发控件焦点。
Future<T?> showOpticalDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) async {
  final optical = OpticalTheme.of(context);
  final plain = OpticalTheme.plainSurfacesOf(context);
  final plates = OpticalTheme.platesOf(context);
  final frosted = OpticalTheme.frostedOf(context);
  final motionOff = OpticalTheme.motionOff(context);
  final artwork = OpticalTheme.artworkOf(context);
  final backdropMode = OpticalTheme.backdropModeOf(context);
  final wallpaperBlur = OpticalTheme.wallpaperBlurOf(context);
  final triggerFocus = FocusManager.instance.primaryFocus;
  final result = await showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: optical.isDark ? 0.64 : 0.46),
    builder: (dialogCtx) => OpticalTheme(
      data: optical,
      preferPlainSurfaces: plain,
      plateTransmission: plates,
      frosted: frosted,
      reduceMotion: motionOff,
      artworkVisible: artwork,
      backdropMode: backdropMode,
      wallpaperBlurSigma: wallpaperBlur,
      isOverlay: true,
      child: OpticalDialogShell(child: builder(dialogCtx)),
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

/// 弹窗键盘快捷键外壳：将 Escape 键映射为 `DismissIntent`。
class OpticalDialogShell extends StatelessWidget {
  const OpticalDialogShell({super.key, required this.child, this.onDismiss});

  final Widget child;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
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
                  prism.TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: prism.ButtonStyle.from(
                      foregroundColor: theme.textDim,
                      minimumSize: const Size(64, 44),
                    ),
                    child: Text(cancelLabel),
                  ),
                  const SizedBox(width: 8),
                  prism.FilledButton(
                    onPressed: () => Navigator.of(context).pop('confirmed'),
                    style: prism.ButtonStyle.from(
                      backgroundColor:
                          destructive ? theme.statusError : theme.primary,
                      foregroundColor: theme.onPrimary,
                      minimumSize: const Size(72, 44),
                    ),
                    child: Text(confirmLabel),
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
