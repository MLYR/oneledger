import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:uuid/uuid.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../auto_bookkeeping_models.dart';

/// 新增/编辑本地自动记账规则弹窗（返回编辑后的 [AutoRule]，或删除信号）。
class AutoRuleEditorSheet extends StatefulWidget {
  const AutoRuleEditorSheet({
    super.key,
    this.initialRule,
    this.onDelete,
  });

  final AutoRule? initialRule;
  final VoidCallback? onDelete;

  static Future<AutoRule?> show(
    BuildContext context, {
    AutoRule? initialRule,
    VoidCallback? onDelete,
  }) {
    final optical = OpticalTheme.of(context);
    final plain = OpticalTheme.plainSurfacesOf(context);
    final plates = OpticalTheme.platesOf(context);
    final frosted = OpticalTheme.frostedOf(context);
    final motionOff = OpticalTheme.motionOff(context);

    return showModalBottomSheet<AutoRule>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => OpticalTheme(
        data: optical,
        preferPlainSurfaces: plain,
        plateTransmission: plates,
        frosted: frosted,
        reduceMotion: motionOff,
        child: AutoRuleEditorSheet(
          initialRule: initialRule,
          onDelete: onDelete,
        ),
      ),
    );
  }

  @override
  State<AutoRuleEditorSheet> createState() => _AutoRuleEditorSheetState();
}

class _AutoRuleEditorSheetState extends State<AutoRuleEditorSheet> {
  static const _uuid = Uuid();
  static const _channels = <(String, String)>[
    ('any', '双通道'),
    ('notification', '通知栏'),
    ('accessibility', '无障碍'),
  ];
  static const _sources = <(String, String)>[
    ('any', '任意'),
    ('wechat', '微信'),
    ('alipay', '支付宝'),
    ('bank', '银行'),
    ('unionpay', '云闪付'),
  ];

  late final TextEditingController _nameCtrl;
  late final TextEditingController _keywordsCtrl;
  late final TextEditingController _excludeCtrl;
  late final TextEditingController _maxAmountCtrl;
  late final TextEditingController _noteCtrl;

