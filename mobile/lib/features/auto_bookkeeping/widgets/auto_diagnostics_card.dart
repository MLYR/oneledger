import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../auto_bookkeeping_models.dart';

/// 可折叠实时脱敏诊断日志面板（用于真机定位未命中、被过滤或跨通道去重原因）。
class AutoDiagnosticsCard extends StatefulWidget {
  const AutoDiagnosticsCard({
    super.key,
    required this.entries,
    required this.onClear,
  });

  final List<AutoDiagnosticEntry> entries;
  final VoidCallback onClear;

  @override
  State<AutoDiagnosticsCard> createState() => _AutoDiagnosticsCardState();
}

class _AutoDiagnosticsCardState extends State<AutoDiagnosticsCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final entries = widget.entries;

    return OpticalSurfaceCard(
      flat: true,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(LucideIcons.activity, size: 16, color: theme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '实时抓包诊断日志（${entries.length}）',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: theme.text),
                    ),
                  ),
                  if (_expanded && entries.isNotEmpty) ...[
                    OpticalButton(
                      label: '清空',
                      variant: OpticalButtonVariant.ghost,
                      size: OpticalButtonSize.xs,
                      muted: true,
                      onPressed: widget.onClear,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Icon(
                    _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 16,
                    color: theme.textDim,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Text(
                '暂无诊断记录。在微信、支付宝等目标应用打开支付结果页或使用截屏 OCR 后，此处将记录脱敏判定轨迹。',
                style: TextStyle(fontSize: 11.5, height: 1.4, color: theme.textDim),
              )
            else
              for (final item in entries.take(30)) ...[
                _DiagnosticRow(entry: item),
                Divider(height: 10, color: theme.divider),
              ],
          ],
        ],
      ),
    );
  }
}

class _DiagnosticRow extends StatelessWidget {
  const _DiagnosticRow({required this.entry});

  final AutoDiagnosticEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final t = entry.timestamp;
    final timeStr =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    final badgeColor = switch (entry.outcome) {
      'matched' => theme.finance.success,
      'matched_dup' => theme.finance.warning,
      'dedup' => theme.primary,
      'error' => theme.finance.danger,
      _ => theme.textDim,
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(timeStr, style: theme.monoStyle(fontSize: 10.5, color: theme.textDim)),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            entry.outcomeLabel,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: badgeColor),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${entry.channelLabel} · ${entry.reason}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: theme.text),
              ),
              if (entry.detail.isNotEmpty)
                Text(
                  entry.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: theme.textDim),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
