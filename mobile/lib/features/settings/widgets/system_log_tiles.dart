// 系统日志页可展开单条卡片组件（复用服务端日志与本机诊断日志统一展示样式）。
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';

const Map<String, String> kLogSourceLabels = <String, String>{
  'backend': '后端',
  'scheduler': '定时任务',
  'web': 'Web',
  'mobile': '移动端',
};

const Map<String, String> kLogCategoryLabels = <String, String>{
  'http': 'HTTP',
  'exception': '异常',
  'job': '任务',
  'security': '安全',
  'market': '行情',
  'exchange': '交易所',
  'ai': 'AI',
  'backup': '备份',
  'client': '客户端',
};

String formatLogTimestamp(DateTime utcOrLocal) {
  final dt = utcOrLocal.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
}

/// 可折叠展开的单条诊断日志卡片（支持一键复制 `#request_id` 与查看脱敏堆栈）。
class ExpandableLogEntryCard extends StatefulWidget {
  const ExpandableLogEntryCard({
    super.key,
    required this.createdAt,
    required this.level,
    required this.source,
    required this.category,
    required this.loggerName,
    required this.message,
    this.requestId,
    this.contextMap = const <String, dynamic>{},
    this.traceback,
    this.onTapRequestId,
  });

  final DateTime createdAt;
  final String level;
  final String source;
  final String category;
  final String loggerName;
  final String message;
  final String? requestId;
  final Map<String, dynamic> contextMap;
  final String? traceback;
  final ValueChanged<String>? onTapRequestId;

  @override
  State<ExpandableLogEntryCard> createState() => _ExpandableLogEntryCardState();
}

class _ExpandableLogEntryCardState extends State<ExpandableLogEntryCard> {
  bool _expanded = false;

  bool get _hasDetail =>
      widget.contextMap.isNotEmpty ||
      (widget.traceback != null && widget.traceback!.trim().isNotEmpty);

  Color _levelColor(OpticalThemeData theme) {
    return switch (widget.level.toUpperCase()) {
      'CRITICAL' || 'ERROR' => theme.finance.danger,
      'WARNING' => theme.finance.warning,
      'DEBUG' => theme.textDim,
      _ => theme.primary,
    };
  }

  Future<void> _copyRequestId(String rid) async {
    await Clipboard.setData(ClipboardData(text: rid));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制请求编号 #$rid')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final lvColor = _levelColor(theme);
    final rid = widget.requestId?.trim();

    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: _hasDetail ? () => setState(() => _expanded = !_expanded) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _TinyTag(
                label: widget.level,
                color: lvColor,
                mono: true,
              ),
              const SizedBox(width: 6),
              _TinyTag(
                label: kLogSourceLabels[widget.source] ?? widget.source,
                color: dimInk,
              ),
              const SizedBox(width: 5),
              _TinyTag(
                label: kLogCategoryLabels[widget.category] ?? widget.category,
                color: dimInk,
              ),
              const Spacer(),
              Text(
                formatLogTimestamp(widget.createdAt),
                style: theme.monoStyle(fontSize: 10.5, color: dimInk),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.message,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: theme.text,
            ),
          ),
          if (widget.loggerName.isNotEmpty || (rid != null && rid.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (widget.loggerName.isNotEmpty)
                    Text(
                      widget.loggerName,
                      style: theme.monoStyle(fontSize: 10.5, color: dimInk),
                    ),
                  if (rid != null && rid.isNotEmpty)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.onTapRequestId != null) {
                          widget.onTapRequestId!(rid);
                        } else {
                          _copyRequestId(rid);
                        }
                      },
                      onLongPress: () => _copyRequestId(rid),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '#$rid',
                              style: theme.monoStyle(
                                fontSize: 10.5,
                                color: theme.primary,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(LucideIcons.copy, size: 10, color: theme.primary),
                          ],
                        ),
                      ),
                    ),
                  if (_hasDetail)
                    Icon(
                      _expanded
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      size: 14,
                      color: dimInk,
                    ),
                ],
              ),
            ),
          if (_expanded && _hasDetail) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: theme.divider),
            const SizedBox(height: 8),
            if (widget.contextMap.isNotEmpty)
              _CodeBlock(
                title: '结构化上下文',
                content: const JsonEncoder.withIndent('  ')
                    .convert(widget.contextMap),
                accent: theme.primary,
              ),
            if (widget.traceback != null && widget.traceback!.trim().isNotEmpty) ...[
              if (widget.contextMap.isNotEmpty) const SizedBox(height: 8),
              _CodeBlock(
                title: '异常堆栈（已脱敏）',
                content: widget.traceback!.trim(),
                accent: theme.finance.danger,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  const _TinyTag({
    required this.label,
    required this.color,
    this.mono = false,
  });

  final String label;
  final Color color;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: theme.isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: mono
            ? theme.monoStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              )
            : TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({
    required this.title,
    required this.content,
    required this.accent,
  });

  final String title;
  final String content;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: accent,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: theme.surfaceLow.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: theme.divider),
          ),
          child: SelectableText(
            content,
            style: theme.monoStyle(
              fontSize: 10.5,
              color: theme.text,
            ),
          ),
        ),
      ],
    );
  }
}
