part of 'settings_screen.dart';

/// 设置页全站隐私隐藏开关行（控制全站金额与盈亏打码 `****`）。
class _PrivacySwitchRow extends StatelessWidget {
  const _PrivacySwitchRow({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          OpticalIconBadge(
            icon: enabled ? LucideIcons.eyeOff : LucideIcons.eye,
            color: theme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '隐私隐藏模式',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '开启后全站金额与盈亏以 **** 遮挡',
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ],
            ),
          ),
          Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 设置页生物识别解锁开关行（设备不支持时切换副标题提示）。
class _BiometricSwitchRow extends StatelessWidget {
  const _BiometricSwitchRow({
    required this.available,
    required this.enabled,
    required this.onChanged,
  });

  final bool available;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          OpticalIconBadge(
            icon: LucideIcons.fingerprintPattern,
            color: theme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '指纹 / 面容解锁',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  available
                      ? '重新打开应用时需验证本地生物识别'
                      : '当前设备未启用系统生物识别',
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ],
            ),
          ),
          Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 设置页独立高亮入口卡片（如「外观与材质」）。
class _SettingEntryCard extends StatelessWidget {
  const _SettingEntryCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(
      context,
      theme.textDim,
      hero: highlighted,
    );
    return OpticalSurfaceCard(
      highlighted: highlighted,
      onTap: onTap,
      child: Row(
        children: [
          OpticalIconBadge(icon: icon, color: theme.primary, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, color: dimInk, size: 18),
        ],
      ),
    );
  }
}

/// 设置分组卡片内的单条可点击导航行。
class _InlineSettingRow extends StatelessWidget {
  const _InlineSettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              OpticalIconBadge(icon: icon, color: theme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: theme.text,
                            ),
                          ),
                        ),
                        if (badge != null && badge!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.primaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              badge!,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: theme.primaryOnContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: dimInk),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, color: dimInk, size: 17),
            ],
          ),
        ),
      ),
    );
  }
}
