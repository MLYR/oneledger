import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../ledger_models.dart';
import '../ledger_providers.dart';

/// 交易流水详情抽屉：支持在线编辑金额 / 分类 / 日期 / 备注及二次确认删除。
class TransactionDetailSheet extends ConsumerStatefulWidget {
  const TransactionDetailSheet({super.key, required this.transaction});

  final LedgerTransaction transaction;

  static Future<bool?> show(
    BuildContext context, {
    required LedgerTransaction transaction,
  }) {
    // 显式透传 OpticalTheme 主题快照，避免 BottomSheet 路由丢失材质与减动效配置。
    final optical = OpticalTheme.of(context);
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpticalTheme(
        data: optical,
        preferPlainSurfaces: OpticalTheme.plainSurfacesOf(context),
        plateTransmission: OpticalTheme.platesOf(context),
        frosted: OpticalTheme.frostedOf(context),
        reduceMotion: OpticalTheme.motionOff(context),
        child: TransactionDetailSheet(transaction: transaction),
      ),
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2015, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: OpticalThemeData.uiLocale,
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
    final catRoots = categories.where((c) => c.flowType == tx.txType);
    final catItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(value: '', child: Text('未分类')),
      for (final r in catRoots) ...[
        DropdownMenuItem<String>(value: r.id, child: Text(r.name)),
        for (final ch in r.children)
          DropdownMenuItem<String>(
            value: ch.id,
            child: Text('${r.name} / ${ch.name}'),
          ),
      ],
    ];
    final safeCat =
        (_categoryId != null && catItems.any((e) => e.value == _categoryId))
            ? _categoryId!
            : '';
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
        MediaQuery.viewInsetsOf(context).bottom + 12,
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
                  IconButton(
                    tooltip: '关闭',
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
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
                DropdownButtonFormField<String>(
                  initialValue: safeCat,
                  isExpanded: true,
                  decoration: _deco(theme, '分类'),
                  items: catItems,
                  onChanged: _isLinkedInvest || _saving
                      ? null
                      : (v) => setState(
                            () => _categoryId =
                                (v == null || v.isEmpty) ? null : v,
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
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.finance.danger,
                        side: BorderSide(
                          color: theme.finance.danger.withValues(alpha: 0.45),
                        ),
                      ),
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(LucideIcons.trash2, size: 15),
                      label: const Text('删除'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('保存修改'),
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
