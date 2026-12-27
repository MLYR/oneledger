import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../account_models.dart';
import '../account_providers.dart';

/// 呼出资金划转 / 信用卡一键还款弹窗。
Future<bool> showAccountTransferSheet(
  BuildContext context, {
  required List<AccountSummaryItem> accounts,
  AccountSummaryItem? fromAccount,
  AccountSummaryItem? toAccount,
  bool isRepayment = false,
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AccountTransferSheet(
      accounts: accounts.where((a) => !a.isArchived).toList(growable: false),
      initialFrom: fromAccount,
      initialTo: toAccount,
      isRepayment: isRepayment,
    ),
  );
  return ok == true;
}

class _AccountTransferSheet extends ConsumerStatefulWidget {
  const _AccountTransferSheet({
    required this.accounts,
    this.initialFrom,
    this.initialTo,
    required this.isRepayment,
  });

  final List<AccountSummaryItem> accounts;
  final AccountSummaryItem? initialFrom;
  final AccountSummaryItem? initialTo;
  final bool isRepayment;

  @override
  ConsumerState<_AccountTransferSheet> createState() =>
      _AccountTransferSheetState();
}

class _AccountTransferSheetState extends ConsumerState<_AccountTransferSheet> {
  String? _fromId;
  String? _toId;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _toAmountCtrl;
  late final TextEditingController _noteCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final accs = widget.accounts;
    if (widget.isRepayment && widget.initialTo != null) {
      // 还款模式默认锁定目标信用卡，并优先挑选非负债账户作为转出方。
      _toId = widget.initialTo!.id;
      final cashFallback = accs.firstWhere(
        (a) => a.id != _toId && !a.isLiability,
        orElse: () => accs.first,
      );
      _fromId = cashFallback.id == _toId ? null : cashFallback.id;
    } else {
      _fromId = widget.initialFrom?.id ?? (accs.isNotEmpty ? accs.first.id : null);
      final other = accs.where((a) => a.id != _fromId);
      _toId = widget.initialTo?.id ?? (other.isNotEmpty ? other.first.id : null);
    }

    // 信用卡还款自动预填当前待还金额（正值），免去手动核对。
    final presetDebt = widget.isRepayment &&
            widget.initialTo != null &&
            widget.initialTo!.debtAmount > Decimal.zero
        ? MoneyUtils.toApiString(
            widget.initialTo!.debtAmount,
            maxFractionDigits: 2,
          )
        : '';
    _amountCtrl = TextEditingController(text: presetDebt);
    _toAmountCtrl = TextEditingController();
    _noteCtrl = TextEditingController(
      text: widget.isRepayment && widget.initialTo != null
          ? '还款 ${widget.initialTo!.name}'
          : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _toAmountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  AccountSummaryItem? _find(String? id) {
    if (id == null) return null;
    for (final a in widget.accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> _submit() async {
    final from = _find(_fromId);
    final to = _find(_toId);
    if (from == null || to == null) {
      setState(() => _error = '请选择转出与转入账户');
      return;
    }
    if (from.id == to.id) {
      setState(() => _error = '转出与转入账户不能相同');
      return;
    }
    final amount = MoneyUtils.tryParse(_amountCtrl.text);
    if (amount == null || amount <= Decimal.zero) {
      setState(() => _error = '请输入大于 0 的金额');
      return;
    }
    Decimal? toAmount;
    // 跨币种划转时 toAmount 允许留空，交由后端按实时汇率折算。
    final crossCurrency = from.currency != to.currency;
    if (crossCurrency && _toAmountCtrl.text.trim().isNotEmpty) {
      toAmount = MoneyUtils.tryParse(_toAmountCtrl.text);
      if (toAmount == null || toAmount <= Decimal.zero) {
        setState(() => _error = '到账金额必须大于 0');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(accountRepositoryProvider).createTransferOrRepay(
            fromAccountId: from.id,
            toAccountId: to.id,
            amount: amount,
            currency: from.currency,
            toAmount: toAmount,
            occurredAt: DateTime.now(),
            note: _noteCtrl.text,
          );
      ref.invalidate(accountsSummaryProvider);
      ref.invalidate(accountDetailTxProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    final from = _find(_fromId);
    final to = _find(_toId);
    final crossCurrency =
        from != null && to != null && from.currency != to.currency;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottom + 12),
      child: OpticalSurfaceCard(
        borderRadius: theme.cornerRadius + 4,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    widget.isRepayment ? '信用卡还款' : '账户资金划转',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(LucideIcons.x, size: 19, color: theme.textDim),
                  ),
                ],
              ),
              if (widget.accounts.length < 2)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    '至少需要 2 个未归档账户才能发起划转或还款。',
                    style: TextStyle(fontSize: 13, color: theme.textDim),
                  ),
                )
              else ...[
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: theme.finance.danger),
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _fromId,
                  decoration: const InputDecoration(labelText: '转出账户'),
                  items: widget.accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.currency})'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) => setState(() => _fromId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _toId,
                  decoration: InputDecoration(
                    labelText: widget.isRepayment ? '还款信用卡' : '转入账户',
                  ),
                  items: widget.accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.currency})'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) => setState(() => _toId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: widget.isRepayment ? '还款金额' : '划转金额',
                    suffixText: from?.currency ?? 'CNY',
                  ),
                  style: theme.monoStyle(fontSize: 17),
                ),
                if (crossCurrency) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _toAmountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: '到账金额（可选，留空按实时汇率换算）',
                      suffixText: to.currency,
                    ),
                    style: theme.monoStyle(fontSize: 15),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(labelText: '备注（可选）'),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(widget.isRepayment ? '确认还款' : '确认划转'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
