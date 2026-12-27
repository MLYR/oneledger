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

/// 呼出新建 / 编辑 / 校准账户半屏弹窗。
Future<bool> showAccountFormSheet(
  BuildContext context, {
  AccountSummaryItem? editing,
  bool focusCalibration = false,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AccountFormSheet(
      editing: editing,
      focusCalibration: focusCalibration,
    ),
  );
  return saved == true;
}

class _AccountFormSheet extends ConsumerStatefulWidget {
  const _AccountFormSheet({
    this.editing,
    this.focusCalibration = false,
  });

  final AccountSummaryItem? editing;
  final bool focusCalibration;

  @override
  ConsumerState<_AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<_AccountFormSheet> {
  static const _accountTypes = <(String, String)>[
    ('bank', '银行卡'),
    ('cash', '现金'),
    ('alipay', '支付宝'),
    ('wechat', '微信'),
    ('credit_card', '信用卡'),
    ('brokerage_cash', '券商资金'),
    ('exchange_cash', '交易所资金'),
  ];

  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  late final TextEditingController _creditLimitCtrl;
  late String _accountType;
  late String _currency;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _balanceCtrl = TextEditingController(
      text: e != null
          ? MoneyUtils.toApiString(e.currentBalance, maxFractionDigits: 2)
          : '0.00',
    );
    _creditLimitCtrl = TextEditingController(
      text: e?.creditLimit != null
          ? MoneyUtils.toApiString(e!.creditLimit!, maxFractionDigits: 2)
          : '',
    );
    _accountType = e?.accountType ?? 'bank';
    _currency = e?.currency ?? 'CNY';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _creditLimitCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入账户名称');
      return;
    }
    final parsedBalance = MoneyUtils.tryParse(_balanceCtrl.text);
    if (parsedBalance == null) {
      setState(() => _error = '余额格式无效，请输入数字');
      return;
    }
    Decimal? parsedLimit;
    if (_accountType == 'credit_card' &&
        _creditLimitCtrl.text.trim().isNotEmpty) {
      parsedLimit = MoneyUtils.tryParse(_creditLimitCtrl.text);
      if (parsedLimit == null || parsedLimit < Decimal.zero) {
        setState(() => _error = '信用额度必须为非负数字');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(accountRepositoryProvider);
      if (_isEdit) {
        final e = widget.editing!;
        final changedBalance = parsedBalance != e.currentBalance;
        await repo.updateAccount(
          e.id,
          name: name,
          creditLimit: parsedLimit,
          calibratedBalance: changedBalance ? parsedBalance : null,
        );
      } else {
        await repo.createAccount(
          name: name,
          accountType: _accountType,
          currency: _currency,
          initialBalance: parsedBalance,
          creditLimit: parsedLimit,
        );
      }
      ref.invalidate(accountsSummaryProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleArchive() async {
    final e = widget.editing;
    if (e == null) return;
    final action = e.isArchived ? '恢复启用' : '归档';
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '$action账户',
      message: e.isArchived
          ? '确认恢复「${e.name}」并纳入净资产统计？'
          : '确认归档「${e.name}」？历史流水保留，不再计入常规净资产展示。',
      confirmLabel: action,
      destructive: !e.isArchived,
    );
    if (confirmed != 'confirmed' || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(accountRepositoryProvider)
          .updateAccount(e.id, isArchived: !e.isArchived);
      ref.invalidate(accountsSummaryProvider);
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
    final title = !_isEdit
        ? '新建账户'
        : (widget.focusCalibration ? '校准账户余额' : '编辑账户');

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
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const Spacer(),
                  if (_isEdit)
                    TextButton.icon(
                      onPressed: _saving ? null : _toggleArchive,
                      icon: Icon(
                        widget.editing!.isArchived
                            ? LucideIcons.archiveRestore
                            : LucideIcons.archive,
                        size: 15,
                      ),
                      label: Text(widget.editing!.isArchived ? '取消归档' : '归档'),
                    ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(LucideIcons.x, size: 19, color: theme.textDim),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: theme.finance.danger),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: '账户名称'),
                textInputAction: TextInputAction.next,
              ),
              if (!_isEdit) ...[
                const SizedBox(height: 12),
                Text(
                  '账户类型',
                  style: TextStyle(fontSize: 12, color: theme.textDim),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _accountTypes.map((pair) {
                    final selected = _accountType == pair.$1;
                    return ChoiceChip(
                      label: Text(pair.$2),
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _accountType = pair.$1),
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: '币种'),
                  items: kSupportedCurrencies
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setState(() => _currency = v);
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _balanceCtrl,
                autofocus: widget.focusCalibration,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: _isEdit ? '当前余额 / 校准目标（信用卡欠款填负数）' : '初始余额',
                  suffixText: _currency,
                ),
                style: theme.monoStyle(fontSize: 15),
              ),
              if (_accountType == 'credit_card') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _creditLimitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: '信用额度（可选）',
                    suffixText: _currency,
                  ),
                  style: theme.monoStyle(fontSize: 15),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEdit ? '保存更改' : '创建账户'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
