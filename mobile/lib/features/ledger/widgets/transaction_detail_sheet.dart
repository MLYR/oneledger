import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../../shared/optical_calendar_dialog.dart';
import '../ledger_models.dart';
import '../ledger_providers.dart';
import 'category_cascader_sheet.dart';

/// 交易流水详情抽屉：支持在线编辑金额 / 分类 / 日期 / 备注及二次确认删除。
class TransactionDetailSheet extends ConsumerStatefulWidget {
  const TransactionDetailSheet({super.key, required this.transaction});

  final LedgerTransaction transaction;

  static Future<bool?> show(
    BuildContext context, {
    required LedgerTransaction transaction,
  }) {
    return showOpticalBottomSheet<bool>(
      context: context,
      builder: (_) => TransactionDetailSheet(transaction: transaction),
    );
  }

  @override
  ConsumerState<TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<TransactionDetailSheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _occurredAt;
  String? _categoryId;
  bool _saving = false;
  String? _error;

  // 投资联动流水只读锁死，须回投资持仓详情修改以保证持仓成本与余额原子一致。
  bool get _isLinkedInvest => widget.transaction.source == 'investment_link';

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    _amountCtrl = TextEditingController(
      text: MoneyUtils.toApiString(tx.amount, maxFractionDigits: 2),
    );
    _noteCtrl = TextEditingController(text: tx.note ?? '');
    _occurredAt = tx.occurredAt.toLocal();
    _categoryId = tx.categoryId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  InputDecoration _deco(OpticalThemeData theme, String label, {String? prefix}) =>
      InputDecoration(
        labelText: label,
        prefixText: prefix,
        filled: true,
        fillColor: theme.surfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.divider),
        ),
      );

  Future<void> _pickDate() async {
    final picked = await showOpticalSingleDateDialog(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2015, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      title: '选择记账日期',
    );
    if (picked == null) return;
    setState(() {
      _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
      );
    });
  }

  Future<void> _save() async {
    final amount = MoneyUtils.tryParse(_amountCtrl.text);
    if (amount == null || amount <= Decimal.zero) {
      setState(() => _error = '请输入大于 0 的有效金额');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(ledgerRepositoryProvider).updateTransaction(
            widget.transaction.id,
            amount: amount,
            note: _noteCtrl.text,
            occurredAt: _occurredAt,
            categoryId:
                widget.transaction.txType == 'transfer' ? null : _categoryId,
            includeCategoryId: widget.transaction.txType != 'transfer',
          );
      invalidateAfterLedgerMutation(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存流水修改')),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = '保存修改失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    // 后端在同事务内原子回滚 accounts.current_balance 与区间日快照现金。
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '删除账单流水',
      message: '删除后将原子回滚对应账户余额与日快照现金，是否继续？',
      confirmLabel: '确认删除',
      destructive: true,
    );
    if (confirmed != 'confirmed') return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(ledgerRepositoryProvider)
          .deleteTransaction(widget.transaction.id);
      invalidateAfterLedgerMutation(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除账单流水')),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = '删除失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final tx = widget.transaction;
    final accounts =
        ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories =
        ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final accMap = <String, String>{for (final a in accounts) a.id: a.name};
    final catRoots =
        categories.where((c) => c.flowType == tx.txType).toList(growable: false);
    final selectedCatLabel =
        CategoryNode.findDisplayName(catRoots, _categoryId) ?? '未分类';
    final selectedCatIcon = CategoryNode.findIcon(catRoots, _categoryId);
    final typeLabel = switch (tx.txType) {
      'income' => '收入',
      'transfer' => '转账',
      _ => '支出',
    };
    final accLine = tx.txType == 'transfer' && tx.toAccountId != null
        ? '${accMap[tx.accountId] ?? '账户'} → ${accMap[tx.toAccountId!] ?? '账户'}'
        : (accMap[tx.accountId] ?? '未知账户');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        opticalSheetBottomPadding(context),
      ),
      child: OpticalSurfaceCard(
        heroHighlight: true,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.textDim.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '$typeLabel详情',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tx.sourceLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryOnContainer,
                      ),
                    ),
                  ),
                  const Spacer(),
                  OpticalIconAction.close(
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Text(
                '账户：$accLine · 币种 ${tx.currency}',
                style: TextStyle(fontSize: 12, color: theme.textDim),
              ),
              if (_isLinkedInvest) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.finance.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '此流水由投资事件自动联动生成，如需调整请前往投资持仓详情页操作。',
                    style: TextStyle(fontSize: 12, color: theme.text),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _amountCtrl,
                enabled: !_isLinkedInvest && !_saving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: theme.monoStyle(fontSize: 20, fontWeight: FontWeight.w700),
                decoration: _deco(
                  theme,
                  '金额',
                  prefix: '${MoneyUtils.currencySymbol(tx.currency)} ',
                ),
              ),
              if (tx.txType != 'transfer') ...[
                const SizedBox(height: 12),
                InkWell(
                  key: const ValueKey('tx_detail_category_picker'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _isLinkedInvest || _saving
                      ? null
                      : () async {
                          final picked = await showCategoryCascaderSheet(
                            context: context,
                            roots: catRoots,
                            txType: tx.txType,
                            selectedCategoryId: _categoryId,
                          );
                          if (picked == null || !mounted) return;
                          setState(
                            () => _categoryId = picked.isEmpty ? null : picked,
                          );
                        },
                  child: InputDecorator(
                    decoration: _deco(theme, '分类'),
                    child: Row(
                      children: [
                        CategoryIconBadge(
                          iconKey: selectedCatIcon,
                          txType: tx.txType,
                          size: 22,
                          borderRadius: 6,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            selectedCatLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: theme.text,
                            ),
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronDown,
                          size: 16,
                          color: theme.textDim,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _isLinkedInvest || _saving ? null : _pickDate,
                child: InputDecorator(
                  decoration: _deco(theme, '交易日期'),
                  child: Row(
                    children: [
                      Icon(LucideIcons.calendar, size: 15, color: theme.textDim),
                      const SizedBox(width: 8),
                      Text(
                        '${DateRangeFilter.formatYmd(_occurredAt)} '
                        '${_occurredAt.hour.toString().padLeft(2, '0')}:'
                        '${_occurredAt.minute.toString().padLeft(2, '0')}',
                        style: theme.monoStyle(fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                enabled: !_isLinkedInvest && !_saving,
                maxLines: 2,
                decoration: _deco(theme, '备注'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: theme.finance.danger),
                ),
              ],
              if (!_isLinkedInvest) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    OpticalButton(
                      label: '删除',
                      icon: LucideIcons.trash2,
                      variant: OpticalButtonVariant.danger,
                      size: OpticalButtonSize.md,
                      onPressed: _saving ? null : _delete,
                    ),
                    const Spacer(),
                    OpticalButton(
                      label: '保存修改',
                      variant: OpticalButtonVariant.primary,
                      size: OpticalButtonSize.md,
                      loading: _saving,
                      onPressed: _save,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