  late String _channelFilter;
  late String _sourceAppFilter;
  late AutoTxDirection _txType;
  late AutoRuleAction _action;
  late bool _enabled;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final r = widget.initialRule;
    _nameCtrl = TextEditingController(text: r?.name ?? '');
    _keywordsCtrl = TextEditingController(text: r?.keywords.join(', ') ?? '');
    _excludeCtrl =
        TextEditingController(text: r?.excludeKeywords.join(', ') ?? '');
    _maxAmountCtrl = TextEditingController(
      text: r?.maxAmount != null
          ? MoneyUtils.toApiString(r!.maxAmount!, maxFractionDigits: 2)
          : '',
    );
    _noteCtrl = TextEditingController(text: r?.noteTemplate ?? '');
    _channelFilter = r?.channelFilter ?? 'any';
    _sourceAppFilter = r?.sourceAppFilter ?? 'any';
    _txType = r?.txType ?? AutoTxDirection.expense;
    _action = r?.action ?? AutoRuleAction.confirmOverlay;
    _enabled = r?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _keywordsCtrl.dispose();
    _excludeCtrl.dispose();
    _maxAmountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  List<String> _splitKeywords(String raw) {
    return raw
        .split(RegExp(r'[,，、\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = '请输入规则名称');
      return;
    }
    Decimal? maxAmount;
    final rawMax = _maxAmountCtrl.text.trim();
    if (rawMax.isNotEmpty) {
      final parsed = MoneyUtils.tryParse(rawMax);
      if (parsed == null || parsed <= Decimal.zero) {
        setState(() => _errorText = '金额上限须为正数');
        return;
      }
      maxAmount = MoneyUtils.roundHalfUp(parsed, 2);
    }

    final rule = AutoRule(
      ruleId: widget.initialRule?.ruleId ?? 'rule_${_uuid.v4()}',
      name: name,
      channelFilter: _channelFilter,
      sourceAppFilter: _sourceAppFilter,
      keywords: _splitKeywords(_keywordsCtrl.text),
      excludeKeywords: _splitKeywords(_excludeCtrl.text),
      txType: _txType,
      action: _action,
      enabled: _enabled,
      maxAmount: maxAmount,
      defaultAccountId: widget.initialRule?.defaultAccountId,
      defaultCategoryId: widget.initialRule?.defaultCategoryId,
      defaultCategoryName: widget.initialRule?.defaultCategoryName,
      noteTemplate: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      updatedAt: DateTime.now(),
    );
    Navigator.of(context).pop(rule);
  }

  Future<void> _confirmDelete() async {
    final ok = await OpticalConfirmDialog.show(
      context,
      title: '删除自动记账规则',
      message: '确定删除「${widget.initialRule?.name ?? ''}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (ok == null || !mounted) return;
    widget.onDelete?.call();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: OpticalSurfaceCard(
          borderRadius: theme.cornerRadius + 4,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      widget.initialRule == null ? '新增规则' : '编辑规则',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                    const Spacer(),
                    if (widget.initialRule != null && widget.onDelete != null)
                      IconButton(
                        tooltip: '删除规则',
                        onPressed: _confirmDelete,
                        icon: Icon(
                          LucideIcons.trash2,
                          size: 18,
                          color: theme.finance.danger,
                        ),
                      ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(LucideIcons.x, size: 19, color: theme.textDim),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: '规则名称'),
                ),
                const SizedBox(height: 12),
                _ChipSection(
                  label: '监听通道',
                  options: _channels,
                  selected: _channelFilter,
                  onSelected: (v) => setState(() => _channelFilter = v),
                ),
                const SizedBox(height: 10),
                _ChipSection(
                  label: '来源应用',
                  options: _sources,
                  selected: _sourceAppFilter,
                  onSelected: (v) => setState(() => _sourceAppFilter = v),
                ),
                const SizedBox(height: 10),
                Text('默认收支方向', style: TextStyle(fontSize: 12, color: theme.textDim)),
                const SizedBox(height: 6),
                TravelingGlassTabs(
                  labels: const ['支出', '收入'],
                  selectedIndex: _txType == AutoTxDirection.expense ? 0 : 1,
                  onSelected: (i) => setState(
                    () => _txType =
                        i == 0 ? AutoTxDirection.expense : AutoTxDirection.income,
                  ),
                ),
                const SizedBox(height: 10),
                Text('命中动作', style: TextStyle(fontSize: 12, color: theme.textDim)),
                const SizedBox(height: 6),
                TravelingGlassTabs(
                  labels: const ['悬浮窗确认', '白名单直写', '仅记录'],
                  selectedIndex: _action.index,
                  onSelected: (i) => setState(
                    () => _action = AutoRuleAction.values[i],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _keywordsCtrl,
                  decoration: const InputDecoration(
                    labelText: '包含关键词（逗号分隔，留空匹配全部）',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _excludeCtrl,
                  decoration: const InputDecoration(
                    labelText: '排除关键词（如 验证码, 退款）',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _maxAmountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: '单笔金额上限（可选，用于小额白名单）',
                    prefixText: '¥ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(labelText: '备注模板（可选）'),
                ),
                const SizedBox(height: 8),
                PreferenceSwitch(
                  title: Text('启用此规则', style: TextStyle(color: theme.text)),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _errorText!,
                    style: TextStyle(fontSize: 12.5, color: theme.finance.danger),
                  ),
                ],
                const SizedBox(height: 12),
                prism.FilledButton(
                  onPressed: _submit,
                  style: prism.ButtonStyle.from(
                    backgroundColor: theme.primary,
                    foregroundColor: theme.onPrimary,
                    minimumSize: const Size.fromHeight(46),
                  ),
                  child: const Text('保存规则'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipSection extends StatelessWidget {
  const _ChipSection({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: theme.textDim)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (value, title) in options)
              PreferenceChoice(
                label: Text(title),
                selected: selected == value,
                onSelected: (_) => onSelected(value),
              ),
          ],
        ),
      ],
    );
  }
}
