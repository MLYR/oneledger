// 自动检查更新提示弹窗与决策逻辑：支持稍后再说、持久化忽略版本与强制更新禁关闭。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/brand/oneledger_brand_mark.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import 'app_update_controller.dart';
import 'app_update_models.dart';

/// 持久化已忽略更新版本号（`versionCode`）的 SharedPreferences 键。
const String kDismissedUpdateVersionCodeKey =
    'ol_update_dismissed_version_code';

/// 是否启用启动/回前台自动静默检查更新（组件测试可 override 控制）。
final autoUpdateCheckEnabledProvider = Provider<bool>((ref) => true);

/// 更新提示弹窗用户动作。
enum AppUpdatePromptAction { updateNow, later, skipVersion }

/// 判断当前更新状态是否应当自动弹出提示对话框（纯函数，便于单测验证）。
bool shouldPromptAppUpdate({
  required AppUpdateState state,
  required int? promptedVersionCode,
  required int? dismissedVersionCode,
}) {
  final remote = state.remote;
  if (!state.hasUpdate || remote == null) return false;
  final eligibleStatus = state.status == AppUpdateStatus.available ||
      state.status == AppUpdateStatus.paused ||
      state.status == AppUpdateStatus.readyToInstall;
  if (!eligibleStatus) return false;
  final code = remote.versionCode;
  // 本次会话已对该版本弹过一次，避免来回切换或重复通知反复打扰。
  if (promptedVersionCode == code) return false;
  // 强制更新穿透本地忽略记录；非强制更新仅在高于已忽略构建号时恢复提示。
  if (remote.forceUpdate) return true;
  if (dismissedVersionCode != null && code <= dismissedVersionCode) {
    return false;
  }
  return true;
}

/// 统一处理弹窗展示与用户决策（忽略版本持久化 / 一键跳转并开始下载安装）。
Future<void> presentAppUpdatePromptAndHandle({
  required BuildContext context,
  required WidgetRef ref,
  required AppUpdateState state,
}) async {
  final code = state.remote!.versionCode;
  final action = await showAppUpdatePromptDialog(context, state: state);
  if (!context.mounted) return;
  if (action == AppUpdatePromptAction.skipVersion) {
    await ref
        .read(sharedPreferencesProvider)
        ?.setInt(kDismissedUpdateVersionCodeKey, code);
  } else if (action == AppUpdatePromptAction.updateNow) {
    final ctrl = ref.read(appUpdateControllerProvider.notifier);
    final navFuture = context.push('/settings/update');
    if (state.status == AppUpdateStatus.readyToInstall) {
      ctrl.installDownloadedApk();
    } else {
      ctrl.downloadAndInstall();
    }
    await navFuture;
  }
}

/// 弹出光学玻璃风格「发现新版本」对话框（支持 360dp × 1.3x 滚动防溢出与强制更新锁闭）。
Future<AppUpdatePromptAction?> showAppUpdatePromptDialog(
  BuildContext context, {
  required AppUpdateState state,
}) {
  final remote = state.remote;
  if (remote == null) return Future<AppUpdatePromptAction?>.value(null);
  return showOpticalDialog<AppUpdatePromptAction>(
    context: context,
    barrierDismissible: !remote.forceUpdate,
    builder: (_) => _AppUpdatePromptDialog(state: state),
  );
}

class _AppUpdatePromptDialog extends StatelessWidget {
  const _AppUpdatePromptDialog({required this.state});

  final AppUpdateState state;

  String _primaryLabel() => switch (state.status) {
        AppUpdateStatus.readyToInstall => '立即安装',
        AppUpdateStatus.paused => '继续下载',
        _ => '立即更新',
      };

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk =
        OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final remote = state.remote!;
    final local = state.local;
    final changelog = remote.changelog.trim().isNotEmpty
        ? remote.changelog.trim()
        : '常规体验优化与问题修复。';
    final versionLine = local != null && local.versionCode > 0
        ? '${local.displayLabel} → ${remote.displayLabel}'
        : remote.displayLabel;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          emphasized: true,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const OneLedgerBrandMark(size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '发现新版本',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.text,
                                ),
                              ),
                            ),
                            if (remote.forceUpdate) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.finance.danger
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '重要更新',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: theme.finance.danger,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              versionLine,
                              style: theme.monoStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.primaryOnSurface,
                              ),
                            ),
                            Text(
                              '· ${remote.formattedSize}',
                              style: TextStyle(fontSize: 11.5, color: dimInk),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.surfaceRaised.withValues(
                      alpha: theme.isDark ? 0.55 : 0.72,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.rimBorder, width: 0.8),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      changelog,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: theme.text,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OpticalButton(
                key: const ValueKey('update_prompt_now_btn'),
                label: _primaryLabel(),
                variant: OpticalButtonVariant.primary,
                size: OpticalButtonSize.md,
                expand: true,
                onPressed: () => Navigator.of(context)
                    .pop(AppUpdatePromptAction.updateNow),
              ),
              if (!remote.forceUpdate) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OpticalButton(
                        key: const ValueKey('update_prompt_skip_btn'),
                        label: '忽略此版本',
                        variant: OpticalButtonVariant.ghost,
                        size: OpticalButtonSize.sm,
                        muted: true,
                        onPressed: () => Navigator.of(context)
                            .pop(AppUpdatePromptAction.skipVersion),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OpticalButton(
                        key: const ValueKey('update_prompt_later_btn'),
                        label: '稍后再说',
                        variant: OpticalButtonVariant.secondary,
                        size: OpticalButtonSize.sm,
                        onPressed: () => Navigator.of(context)
                            .pop(AppUpdatePromptAction.later),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
