import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/brand/oneledger_brand_mark.dart';
import '../../../ui/theme/optical_theme.dart';

/// 登录 / 初始化 / TOTP 页共用品牌标题区。
class AuthBrandHeader extends StatelessWidget {
  const AuthBrandHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Column(
      children: [
        const OneLedgerBrandMark(size: 60),
        const SizedBox(height: 14),
        Text(
          title,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: theme.text,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: theme.textDim),
        ),
      ],
    );
  }
}

/// 表单内高对比度错误提示条（独立使用系统 `--danger` 语义色）。
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.finance.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.finance.danger.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.circleAlert,
            size: 16,
            color: theme.finance.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                color: theme.finance.danger,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
