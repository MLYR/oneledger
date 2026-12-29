import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/buttons/optical_button.dart';
import '../../../ui/theme/optical_theme.dart';

/// 2FA 密钥/URI 可复制展示块。
class TotpSecretBox extends StatelessWidget {
  const TotpSecretBox({
    super.key,
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: theme.surfaceRaised,
        borderRadius: BorderRadius.circular(theme.cornerRadius - 4),
        border: Border.all(color: theme.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: theme.textDim),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: theme.monoStyle(fontSize: 12, color: theme.text),
                ),
              ],
            ),
          ),
          OpticalIconAction(
            icon: LucideIcons.copy,
            tooltip: '复制$label',
            variant: OpticalIconActionVariant.ghost,
            size: OpticalIconActionSize.sm,
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}

/// 6 位数字动态验证码输入框。
class TotpCodeInputField extends StatelessWidget {
  const TotpCodeInputField({
    super.key,
    required this.controller,
    required this.hint,
  });

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      maxLength: 6,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: theme.monoStyle(fontSize: 16),
      decoration: InputDecoration(
        counterText: '',
        hintText: hint,
        filled: true,
        fillColor: theme.surfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(theme.cornerRadius - 2),
          borderSide: BorderSide(color: theme.divider),
        ),
      ),
    );
  }
}

/// 2FA 状态胶囊徽标。
class TotpStatusPill extends StatelessWidget {
  const TotpStatusPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
