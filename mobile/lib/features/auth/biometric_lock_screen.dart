import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/brand/oneledger_brand_mark.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'auth_controller.dart';

/// 已登录重进 App 时的本地指纹/面容解锁层（支持切回密码登录）。
class BiometricLockScreen extends ConsumerStatefulWidget {
  const BiometricLockScreen({
    super.key,
    this.autoPromptOnMount = true,
  });

  final bool autoPromptOnMount;

  @override
  ConsumerState<BiometricLockScreen> createState() =>
      _BiometricLockScreenState();
}

class _BiometricLockScreenState extends ConsumerState<BiometricLockScreen> {
  bool _promptedOnce = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoPromptOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _promptedOnce) return;
        _promptedOnce = true;
        ref.read(authControllerProvider.notifier).unlockWithBiometrics();
      });
    }
  }

  String _maskEmail(String? email) {
    if (email == null || !email.contains('@')) return '已加密保护本地会话';
    final parts = email.split('@');
    final name = parts.first;
    final masked =
        name.length <= 2 ? '${name[0]}*' : '${name.substring(0, 2)}***';
    return '$masked@${parts.last}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: OpticalSurfaceCard(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const OneLedgerBrandMark(size: 62),
                        const SizedBox(height: 16),
                        Text(
                          'OneLedger 已锁定',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: theme.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _maskEmail(authState.user?.email),
                          style: theme.monoStyle(
                            fontSize: 12.5,
                            color: theme.textDim,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (authState.errorMessage != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            authState.errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: theme.finance.danger,
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        OpticalButton(
                          key: const Key('biometric_unlock_button'),
                          label: '指纹 / 面容解锁',
                          icon: LucideIcons.scanFace,
                          variant: OpticalButtonVariant.primary,
                          size: OpticalButtonSize.lg,
                          expand: true,
                          loading: authState.isSubmitting,
                          onPressed: () => ref
                              .read(authControllerProvider.notifier)
                              .unlockWithBiometrics(),
                        ),
                        const SizedBox(height: 8),
                        OpticalButton(
                          key: const Key('switch_password_login_button'),
                          label: '切换密码登录',
                          variant: OpticalButtonVariant.ghost,
                          size: OpticalButtonSize.md,
                          muted: true,
                          onPressed: authState.isSubmitting
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .switchToPasswordLogin(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
