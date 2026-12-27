import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';
import '../ledger_providers.dart';

/// 新增/编辑周期账单规则弹窗。
class RecurringEditDialog extends ConsumerStatefulWidget {
  const RecurringEditDialog({
    super.key,
    required this.accounts,
    required this.categories,
    this.existing,
  });

  final List<AccountOption> accounts;
  final List<CategoryNode> categories;
  final RecurringRuleItem? existing;

  static Future<bool?> show(
    BuildContext context, {
    required List<AccountOption> accounts,
    required List<CategoryNode> categories,
    RecurringRuleItem? existing,
  }) {
    return showOpticalDialog<bool>(
      context: context,
      builder: (_) => RecurringEditDialog(
        accounts: accounts,
        categories: categories,
        existing: existing,
      ),
    );
  }

  @override
  ConsumerState<RecurringEditDialog> createState() =>
      _RecurringEditDialogState();
}

class _RecurringEditDialogState extends ConsumerState<RecurringEditDialog> {
  static const _cronPresets = <(String, String)>[
    ('每月1日', '0 9 1 * *'),
    ('每月15日', '0 9 15 * *'),
    ('每周一', '0 9 * * 1'),
    ('每天', '0 9 * * *'),
  ];

  late final TextEditingController _nameCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _cronCtrl;
  late String _txType;
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _amountCtrl = TextEditingController(
      text: e != null
          ? MoneyUtils.toApiString(e.amount, maxFractionDigits: 2)
          : '',
    );
    _cronCtrl = TextEditingController(text: e?.cronExpr ?? '0 9 1 * *');
    _txType = e?.txType ?? 'expense';
    _accountId = e?.accountId ?? widget.accounts.firstOrNull?.id;
    _toAccountId = e?.toAccountId ??
        widget.accounts.where((a) => a.id != _accountId).firstOrNull?.id;
    _categoryId = e?.categoryId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _cronCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final amount = MoneyUtils.tryParse(_amountCtrl.text);
    final cron = _cronCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入规则名称');
      return;
    }
    if (amount == null || amount <= Decimal.zero) {
      setState(() => _error = '请输入大于 0 的金额');
      return;
    }
    if (_accountId == null) {
      setState(() => _error = '请选择账户');
      return;
    }
    if (_txType == 'transfer' &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      setState(() => _error = '转账必须选择不同的转入账户');
      return;
    }
    if (cron.split(RegExp(r'\s+')).length != 5) {
      setState(() => _error = '请输入 5 段标准 Cron 表达式');
      return;
    }

    final acc = widget.accounts.where((a) => a.id == _accountId).firstOrNull;
    final currency = acc?.currency ?? 'CNY';

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(ledgerRepositoryProvider);
      if (widget.existing == null) {
        await repo.createRecurringRule(
          name: name,
          txType: _txType,
          accountId: _accountId!,
          toAccountId: _txType == 'transfer' ? _toAccountId : null,
          categoryId: _txType == 'transfer' ? null : _categoryId,
          amount: amount,
          currency: currency,
          cronExpr: cron,
        );
      } else {
        await repo.updateRecurringRule(
          widget.existing!.id,
          name: name,
          txType: _txType,
          accountId: _accountId,
          toAccountId: _txType == 'transfer' ? _toAccountId : null,
          includeToAccountId: true,
          categoryId: _txType == 'transfer' ? null : _categoryId,
          includeCategoryId: true,
          amount: amount,
          currency: currency,
          cronExpr: cron,
        );
      }
      invalidateAfterLedgerMutation(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = '保存周期账单失败');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final catRoots = widget.categories
        .where((c) => c.flowType == _txType)
        .toList(growable: false);
    final flatCats = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(value: '', child: Text('不指定分类')),
      for (final r in catRoots) ...[
        DropdownMenuItem<String>(value: r.id, child: Text(r.name)),
        for (final ch in r.children)
          DropdownMenuItem<String>(
            value: ch.id,
            child: Text('${r.name} / ${ch.name}'),
          ),
      ],
    ];
    final validCatIds = flatCats.map((e) => e.value).toSet();
    final safeCatVal =
        (_categoryId != null && validCatIds.contains(_categoryId))
            ? _categoryId!
            : '';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          padding: const EdgeInsets.all(18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.existing == null ? '新增周期账单' : '编辑周期账单',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: theme.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed:
                          _saving ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TravelingGlassTabs(
                  labels: const ['支出', '收入', '转账'],
                  compact: true,
                  selectedIndex: switch (_txType) {
                    'income' => 1,
                    'transfer' => 2,
                    _ => 0,
                  },
                  onSelected: (i) {
                    setState(() {
                      _txType = switch (i) {
                        1 => 'income',
                        2 => 'transfer',
                        _ => 'expense',
                      };
                      _categoryId = null;
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: _inputDecoration(theme, '规则名称（如 房租 / 工资）'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: theme.monoStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  decoration: _inputDecoration(theme, '金额'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _accountId,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    theme,
                    _txType == 'transfer' ? '转出账户' : '账户',
                  ),
                  items: [
                    for (final a in widget.accounts)
                      DropdownMenuItem<String>(
                        value: a.id,
                        child: Text('${a.name} (${a.currency})'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                ),
                if (_txType == 'transfer') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _toAccountId,
                    isExpanded: true,
                    decoration: _inputDecoration(theme, '转入账户'),
                    items: [
                      for (final a in widget.accounts)
                        DropdownMenuItem<String>(
                          value: a.id,
                          child: Text('${a.name} (${a.currency})'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _toAccountId = v),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: safeCatVal,
                    isExpanded: true,
                    decoration: _inputDecoration(theme, '分类'),
                    items: flatCats,
                    onChanged: (v) =>
                        setState(() => _categoryId = (v == null || v.isEmpty) ? null : v),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in _cronPresets)
                      ActionChip(
                        label: Text(
                          preset.$1,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onPressed: () {
                          setState(() => _cronCtrl.text = preset.$2);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _cronCtrl,
                  style: theme.monoStyle(fontSize: 13),
                  decoration: _inputDecoration(theme, 'Cron 表达式（分 时 日 月 周）'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: theme.finance.danger),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed:
                          _saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('保存'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(OpticalThemeData theme, String label) {
    return InputDecoration(
      labelText: label,
      isDense: true,
      filled: true,
      fillColor: theme.surfaceRaised,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.divider),
      ),
    );
  }
}
