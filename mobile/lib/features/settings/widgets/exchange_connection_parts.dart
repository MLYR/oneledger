import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../settings_models.dart';

/// 交易所同步范围开关集合。
class ExchangeScopeSelector extends StatelessWidget {
  const ExchangeScopeSelector({
    super.key,
    required this.busy,
    required this.syncSpot,
    required this.syncEarn,
    required this.syncFunding,
    required this.syncUm,
    required this.syncCm,
    required this.autoSync,
    required this.onToggle,
  });

  final bool busy;
  final bool syncSpot;
  final bool syncEarn;
  final bool syncFunding;
  final bool syncUm;
  final bool syncCm;
  final bool autoSync;
  final void Function(String key, bool value) onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final items = <(String, String, bool)>[
      ('spot', 'Spot 现货', syncSpot),
      ('earn', 'Earn 理财', syncEarn),
      ('funding', 'Funding 资金', syncFunding),
      ('um', 'UM 合约', syncUm),
      ('cm', 'CM 合约', syncCm),
      ('auto', '自动同步', autoSync),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '同步范围',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: theme.textDim,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (key, label, selected) in items)
              PreferenceChoice(
                label: Text(label),
                selected: selected,
                onSelected: busy ? null : (v) => onToggle(key, v),
              ),
          ],
        ),
      ],
    );
  }
}

/// 统一输入框样式。
InputDecoration exchangeInputDecoration(
  OpticalThemeData theme,
  String label, {
  String? hint,
  Widget? suffix,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixIcon: suffix,
    filled: true,
    isDense: true,
    fillColor: theme.surfaceRaised,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(theme.cornerRadius - 4),
      borderSide: BorderSide(color: theme.divider),
    ),
  );
}

/// 敏感凭证输入框（默认隐藏明文，禁用联想与自动纠错）。
class ExchangeSecretField extends StatelessWidget {
  const ExchangeSecretField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.enabled,
    required this.obscure,
    required this.onToggleObscure,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool enabled;
  final bool obscure;
  final VoidCallback onToggleObscure;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      decoration: exchangeInputDecoration(
        theme,
        label,
        hint: hint,
        suffix: IconButton(
          tooltip: obscure ? '显示密钥' : '隐藏密钥',
          icon: Icon(
            obscure ? LucideIcons.eye : LucideIcons.eyeOff,
            size: 16,
          ),
          onPressed: onToggleObscure,
        ),
      ),
    );
  }
}

/// 只读 API 权限安全提示条。
class ExchangeReadOnlyBanner extends StatelessWidget {
  const ExchangeReadOnlyBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.finance.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.finance.warning.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            LucideIcons.shieldAlert,
            size: 16,
            color: theme.finance.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '安全提示：请仅开启「读取」权限，禁用提现与交易权限，并建议绑定服务器 IP 白名单。',
              style: TextStyle(fontSize: 11.5, color: theme.text, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// 交易所凭证测试结果面板。
class ExchangeTestResultBox extends StatelessWidget {
  const ExchangeTestResultBox({super.key, required this.result});

  final ExchangeTestResult result;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final color = result.ok ? theme.finance.success : theme.finance.danger;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.message,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          if (result.actualEquityUsd != null) ...[
            const SizedBox(height: 3),
            Text(
              '检测到净权益：${MoneyUtils.formatCurrency(result.actualEquityUsd!, currency: 'USD')}${result.accountStatus != null ? ' · ${result.accountStatus}' : ''}',
              style: theme.monoStyle(fontSize: 11.5, color: theme.text),
            ),
          ],
          for (final w in result.securityWarnings) ...[
            const SizedBox(height: 4),
            Text(
              '• $w',
              style: TextStyle(fontSize: 11.5, color: theme.finance.danger),
            ),
          ],
        ],
      ),
    );
  }
}
