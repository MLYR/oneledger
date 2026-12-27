import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'auth_controller.dart';
import 'auth_models.dart';
import 'widgets/auth_chrome.dart';

/// 登录 / 首次初始化 / TOTP 二次验证页（后端地址由构建参数注入，不暴露 URL 输入框）。
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _totpController = TextEditingController();
  bool _obscurePassword = true;
  String _selectedCurrency = 'CNY';
  String? _localValidationError;

  @override
  void initState() {
    super.initState();
    final prefill = ref.read(authControllerProvider).prefillEmail;
    if (prefill != null && prefill.isNotEmpty) {
      _emailController.text = prefill;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _totpController.dispose();
    super.dispose();
  }

  Future<void> _submitCredentials(AuthState authState) async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _localValidationError = '请输入有效的邮箱地址');
      return;
    }
    if (authState.status == AuthStatus.needsSetup && password.length < 8) {
      setState(() => _localValidationError = '初始化密码至少需要 8 位');
      return;
    }
    if (password.isEmpty) {
      setState(() => _localValidationError = '请输入登录密码');
      return;
    }
    setState(() => _localValidationError = null);

    final notifier = ref.read(authControllerProvider.notifier);
    if (authState.status == AuthStatus.needsSetup) {
      await notifier.setupAdmin(
        email: email,
        password: password,
        baseCurrency: _selectedCurrency,
      );
    } else {
      await notifier.login(email: email, password: password);
    }
  }

  Future<void> _submitTotp() async {
    final code = _totpController.text.trim();
    if (code.length < 6) {
      setState(() => _localValidationError = '请输入 6 位动态验证码');
      return;
    }
    setState(() => _localValidationError = null);
    await ref.read(authControllerProvider.notifier).verifyTotp(code);
  }

  @override
  Widget build(BuildContext context) {
    // 仅在邮箱框为空时自动回填，避免异步 bootstrap 覆盖用户正在输入的内容。
    ref.listen<String?>(
      authControllerProvider.select((s) => s.prefillEmail),
      (_, next) {
        if (next != null && next.isNotEmpty && _emailController.text.isEmpty) {
          _emailController.text = next;
        }
      },
    );
    // 登录/初始化/TOTP 状态切换时自动清空旧表单校验提示。
    ref.listen<AuthStatus>(
      authControllerProvider.select((s) => s.status),
      (prev, next) {
        if (prev != next && _localValidationError != null) {
          setState(() => _localValidationError = null);
        }
      },
    );

    final theme = OpticalTheme.of(context);
    final authState = ref.watch(authControllerProvider);
    final isTotp = authState.status == AuthStatus.totpPending;
    final isSetup = authState.status == AuthStatus.needsSetup;
    final errorText = _localValidationError ?? authState.errorMessage;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AuthBrandHeader(
                        title: isTotp
                            ? '二次安全验证'
                            : isSetup
                                ? '初始化 OneLedger'
                                : 'OneLedger',
                        subtitle: isTotp
                            ? '请输入验证器 App 中的 6 位动态口令'
                            : isSetup
                                ? '创建你的个人单用户管理员账户'
                                : '个人全资产记账与投资追踪',
                      ),
                      const SizedBox(height: 20),
                      OpticalSurfaceCard(
                        padding: const EdgeInsets.all(20),
                        child: isTotp
                            ? _buildTotpForm(theme, authState, errorText)
                            : _buildCredentialsForm(
                                theme,
                                authState,
                                isSetup,
                                errorText,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCredentialsForm(
    OpticalThemeData theme,
    AuthState authState,
    bool isSetup,
    String? errorText,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('login_email_field'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: '邮箱',
            hintText: 'you@example.com',
            prefixIcon: Icon(LucideIcons.mail, size: 18, color: theme.textDim),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('login_password_field'),
          controller: _passwordController,
          obscureText: _obscurePassword,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitCredentials(authState),
          decoration: InputDecoration(
            labelText: '密码',
            hintText: isSetup ? '至少 8 位密码' : '输入账户密码',
            prefixIcon: Icon(LucideIcons.lock, size: 18, color: theme.textDim),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 18,
                color: theme.textDim,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        if (isSetup) ...[
          const SizedBox(height: 14),
          Text(
            '主计价币种',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: theme.textDim,
            ),
          ),
          const SizedBox(height: 8),
          TravelingGlassTabs(
            labels: const ['CNY', 'USD', 'HKD'],
            selectedIndex: switch (_selectedCurrency) {
              'USD' => 1,
              'HKD' => 2,
              _ => 0,
            },
            onSelected: (index) {
              setState(() {
                _selectedCurrency = const ['CNY', 'USD', 'HKD'][index];
              });
            },
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 12),
          AuthErrorBanner(message: errorText),
        ],
        const SizedBox(height: 18),
        FilledButton(
          key: const Key('login_submit_button'),
          onPressed: authState.isSubmitting
              ? null
              : () => _submitCredentials(authState),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: authState.isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  isSetup ? '创建账户并登录' : '登录',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildTotpForm(
    OpticalThemeData theme,
    AuthState authState,
    String? errorText,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('totp_code_field'),
          controller: _totpController,
          keyboardType: TextInputType.number,
          maxLength: 8,
          textAlign: TextAlign.center,
          style: theme.monoStyle(fontSize: 24, fontWeight: FontWeight.w700),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _submitTotp(),
          decoration: InputDecoration(
            counterText: '',
            labelText: '6 位动态验证码',
            hintText: '000000',
            prefixIcon: Icon(
              LucideIcons.shieldCheck,
              size: 18,
              color: theme.textDim,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 12),
          AuthErrorBanner(message: errorText),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('totp_submit_button'),
          onPressed: authState.isSubmitting ? null : _submitTotp,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: authState.isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text(
                  '验证并进入',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: authState.isSubmitting
              ? null
              : () {
                  _totpController.clear();
                  setState(() => _localValidationError = null);
                  ref
                      .read(authControllerProvider.notifier)
                      .backToPasswordLogin();
                },
          child: const Text('返回邮箱密码登录'),
        ),
      ],
    );
  }
}
