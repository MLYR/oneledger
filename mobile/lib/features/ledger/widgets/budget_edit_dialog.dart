import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';
import '../ledger_providers.dart';

/// 新增/编辑月度预算弹窗（`PUT /budgets`）。
class BudgetEditDialog extends ConsumerStatefulWidget {
  const BudgetEditDialog({
    super.key,
    required this.yearMonth,
    required this.expenseCategories,
    this.existing,
    this.defaultCurrency = 'CNY',
  });

  final String yearMonth;
  final List<CategoryNode> expenseCategories;
  final BudgetItem? existing;
  final String defaultCurrency;

  static Future<bool?> show(
    BuildContext context, {
    required String yearMonth,
    required List<CategoryNode> expenseCategories,
    BudgetItem? existing,
    String defaultCurrency = 'CNY',
  }) {
    return showOpticalDialog<bool>(
      context: context,
      builder: (_) => BudgetEditDialog(
        yearMonth: yearMonth,
        expenseCategories: expenseCategories,
        existing: existing,
        defaultCurrency: defaultCurrency,
      ),
    );
  }

  @override
  ConsumerState<BudgetEditDialog> createState() => _BudgetEditDialogState();
}

class _BudgetEditDialogState extends ConsumerState<BudgetEditDialog> {
  static const _kTotalKey = '__TOTAL__';

  late String _selectedKey;
  late final TextEditingController _amountCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.existing?.categoryId ?? _kTotalKey;
    _amountCtrl = TextEditingController(
      text: widget.existing != null
          ? MoneyUtils.toApiString(widget.existing!.amountLimit,
              maxFractionDigits: 2)
          : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = MoneyUtils.tryParse(_amountCtrl.text);
    if (amount == null || amount <= Decimal.zero) {
      setState(() => _error = '请输入大于 0 的预算金额');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(ledgerRepositoryProvider).upsertBudget(
            categoryId: _selectedKey == _kTotalKey ? null : _selectedKey,
            yearMonth: widget.yearMonth,
            amountLimit: amount,
            currency: widget.existing?.currency ?? widget.defaultCurrency,
          );
      invalidateAfterLedgerMutation(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = '保存预算失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final isEdit = widget.existing != null;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? '编辑预算额度' : '设置月度预算',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  OpticalIconAction.close(
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Text(
                '预算月份：${widget.yearMonth}',
                style: TextStyle(fontSize: 12, color: theme.textDim),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _selectedKey,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: '预算范围',
                  filled: true,
                  fillColor: theme.surfaceRaised,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: theme.divider),
                  ),
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: _kTotalKey,
                    child: Text('月度总预算（全部支出）'),
                  ),
                  for (final cat in widget.expenseCategories)
                    DropdownMenuItem<String>(
                      value: cat.id,
                      child: Text(cat.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: isEdit || _saving
                    ? null
                    : (val) {
                        if (val != null) setState(() => _selectedKey = val);
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: theme.monoStyle(fontSize: 16, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  labelText: '预算金额',
                  prefixText: '${MoneyUtils.currencySymbol(widget.existing?.currency ?? widget.defaultCurrency)} ',
                  filled: true,
                  fillColor: theme.surfaceRaised,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: theme.divider),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: theme.finance.danger),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OpticalButton(
                    label: '取消',
                    variant: OpticalButtonVariant.ghost,
                    size: OpticalButtonSize.md,
                    muted: true,
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  OpticalButton(
                    label: '保存',
                    variant: OpticalButtonVariant.primary,
                    size: OpticalButtonSize.md,
                    loading: _saving,
                    onPressed: _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
