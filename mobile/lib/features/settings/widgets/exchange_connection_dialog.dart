import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../settings_models.dart';
import '../settings_providers.dart';
import 'exchange_connection_parts.dart';

/// 新增 / 编辑币安只读 API 连接弹窗（不打印或暴露明文密钥）。
class ExchangeConnectionDialog extends ConsumerStatefulWidget {
  const ExchangeConnectionDialog({super.key, this.editing});

  final ExchangeConnectionData? editing;

  static Future<ExchangeConnectionData?> show(
    BuildContext context, {
    ExchangeConnectionData? editing,
  }) {
    return showOpticalDialog<ExchangeConnectionData>(
      context: context,
      builder: (_) => ExchangeConnectionDialog(editing: editing),
    );
  }

  @override
  ConsumerState<ExchangeConnectionDialog> createState() =>
      _ExchangeConnectionDialogState();
}

class _ExchangeConnectionDialogState
    extends ConsumerState<ExchangeConnectionDialog> {
  late final TextEditingController _labelCtrl;
  final _keyCtrl = TextEditingController();
  final _secretCtrl = TextEditingController();
  late final TextEditingController _dustCtrl;
  late final TextEditingController _proxyCtrl;

  late String _mode;
  late bool _syncSpot;
  late bool _syncEarn;
  late bool _syncFunding;
  late bool _syncUm;
  late bool _syncCm;
  late bool _autoSync;
  bool _obscureKey = true;
  bool _obscureSecret = true;
  bool _testing = false;
  bool _saving = false;
  ExchangeTestResult? _testResult;
  String? _error;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _labelCtrl = TextEditingController(text: e?.label ?? '币安主账户');
    _dustCtrl = TextEditingController(
      text: e != null
          ? MoneyUtils.toApiString(e.dustThresholdUsd, maxFractionDigits: 2)
          : '1.00',
    );
    _proxyCtrl = TextEditingController(text: e?.proxyUrl ?? '');
    _mode = e?.accountMode ?? 'portfolio_margin';
    _syncSpot = e?.syncSpot ?? true;
    _syncEarn = e?.syncEarn ?? true;
    _syncFunding = e?.syncFunding ?? true;
    _syncUm = e?.syncFuturesUm ?? true;
    _syncCm = e?.syncFuturesCm ?? true;
    _autoSync = e?.autoSyncEnabled ?? true;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _keyCtrl.dispose();
    _secretCtrl.dispose();
    _dustCtrl.dispose();
    _proxyCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
      _error = null;
    });
    final repo = ref.read(settingsRepositoryProvider);
    final apiKey = _keyCtrl.text.trim();
    final apiSecret = _secretCtrl.text.trim();
    try {
      // 编辑模式密钥留空时直接复用服务端已加密凭证进行连通性测试。
      if (_isEditing && apiKey.isEmpty && apiSecret.isEmpty) {
        final res = await repo.testExchangeConnection(widget.editing!.id);
        if (mounted) setState(() => _testResult = res);
      } else {
        if (apiKey.length < 8 || apiSecret.length < 8) {
          setState(() => _error = '请填写完整的 API Key 和 API Secret 后再测试');
          return;
        }
        final res = await repo.testExchangeCredentials(
          accountMode: _mode,
          apiKey: apiKey,
          apiSecret: apiSecret,
          proxyUrl: _proxyCtrl.text.trim(),
        );
        if (mounted) setState(() => _testResult = res);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '测试连接失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _handleSave() async {
    final label = _labelCtrl.text.trim();
    final apiKey = _keyCtrl.text.trim();
    final apiSecret = _secretCtrl.text.trim();
    final dust = MoneyUtils.tryParse(_dustCtrl.text);

    if (label.isEmpty) {
      setState(() => _error = '请填写连接标签');
      return;
    }
    if (!_isEditing && (apiKey.length < 8 || apiSecret.length < 8)) {
      setState(() => _error = '新建连接需填写有效的 API Key 与 API Secret');
      return;
    }
    if (_isEditing &&
        ((apiKey.isNotEmpty && apiKey.length < 8) ||
            (apiSecret.isNotEmpty && apiSecret.length < 8))) {
      setState(() => _error = '更新后的 API Key/Secret 长度至少 8 位');
      return;
    }
    if (dust == null || dust < Decimal.zero) {
      setState(() => _error = '粉尘阈值需为大于等于 0 的数字');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    // 编辑模式传入 null 表示保持服务端既有加密密钥不变，避免留空误覆写。
    final repo = ref.read(settingsRepositoryProvider);
    try {
      final result = _isEditing
          ? await repo.updateExchangeConnection(
              widget.editing!.id,
              label: label,
              accountMode: _mode,
              apiKey: apiKey.isNotEmpty ? apiKey : null,
              apiSecret: apiSecret.isNotEmpty ? apiSecret : null,
              proxyUrl: _proxyCtrl.text.trim(),
              syncSpot: _syncSpot,
              syncEarn: _syncEarn,
              syncFunding: _syncFunding,
              syncFuturesUm: _syncUm,
              syncFuturesCm: _syncCm,
              autoSyncEnabled: _autoSync,
              dustThresholdUsd: dust,
            )
          : await repo.createExchangeConnection(
              label: label,
              accountMode: _mode,
              apiKey: apiKey,
              apiSecret: apiSecret,
              proxyUrl: _proxyCtrl.text.trim(),
              syncSpot: _syncSpot,
              syncEarn: _syncEarn,
              syncFunding: _syncFunding,
              syncFuturesUm: _syncUm,
              syncFuturesCm: _syncCm,
              autoSyncEnabled: _autoSync,
              dustThresholdUsd: dust,
              syncNow: true,
            );
      ref.invalidate(exchangeConnectionsProvider);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '保存连接失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final busy = _saving || _testing;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? '编辑币安连接' : '绑定币安只读 API',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: theme.text,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  OpticalIconAction.close(
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 6, bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const ExchangeReadOnlyBanner(),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _labelCtrl,
                        enabled: !busy,
                        decoration: exchangeInputDecoration(
                          theme,
                          '连接标签',
                          hint: '例如：币安主账户',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          PreferenceChoice(
                            label: const Text('统一账户 PM'),
                            selected: _mode == 'portfolio_margin',
                            onSelected: busy
                                ? null
                                : (_) =>
                                    setState(() => _mode = 'portfolio_margin'),
                          ),
                          PreferenceChoice(
                            label: const Text('经典账户'),
                            selected: _mode == 'classic',
                            onSelected: busy
                                ? null
                                : (_) => setState(() => _mode = 'classic'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ExchangeSecretField(
                        controller: _keyCtrl,
                        label: 'API Key',
                        hint: _isEditing
                            ? '留空保持原密钥 (${widget.editing!.apiKeyMasked})'
                            : '粘贴只读 API Key',
                        enabled: !busy,
                        obscure: _obscureKey,
                        onToggleObscure: () =>
                            setState(() => _obscureKey = !_obscureKey),
                      ),
                      const SizedBox(height: 10),
                      ExchangeSecretField(
                        controller: _secretCtrl,
                        label: 'API Secret',
                        hint: _isEditing ? '留空保持原 Secret' : '粘贴对应 API Secret',
                        enabled: !busy,
                        obscure: _obscureSecret,
                        onToggleObscure: () =>
                            setState(() => _obscureSecret = !_obscureSecret),
                      ),
                      const SizedBox(height: 12),
                      ExchangeScopeSelector(
                        busy: busy,
                        syncSpot: _syncSpot,
                        syncEarn: _syncEarn,
                        syncFunding: _syncFunding,
                        syncUm: _syncUm,
                        syncCm: _syncCm,
                        autoSync: _autoSync,
                        onToggle: (key, v) => setState(() {
                          switch (key) {
                            case 'spot':
                              _syncSpot = v;
                            case 'earn':
                              _syncEarn = v;
                            case 'funding':
                              _syncFunding = v;
                            case 'um':
                              _syncUm = v;
                            case 'cm':
                              _syncCm = v;
                            case 'auto':
                              _autoSync = v;
                          }
                        }),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _dustCtrl,
                              enabled: !busy,
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                              style: theme.monoStyle(fontSize: 13.5),
                              decoration: exchangeInputDecoration(theme, '粉尘阈值 (USD)', hint: '1.00'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _proxyCtrl,
                              enabled: !busy,
                              autocorrect: false,
                              decoration: exchangeInputDecoration(theme, '代理 URL（可选）', hint: 'http://127.0.0.1:7890'),
                            ),
                          ),
                        ],
                      ),
                      if (_testResult != null) ...[
                        const SizedBox(height: 10),
                        ExchangeTestResultBox(result: _testResult!),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(_error!, style: TextStyle(fontSize: 12, color: theme.finance.danger)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OpticalButton(
                    label: _testing ? '测试中...' : '先测试连接',
                    variant: OpticalButtonVariant.secondary,
                    size: OpticalButtonSize.md,
                    loading: _testing,
                    onPressed: busy ? null : _handleTest,
                  ),
                  const Spacer(),
                  OpticalButton(
                    label: _saving ? '保存中...' : (_isEditing ? '保存配置' : '绑定并同步'),
                    variant: OpticalButtonVariant.primary,
                    size: OpticalButtonSize.md,
                    loading: _saving,
                    onPressed: busy ? null : _handleSave,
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
