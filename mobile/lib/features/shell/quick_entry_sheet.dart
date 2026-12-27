import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_providers.dart';
import '../ledger/widgets/quick_entry_sections.dart';
import 'quick_entry_keypad.dart';
import 'shell_state.dart';

/// 中央悬浮 `+` 呼出的手动记一笔半屏抽屉（内置纯 Decimal 键盘与离线 Outbox 队列）。
class QuickEntrySheet extends ConsumerStatefulWidget {
  const QuickEntrySheet({super.key, this.prefill});

  final QuickEntryPrefill? prefill;

  @override
  ConsumerState<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends ConsumerState<QuickEntrySheet> {
  // 持久化上次记账账户 ID，连续记账时自动回填降低选择成本。
  static const _kLastAccountIdKey = 'ol_ledger_last_account_id';

  late int _txTypeIndex;
  late String _expr;
  late DateTime _occurredAt;
  late final TextEditingController _noteCtrl;
  String? _accountId;
  String? _toAccountId;
  String? _selectedParentId;
  String? _selectedCategoryId;
  bool _saving = false;
  String? _error;

  String get _txType =>
      const ['expense', 'income', 'transfer'][_txTypeIndex.clamp(0, 2)];

  @override
  void initState() {
    super.initState();
    final pre = widget.prefill;
    _txTypeIndex =
        pre?.txType == 'income' ? 1 : (pre?.txType == 'transfer' ? 2 : 0);
    _expr = pre?.amount != null && pre!.amount! > Decimal.zero
        ? MoneyUtils.toApiString(pre.amount!, maxFractionDigits: 2)
        : '';
    _occurredAt = (pre?.occurredAt ?? DateTime.now()).toLocal();
    _noteCtrl = TextEditingController(text: pre?.note ?? '');
    _accountId = pre?.accountId ??
        ref.read(sharedPreferencesProvider)?.getString(_kLastAccountIdKey);
    _toAccountId = pre?.toAccountId;
    _selectedCategoryId = pre?.categoryId;
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _onDigit(String d) => setState(() {
        _error = null;
        if (d == '.') {
          final tail = _expr.split(RegExp(r'[+−-]')).last;
          if (!tail.contains('.')) {
            _expr = tail.isEmpty ? '${_expr}0.' : '$_expr.';
          }
        } else if (_expr == '0') {
          _expr = d;
        } else if (_expr.length < 24) {
          _expr = '$_expr$d';
        }
      });

  void _onOperator(String op) => setState(() {
        _error = null;
        if (_expr.isEmpty) return;
        final isTrailingOp =
            _expr.endsWith('+') || _expr.endsWith('−') || _expr.endsWith('-');
        _expr = isTrailingOp
            ? '${_expr.substring(0, _expr.length - 1)}$op'
            : '$_expr$op';
      });

  void _onBackspace() {
    if (_expr.isEmpty) return;
    setState(() {
      _error = null;
      _expr = _expr.substring(0, _expr.length - 1);
    });
  }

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

  String? _resolveAccountId(List<AccountOption> accounts) {
    if (accounts.isEmpty) return null;
    if (_accountId != null && accounts.any((a) => a.id == _accountId)) {
      return _accountId;
    }
    return accounts.first.id;
  }

  Future<void> _submit(List<AccountOption> accounts) async {
    final amount = QuickEntryKeypad.evaluateAmountExpression(_expr);
    if (amount <= Decimal.zero) {
      setState(() => _error = '请输入大于 0 的金额');
      return;
    }
    final activeId = _resolveAccountId(accounts);
    if (activeId == null) {
      setState(() => _error = '请先创建或选择账户');
      return;
    }
    // 转账分支强制置空分类并校验转出/转入账户互异，防同户自转。
    String? toId;
    if (_txType == 'transfer') {
      toId = _toAccountId ??
          accounts.where((a) => a.id != activeId).firstOrNull?.id;
      if (toId == null || toId == activeId) {
        setState(() => _error = '转账需选择不同的转入账户');
        return;
      }
    }
    final currency =
        accounts.where((a) => a.id == activeId).firstOrNull?.currency ?? 'CNY';

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await ref.read(ledgerRepositoryProvider).createTransaction(
            txType: _txType,
            accountId: activeId,
            toAccountId: toId,
            categoryId: _txType == 'transfer' ? null : _selectedCategoryId,
            amount: amount,
            currency: currency,
            occurredAt: _occurredAt,
            note: _noteCtrl.text,
          );
      ref
          .read(sharedPreferencesProvider)
          ?.setString(_kLastAccountIdKey, activeId);
      // 写入成功或离线入 Outbox 均刷新关联视图与待发角标。
      invalidateAfterLedgerMutation(ref);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            res.queuedOffline ? '已离线暂存待发队列' : (res.message ?? '记账成功'),
          ),
        ),
      );
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = '保存失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final accounts =
        ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories =
        ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final activeId = _resolveAccountId(accounts);
    final currency =
        accounts.where((a) => a.id == activeId).firstOrNull?.currency ?? 'CNY';
    final catRoots =
        categories.where((c) => c.flowType == _txType).toList(growable: false);
    final activeParent = _selectedParentId != null
        ? catRoots.where((r) => r.id == _selectedParentId).firstOrNull
        : CategoryNode.findRootParent(catRoots, _selectedCategoryId);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final padBottom = bottomInset > 0
        ? bottomInset + 8
        : MediaQuery.paddingOf(context).bottom + 8;

    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, padBottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
        child: OpticalSurfaceCard(
          borderRadius: theme.cornerRadius + 4,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.textDim.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const QuickEntryHeader(),
                const SizedBox(height: 8),
                TravelingGlassTabs(
                  labels: const ['支出', '收入', '转账'],
                  compact: true,
                  selectedIndex: _txTypeIndex,
                  onSelected: (i) => setState(() {
                    _txTypeIndex = i;
                    _selectedParentId = null;
                    _selectedCategoryId = null;
                  }),
                ),
                const SizedBox(height: 10),
                QuickEntryAmountBar(
                  currency: currency,
                  expression: _expr,
                  evaluated: QuickEntryKeypad.evaluateAmountExpression(_expr),
                  hasOperator: QuickEntryKeypad.hasExpressionOperator(_expr),
                ),
                const SizedBox(height: 10),
                QuickEntryAccountDateRow(
                  txType: _txType,
                  accounts: accounts,
                  activeAccountId: activeId,
                  toAccountId: _toAccountId,
                  occurredAt: _occurredAt,
                  onAccountChanged: (v) => setState(() => _accountId = v),
                  onToAccountChanged: (v) => setState(() => _toAccountId = v),
                  onPickDate: _pickDate,
                ),
                if (_txType != 'transfer' && catRoots.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  QuickEntryCategoryPicker(
                    roots: catRoots,
                    activeParent: activeParent,
                    selectedCategoryId: _selectedCategoryId,
                    onSelectParent: (parent) => setState(() {
                      _selectedParentId = parent.id;
                      _selectedCategoryId = parent.id;
                    }),
                    onSelectChild: (parent, child, selected) => setState(() {
                      _selectedCategoryId = selected ? child.id : parent.id;
                    }),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(
                    hintText: '添加备注...',
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: theme.finance.danger),
                  ),
                ],
                const SizedBox(height: 10),
                QuickEntryKeypad(
                  onDigit: _onDigit,
                  onOperator: _onOperator,
                  onBackspace: _onBackspace,
                  onClear: () => setState(() {
                    _expr = '';
                    _error = null;
                  }),
                  onSave: () => _submit(accounts),
                  isSaving: _saving,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
