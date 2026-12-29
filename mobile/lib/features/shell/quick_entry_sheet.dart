// 中央悬浮 `+` 呼出的手动记一笔抽屉：顶部三态、4 列大图标分类下钻、底部一体化输入条与键盘。
import 'dart:math' as math;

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
import '../ledger/widgets/quick_entry_category_grid.dart';
import '../ledger/widgets/quick_entry_sections.dart';
import '../shared/optical_calendar_dialog.dart';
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
  late final FocusNode _noteFocus;
  bool _noteFocused = false;
  bool _imeWasVisible = false;
  String? _accountId;
  String? _toAccountId;
  String? _drilledParentId;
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
    _noteFocus = FocusNode()..addListener(_onNoteFocusChanged);
    _accountId = pre?.accountId ??
        ref.read(sharedPreferencesProvider)?.getString(_kLastAccountIdKey);
    _toAccountId = pre?.toAccountId;
    _selectedCategoryId = pre?.categoryId;
  }

  void _onNoteFocusChanged() {
    if (!mounted || _noteFocus.hasFocus == _noteFocused) return;
    setState(() => _noteFocused = _noteFocus.hasFocus);
  }

  @override
  void dispose() {
    _noteFocus.removeListener(_onNoteFocusChanged);
    _noteFocus.dispose();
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

  Future<void> _pickAccount(
    List<AccountOption> accounts, {
    required bool isTarget,
  }) async {
    if (accounts.isEmpty) return;
    final activeId = _resolveAccountId(accounts);
    final options = isTarget
        ? accounts.where((a) => a.id != activeId).toList(growable: false)
        : accounts;
    final picked = await showQuickEntryAccountPicker(
      context: context,
      accounts: options,
      selectedId: isTarget ? _resolveToAccountId(accounts, activeId) : activeId,
      title: isTarget ? '选择转入账户' : (_txType == 'transfer' ? '选择转出账户' : '选择账户'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isTarget) {
        _toAccountId = picked;
      } else {
        _accountId = picked;
        if (_toAccountId == picked) _toAccountId = null;
      }
    });
  }

  String? _resolveAccountId(List<AccountOption> accounts) {
    if (accounts.isEmpty) return null;
    if (_accountId != null && accounts.any((a) => a.id == _accountId)) {
      return _accountId;
    }
    return accounts.first.id;
  }

  String? _resolveToAccountId(List<AccountOption> accounts, String? fromId) {
    if (_toAccountId != null &&
        _toAccountId != fromId &&
        accounts.any((a) => a.id == _toAccountId)) {
      return _toAccountId;
    }
    return accounts.where((a) => a.id != fromId).firstOrNull?.id;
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
      toId = _resolveToAccountId(accounts, activeId);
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
    final mqSize = MediaQuery.sizeOf(context);
    final viewPadBottom = MediaQuery.viewPaddingOf(context).bottom;
    final viewInset = MediaQuery.viewInsetsOf(context).bottom;
    // 记录软键盘是否曾实际抬起；系统收起键将其压回 0 时同步失焦以恢复自绘数字键盘。
    if (viewInset > 48) {
      _imeWasVisible = true;
    } else if (_imeWasVisible && viewInset == 0 && _noteFocused) {
      _imeWasVisible = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _noteFocus.hasFocus) _noteFocus.unfocus();
      });
    }
    final accounts = ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories = ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final activeId = _resolveAccountId(accounts);
    final toId = _resolveToAccountId(accounts, activeId);
    final activeAccount = accounts.where((a) => a.id == activeId).firstOrNull;
    final toAccount = accounts.where((a) => a.id == toId).firstOrNull;
    final currency = activeAccount?.currency ?? 'CNY';
    final catRoots = categories.where((c) => c.flowType == _txType).toList(growable: false);
    final drilledParent = _drilledParentId != null
        ? catRoots.where((r) => r.id == _drilledParentId).firstOrNull
        : null;
    final catName = _txType == 'transfer'
        ? (activeAccount != null && toAccount != null ? '${activeAccount.name} → ${toAccount.name}' : null)
        : CategoryNode.findDisplayName(catRoots, _selectedCategoryId);
    final summary = _txType == 'transfer'
        ? catName
        : [activeAccount?.name, catName].whereType<String>().join(' · ');

    // 备注聚焦或软键盘抬起超阈值时一次性收起自绘键盘，避免随动画帧逐像素重算高度导致卡顿重影。
    final hideKeypad = _noteFocused || viewInset > 48;
    final bottomPad = math.max(viewInset, viewPadBottom) + 8;
    final sheetHeight = hideKeypad
        ? math.min(mqSize.height * 0.42, 316.0)
        : math.min(mqSize.height * 0.86, 660.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(8, 0, 8, bottomPad),
      child: SizedBox(
        height: sheetHeight,
        child: OpticalSurfaceCard(
          borderRadius: theme.cornerRadius + 6,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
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
              const SizedBox(height: 6),
              QuickEntryTopBar(
                txTypeIndex: _txTypeIndex,
                onTypeChanged: (i) => setState(() {
                  _txTypeIndex = i;
                  _drilledParentId = null;
                  _selectedCategoryId = null;
                  _error = null;
                }),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: RepaintBoundary(
                  child: OpticalAxisSwitcher(
                    index: _txType == 'transfer' ? 1 : 0,
                    alignment: Alignment.topCenter,
                    child: _txType == 'transfer'
                        ? QuickEntryTransferBoard(
                            fromAccount: activeAccount,
                            toAccount: toAccount,
                            onPickFrom: () => _pickAccount(accounts, isTarget: false),
                            onPickTo: () => _pickAccount(accounts, isTarget: true),
                            onSwap: () {
                              if (activeId == null || toId == null) return;
                              setState(() { _accountId = toId; _toAccountId = activeId; });
                            },
                          )
                        : QuickEntryCategoryGrid(
                            txType: _txType,
                            roots: catRoots,
                            activeParent: drilledParent,
                            selectedCategoryId: _selectedCategoryId,
                            onTapRoot: (root) => setState(() {
                              _selectedCategoryId = root.id;
                              if (root.children.isNotEmpty) _drilledParentId = root.id;
                            }),
                            onBackToRoots: () => setState(() => _drilledParentId = null),
                            onSelectCategory: (id) => setState(() => _selectedCategoryId = id),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                decoration: BoxDecoration(
                  // 底部键盘托盘跟随弹出层不透明度按比例缩放，防止低透明设定下显得过实。
                  color: theme.surface.withValues(
                    alpha: (theme.overlayOpacityPercent / 100.0 * 0.65).clamp(0.10, 0.72),
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: theme.rimBorder, width: 0.8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 6),
                        child: Text(_error!, style: TextStyle(fontSize: 12, color: theme.finance.danger)),
                      ),
                    ],
                    QuickEntryInputBar(
                      txType: _txType,
                      activeAccount: activeAccount,
                      summaryLabel: summary,
                      noteController: _noteCtrl,
                      noteFocusNode: _noteFocus,
                      currency: currency,
                      expression: _expr,
                      evaluated: QuickEntryKeypad.evaluateAmountExpression(_expr),
                      hasOperator: QuickEntryKeypad.hasExpressionOperator(_expr),
                      onPickAccount: () => _pickAccount(accounts, isTarget: false),
                    ),
                    if (!hideKeypad) ...[
                      const SizedBox(height: 8),
                      QuickEntryKeypad(
                        occurredAt: _occurredAt,
                        onPickDate: _pickDate,
                        onDigit: _onDigit,
                        onOperator: _onOperator,
                        onBackspace: _onBackspace,
                        onClear: () => setState(() { _expr = ''; _error = null; }),
                        onSave: () => _submit(accounts),
                        isSaving: _saving,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
