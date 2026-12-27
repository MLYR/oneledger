import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/optical_theme.dart';
import '../settings_models.dart';

/// 运维页日期选择方块。
class OpsDatePickTile extends StatelessWidget {
  const OpsDatePickTile({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(theme.cornerRadius - 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: theme.surfaceRaised,
          borderRadius: BorderRadius.circular(theme.cornerRadius - 4),
          border: Border.all(color: theme.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: theme.textDim)),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: theme.monoStyle(fontSize: 13, color: theme.text),
                  ),
                ),
                Icon(LucideIcons.calendar, size: 14, color: theme.textDim),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 运维页本地备份文件列表行。
class OpsBackupFileRow extends StatelessWidget {
  const OpsBackupFileRow({super.key, required this.item});

  final BackupFileData item;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final encColor =
        item.encrypted ? theme.finance.success : theme.finance.warning;
    return Row(
      children: [
        Icon(
          item.encrypted ? LucideIcons.lock : LucideIcons.fileArchive,
          size: 16,
          color: encColor,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.filename,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.monoStyle(fontSize: 12, color: theme.text),
              ),
              const SizedBox(height: 2),
              Text(
                '${item.formattedSize} · ${formatLocalDateTime(item.modifiedAt)}',
                style: TextStyle(fontSize: 11.5, color: theme.textDim),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: encColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            item.encrypted ? '已加密' : '未加密',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: encColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// 运维页操作结果提示条。
class OpsResultBanner extends StatelessWidget {
  const OpsResultBanner({
    super.key,
    required this.color,
    required this.text,
  });

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, height: 1.4, color: color),
      ),
    );
  }
}
