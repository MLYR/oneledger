import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../auth/auth_controller.dart';
import '../shared/optical_state_widgets.dart';
import 'settings_models.dart';
import 'settings_providers.dart';
import 'widgets/totp_sheet_widgets.dart';

/// TOTP 双因素认证（2FA）全屏管理页。
class TotpManageScreen extends ConsumerStatefulWidget {
  const TotpManageScreen({super.key});

  @override
  ConsumerState<TotpManageScreen> createState() => _TotpManageScreenState();
}

class _TotpManageScreenState extends ConsumerState<TotpManageScreen> {
  final _codeCtrl = TextEditingController();
  TotpSetupData? _setupDraft;
  bool _busy = false;
  bool? _enabledOverride;
  int? _timeoutOverride;
  String? _statusMsg;
  String? _errorMsg;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制$label')),
    );
  }

  Future<void> _startSetup() async {
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final data = await ref.read(settingsRepositoryProvider).setupTotp();
      if (!mounted) return;
      setState(() => _setupDraft = data);
    } on ApiException catch (e) {
      setState(() => _errorMsg = e.message);
    } catch (_) {
      setState(() => _errorMsg = '生成二次验证密钥失败');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmEnable() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 6) {
      setState(() => _errorMsg = '请输入 6 位动态验证码');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final msg = await ref.read(settingsRepositoryProvider).confirmTotp(code);
      ref.invalidate(userSettingsProvider);
      if (!mounted) return;
      _codeCtrl.clear();
      setState(() {
        _setupDraft = null;
        _enabledOverride = true;
        _statusMsg = msg;
      });
    } on ApiException catch (e) {
      setState(() => _errorMsg = e.message);
    } catch (_) {
      setState(() => _errorMsg = '动态验证码校验失败');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateTimeout(int minutes) async {
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      await ref.read(settingsRepositoryProvider).updateSettings(
            totpIdleTimeoutMinutes: minutes,
          );
      ref.invalidate(userSettingsProvider);
      if (!mounted) return;
      setState(() {
        _timeoutOverride = minutes;
        _statusMsg = minutes == 0
            ? '已切换为每次登录强制验证 2FA'
            : '已更新空闲锁屏时长为 $minutes 分钟';
      });
    } on ApiException catch (e) {
      setState(() => _errorMsg = e.message);
    } catch (_) {
      setState(() => _errorMsg = '更新空闲锁屏策略失败');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableTotp() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 6) {
      setState(() => _errorMsg = '请输入当前 6 位动态验证码');
      return;
    }
    final confirm = await OpticalConfirmDialog.show(
      context,
      title: '确认关闭二次验证？',
      message: '关闭后登录账户将不再要求输入 6 位动态验证码，安全性会降低。',
      confirmLabel: '确认关闭',
      destructive: true,
    );
    if (confirm == null || !mounted) return;

    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final msg = await ref.read(settingsRepositoryProvider).disableTotp(code);
      ref.invalidate(userSettingsProvider);
      if (!mounted) return;
      _codeCtrl.clear();
      setState(() {
        _enabledOverride = false;
        _statusMsg = msg;
      });
    } on ApiException catch (e) {
      setState(() => _errorMsg = e.message);
    } catch (_) {
      setState(() => _errorMsg = '关闭二次验证失败');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final loaded = ref.watch(userSettingsProvider).valueOrNull;
    final authUser = ref.watch(authControllerProvider).user;
    final enabled =
        _enabledOverride ?? loaded?.totpEnabled ?? authUser?.totpEnabled ?? false;
    final timeoutMinutes =
        _timeoutOverride ?? loaded?.totpIdleTimeoutMinutes ?? 30;
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom + 28;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                OpticalPageBar(
                  title: '双因素认证 (2FA)',
                  subtitle: 'TOTP 动态验证码保护',
                  onBack: () => context.pop(),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 6, 16, bottomPad),
                    children: [
                      OpticalSurfaceCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '当前保护状态',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: theme.text,
                                    ),
                                  ),
                                ),
                                TotpStatusPill(
                                  label: enabled ? '已启用' : '未启用',
                                  color: enabled
                                      ? theme.finance.success
                                      : theme.finance.warning,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '兼容 Google Authenticator、Bitwarden、1Password，密钥在服务端 AES-GCM 加密存储。',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: dimInk,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (!enabled && _setupDraft == null)
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                onPressed: _busy ? null : _startSetup,
                                icon: const Icon(LucideIcons.shieldCheck, size: 18),
                                label: const Text('生成 2FA 绑定密钥'),
                              ),
                            if (!enabled && _setupDraft != null) ...[
                              TotpSecretBox(
                                label: '手动录入密钥',
                                value: _setupDraft!.secret,
                                onCopy: () =>
                                    _copyText(_setupDraft!.secret, '绑定密钥'),
                              ),
                              const SizedBox(height: 8),
                              TotpSecretBox(
                                label: 'otpauth URI',
                                value: _setupDraft!.otpauthUri,
                                onCopy: () => _copyText(
                                  _setupDraft!.otpauthUri,
                                  'otpauth URI',
                                ),
                              ),
                              const SizedBox(height: 12),
                              TotpCodeInputField(
                                controller: _codeCtrl,
                                hint: '输入 6 位动态码确认开启',
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                onPressed: _busy ? null : _confirmEnable,
                                child: const Text('确认开启 2FA'),
                              ),
                            ],
                            if (enabled) ...[
                              Text(
                                '免重复验证与空闲锁屏时长',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: dimInk,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: kTotpIdleTimeoutOptions.map((opt) {
                                  return OpticalFilterPill(
                                    label: opt.label,
                                    selected: timeoutMinutes == opt.minutes,
                                    onTap: _busy
                                        ? () {}
                                        : () => _updateTimeout(opt.minutes),
                                  );
                                }).toList(growable: false),
                              ),
                              const SizedBox(height: 18),
                              Divider(height: 1, color: theme.divider),
                              const SizedBox(height: 16),
                              Text(
                                '关闭二次验证',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: dimInk,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '输入当前 6 位动态验证码以校验关闭。',
                                style: TextStyle(fontSize: 11.5, color: dimInk),
                              ),
                              const SizedBox(height: 8),
                              TotpCodeInputField(
                                controller: _codeCtrl,
                                hint: '输入当前 6 位动态验证码',
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                onPressed: _busy ? null : _disableTotp,
                                icon: Icon(
                                  LucideIcons.shieldOff,
                                  size: 16,
                                  color: theme.finance.danger,
                                ),
                                label: Text(
                                  '关闭 2FA',
                                  style: TextStyle(color: theme.finance.danger),
                                ),
                              ),
                            ],
                            if (_statusMsg != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _statusMsg!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: theme.finance.success,
                                ),
                              ),
                            ],
                            if (_errorMsg != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _errorMsg!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: theme.finance.danger,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
