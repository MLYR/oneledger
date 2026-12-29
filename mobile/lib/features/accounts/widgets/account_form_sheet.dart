import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/account_channel_badge.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../overview/overview_providers.dart';
import '../account_models.dart';
import '../account_providers.dart';

/// 呼出新建 / 编辑 / 校准账户半屏弹窗；返回 `'saved'` / `'deleted'` / `null`。
Future<String?> showAccountFormSheet(
  BuildContext context, {
  AccountSummaryItem? editing,
  bool focusCalibration = false,
}) {
  return showOpticalBottomSheet<String>(
    context: context,
    builder: (_) => _AccountFormSheet(
      editing: editing,
      focusCalibration: focusCalibration,
    ),
  );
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
  late final TextEditingController _calNoteCtrl;
  late String _accountType;
  late String _currency;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.editing != null;

  Decimal? get _parsedDiff {
    final e = widget.editing;
    if (e == null) return null;
    final parsed = MoneyUtils.tryParse(_balanceCtrl.text);
    return parsed == null ? null : parsed - e.currentBalance;
  }

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _balanceCtrl = TextEditingController(
      text: e != null
          ? MoneyUtils.toApiString(e.currentBalance, maxFractionDigits: 2)
          : '0.00',
    )..addListener(() {
        if (mounted) setState(() {});
      });
    _creditLimitCtrl = TextEditingController(
      text: e?.creditLimit != null
          ? MoneyUtils.toApiString(e!.creditLimit!, maxFractionDigits: 2)
          : '',
    );
    _calNoteCtrl = TextEditingController();
    _accountType = e?.accountType ?? 'bank';
    _currency = e?.currency ?? 'CNY';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _creditLimitCtrl.dispose();
    _calNoteCtrl.dispose();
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
        await repo.updateAccount(e.id, name: name, creditLimit: parsedLimit);
        if (changedBalance) {
          await repo.calibrateAccount(
            e.id,
            targetBalance: parsedBalance,
            note: _calNoteCtrl.text.trim(),
          );
          ref.invalidate(accountCalibrationsProvider(e.id));
        }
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
      unawaited(refreshOverviewAll(ref));
      if (mounted) Navigator.of(context).pop('saved');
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
      if (mounted) Navigator.of(context).pop('saved');
    } on ApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteArchived() async {
    final e = widget.editing;
    if (e == null || !e.isArchived) return;
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '永久删除已归档账户',
      message: '确认永久删除「${e.name}」及其关联历史流水与校准记录？此操作不可撤销。',
      confirmLabel: '永久删除',
      destructive: true,
    );
    if (confirmed != 'confirmed' || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(accountRepositoryProvider).deleteAccountPermanently(e.id);
      ref.invalidate(accountsSummaryProvider);
      unawaited(refreshOverviewAll(ref));
      if (mounted) Navigator.of(context).pop('deleted');
    } on ApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final bottom = opticalSheetBottomPadding(context);
    final title = !_isEdit
        ? '新建账户'
        : (widget.focusCalibration ? '校准账户余额' : '编辑账户');

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottom),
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
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  if (_isEdit) ...[
                    OpticalButton(
                      label: widget.editing!.isArchived ? '取消归档' : '归档',
                      icon: widget.editing!.isArchived
                          ? LucideIcons.archiveRestore
                          : LucideIcons.archive,
                      variant: OpticalButtonVariant.ghost,
                      size: OpticalButtonSize.xs,
                      onPressed: _saving ? null : _toggleArchive,
                    ),
                    const SizedBox(width: 4),
                  ],
                  OpticalIconAction.close(
                    onPressed: () => Navigator.of(context).pop(null),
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
                      avatar: AccountChannelIcon(
                        accountType: pair.$1,
                        size: 15,
                      ),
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
              if (_isEdit && (widget.focusCalibration || (_parsedDiff ?? Decimal.zero) != Decimal.zero)) ...[
                const SizedBox(height: 10),
                if (_parsedDiff != null && _parsedDiff != Decimal.zero)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: theme.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '校准差额：${MoneyUtils.formatCurrency(_parsedDiff!, currency: _currency, showPlus: true)}（将写入校准记录）',
                      style: theme.monoStyle(fontSize: 11.5, color: theme.primaryOnContainer),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _calNoteCtrl,
                  decoration: const InputDecoration(
                    labelText: '校准原因 / 备注（留痕审计）',
                    hintText: '例如：对账发现遗漏手续费',
                  ),
                ),
              ],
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
              OpticalButton(
                label: _isEdit ? '保存更改' : '创建账户',
                variant: OpticalButtonVariant.primary,
                size: OpticalButtonSize.lg,
                expand: true,
                loading: _saving,
                onPressed: _submit,
              ),
              if (_isEdit && widget.editing!.isArchived) ...[
                const SizedBox(height: 8),
                OpticalButton(
                  label: '永久删除该已归档账户',
                  icon: LucideIcons.trash2,
                  variant: OpticalButtonVariant.danger,
                  size: OpticalButtonSize.md,
                  expand: true,
                  onPressed: _saving ? null : _deleteArchived,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
