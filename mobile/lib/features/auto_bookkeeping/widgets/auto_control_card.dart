import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../ledger/ledger_models.dart';
import '../auto_bookkeeping_controller.dart';
import '../auto_bookkeeping_models.dart';

/// 自动记账全局控制与截屏离线 OCR 入口卡片。
class AutoControlCard extends StatelessWidget {
  const AutoControlCard({
    super.key,
    required this.state,
    required this.accounts,
    required this.onUpdateConfig,
    required this.onPickScreenshot,
    required this.onTriggerScreenOcr,
    required this.onSimulateWechat,
  });

  final AutoBookkeepingState state;
  final List<AccountOption> accounts;
  final ValueChanged<AutoConfigState> onUpdateConfig;
  final VoidCallback onPickScreenshot;
  final VoidCallback onTriggerScreenOcr;
  final VoidCallback onSimulateWechat;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final cfg = state.config;
    final activeAccounts = accounts.where((a) => !a.isArchived).toList(growable: false);
    final selectedAccId = cfg.defaultAccountId ?? state.defaultAccountId;

    return OpticalSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.slidersHorizontal, size: 17, color: theme.primary),
              const SizedBox(width: 8),
              Text(
                '全局控制与截屏 OCR',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: theme.text),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _SwitchRow(
            title: '启用自动记账',
            subtitle: '关闭后暂停无障碍、通知栏与截屏触发',
            value: cfg.masterEnabled,
            onChanged: (v) => onUpdateConfig(cfg.copyWith(masterEnabled: v)),
          ),
          Divider(height: 12, color: theme.divider),
          _SwitchRow(
            title: '识别账单详情页',
            subtitle: '翻看微信/支付宝历史账单详情页时识别（近 2 分钟自动提示疑似重复）',
            value: cfg.recognizeBillDetail,
            onChanged: (v) => onUpdateConfig(cfg.copyWith(recognizeBillDetail: v)),
          ),
          Divider(height: 12, color: theme.divider),
          _SwitchRow(
            title: '边缘截屏悬浮球',
            subtitle: '屏幕边缘显示半透明「记」球，单击一键离线识图（长按可关，需悬浮窗权限）',
            value: cfg.floatingBallEnabled,
            onChanged: (v) => onUpdateConfig(cfg.copyWith(floatingBallEnabled: v)),
          ),
          if (activeAccounts.isNotEmpty) ...[
            Divider(height: 14, color: theme.divider),
            Text('兜底默认账户', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.textDim)),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final acc in activeAccounts)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: PreferenceChoice(
                        label: Text(acc.name),
                        selected: acc.id == selectedAccId,
                        onSelected: (_) => onUpdateConfig(cfg.copyWith(defaultAccountId: acc.id)),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OpticalButton(
                  label: '选截图识图',
                  icon: LucideIcons.image,
                  variant: OpticalButtonVariant.tonal,
                  size: OpticalButtonSize.sm,
                  loading: state.isSubmitting,
                  onPressed: onPickScreenshot,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OpticalButton(
                  label: '立即截屏识别',
                  icon: LucideIcons.scan,
                  variant: OpticalButtonVariant.secondary,
                  size: OpticalButtonSize.sm,
                  onPressed: state.permissions.supported ? onTriggerScreenOcr : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OpticalButton(
            label: '模拟微信支付 ¥38.50 动账捕获',
            icon: LucideIcons.play,
            variant: OpticalButtonVariant.primary,
            size: OpticalButtonSize.md,
            expand: true,
            loading: state.isSubmitting,
            onPressed: onSimulateWechat,
          ),
          const SizedBox(height: 8),
          Text(
            '快捷磁贴提示：下拉手机控制中心 → 编辑磁贴 → 添加 洞见账「截屏记账」，在任意支付页即可单次离线 OCR 识图。',
            style: TextStyle(fontSize: 11, height: 1.4, color: theme.textDim),
          ),
          if (state.feedbackMessage != null && state.feedbackMessage!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(state.feedbackMessage!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.primary)),
          ],
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: theme.text)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 11, height: 1.3, color: theme.textDim)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        prism.Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}
