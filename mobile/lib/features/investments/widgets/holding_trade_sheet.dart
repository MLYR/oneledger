import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../accounts/account_providers.dart';
import '../investment_models.dart';
import '../investment_providers.dart';
import '../position_detail_models.dart';

export 'move_position_sheet.dart';

/// 呼出买卖 / 分红 / 拆股 / 空投 / 初始建档 / 编辑流水弹窗。
Future<bool> showHoldingTradeSheet(
  BuildContext context, {
  PositionItem? position,
  InvestmentTxItem? editingTx,
  String initialEventType = 'BUY',
}) async {
  final saved = await showOpticalBottomSheet<bool>(
    context: context,
    builder: (_) => _HoldingTradeSheet(
      position: position,
      editingTx: editingTx,
      initialEventType: initialEventType,
    ),
  );
  return saved == true;
}

class _HoldingTradeSheet extends ConsumerStatefulWidget {
  const _HoldingTradeSheet({
    this.position,
    this.editingTx,
    required this.initialEventType,
  });

  final PositionItem? position;
  final InvestmentTxItem? editingTx;
  final String initialEventType;

  @override
  ConsumerState<_HoldingTradeSheet> createState() => _HoldingTradeSheetState();
}

class _HoldingTradeSheetState extends ConsumerState<_HoldingTradeSheet> {
  static const _events = <(String, String)>[
    ('BUY', '买入'),
    ('SELL', '卖出'),
    ('DIVIDEND_CASH', '现金分红'),
    ('DIVIDEND_REINVEST', '红利再投'),
    ('SPLIT', '拆股'),
    ('AIRDROP', '空投'),
    ('INITIAL', '初始建档'),
  ];

  late String _eventType;
  String? _accountId;
  String? _cashAccountId;
  bool _linkCash = false;
  late String _assetClass;
  late DateTime _occurredAt;
  late final TextEditingController _symbolCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _noteCtrl;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.editingTx != null;

  @override
  void initState() {
    super.initState();
    final tx = widget.editingTx;
    final pos = widget.position;
    _eventType = tx?.eventType ?? widget.initialEventType;
    _accountId = tx?.accountId ?? pos?.accountId;
    _assetClass = tx?.assetClass ?? pos?.assetClass ?? 'CN_STOCK';
    _occurredAt = tx?.occurredAt.toLocal() ?? DateTime.now();
    _symbolCtrl = TextEditingController(text: tx?.symbol ?? pos?.symbol ?? '');
    _nameCtrl = TextEditingController(text: tx?.assetName ?? pos?.name ?? '');
    _qtyCtrl = TextEditingController(
      text: tx != null ? MoneyUtils.toApiString(tx.quantityDelta.abs()) : '',
    );
    _priceCtrl = TextEditingController(
      text: tx != null
          ? MoneyUtils.toApiString(tx.unitPrice)
          : (pos != null ? MoneyUtils.toApiString(pos.latestPrice) : ''),
    );
    _feeCtrl = TextEditingController(
      text: tx != null ? MoneyUtils.toApiString(tx.fee) : '0',
    );
    _noteCtrl = TextEditingController(text: tx?.note ?? '');
  }

  @override
  void dispose() {
    _symbolCtrl.dispose();
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final qty = MoneyUtils.tryParse(_qtyCtrl.text) ?? Decimal.zero;
    final price = MoneyUtils.tryParse(_priceCtrl.text) ?? Decimal.zero;
    final fee = MoneyUtils.tryParse(_feeCtrl.text) ?? Decimal.zero;
    // 现金分红按金额记录允许份额字段为 0；其余事件必须为正数。
    if (qty <= Decimal.zero && _eventType != 'DIVIDEND_CASH') {
      setState(() => _error = '请输入大于 0 的数量/金额');
      return;
    }
    if (price < Decimal.zero || fee < Decimal.zero) {
      setState(() => _error = '单价与手续费不能为负数');
      return;
    }
    if (!_isEdit &&
        widget.position == null &&
        (_accountId == null || _symbolCtrl.text.trim().isEmpty)) {
      setState(() => _error = '请选择账户并填写标的代码');
      return;
    }
    // 卖出事件统一以负数量 delta 提交，其余入仓事件取正值。
    final signedQty = _eventType == 'SELL' ? -qty.abs() : qty.abs();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(investmentRepositoryProvider);
      if (_isEdit) {
        await repo.updateInvestmentTx(
          widget.editingTx!.id,
          eventType: _eventType,
          quantityDelta: signedQty,
          unitPrice: price,
          fee: fee,
          occurredAt: _occurredAt,
          note: _noteCtrl.text,
        );
      } else {
        await repo.createInvestmentTx(
          accountId: _accountId ?? widget.position!.accountId,
          assetId: widget.position?.assetId,
          assetClass: widget.position == null ? _assetClass : null,
          symbol: widget.position == null ? _symbolCtrl.text : null,
          assetName: widget.position == null ? _nameCtrl.text : null,
          eventType: _eventType,
          quantityDelta: signedQty,
          unitPrice: price,
          fee: fee,
          currency: widget.position?.currency,
          occurredAt: _occurredAt,
          note: _noteCtrl.text,
          linkCashAccount: _linkCash,
          cashAccountId: _linkCash ? (_cashAccountId ?? _accountId) : null,
        );
      }
      // 变更投资流水后联动刷新持仓、持仓详情与账户余额汇总。
      ref.invalidate(positionsProvider);
      ref.invalidate(positionDetailProvider);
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
    final bottom = opticalSheetBottomPadding(context);
    final activeAccounts =
        (ref.watch(accountsSummaryProvider).valueOrNull?.items ?? [])
            .where((a) => !a.isArchived)
            .toList(growable: false);
    _accountId ??= activeAccounts.isNotEmpty ? activeAccounts.first.id : null;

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
                      _isEdit ? '编辑投资流水' : (widget.position?.name ?? '新增持仓流水'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OpticalIconAction.close(
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: theme.finance.danger),
                ),
                const SizedBox(height: 6),
              ],
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _events
                    .map(
                      (pair) => ChoiceChip(
                        label: Text(pair.$2),
                        selected: _eventType == pair.$1,
                        onSelected: (_) => setState(() => _eventType = pair.$1),
                      ),
                    )
                    .toList(growable: false),
              ),
              if (!_isEdit && widget.position == null) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _accountId,
                  decoration: const InputDecoration(labelText: '归属账户'),
                  items: activeAccounts
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(growable: false),
                  onChanged: (v) => setState(() => _accountId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _assetClass,
                  decoration: const InputDecoration(labelText: '资产类别'),
                  items: const [
                    DropdownMenuItem(value: 'CN_STOCK', child: Text('A股 / ETF')),
                    DropdownMenuItem(value: 'HK_STOCK', child: Text('港股')),
                    DropdownMenuItem(value: 'US_STOCK', child: Text('美股')),
                    DropdownMenuItem(value: 'CN_FUND', child: Text('公募基金')),
                    DropdownMenuItem(value: 'CN_QDII', child: Text('QDII基金')),
                    DropdownMenuItem(value: 'CRYPTO', child: Text('虚拟货币')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _assetClass = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _symbolCtrl,
                        decoration: const InputDecoration(labelText: '代码'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(labelText: '名称（可选）'),
                      ),
                    ),
                  ],
                ),
              ],
              if (!_isEdit &&
                  _eventType == 'SELL' &&
                  widget.position != null &&
                  widget.position!.quantity > Decimal.zero) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '可卖份额 ${trimDecimalText(widget.position!.quantity, maxDecimals: 6)}${widget.position!.quantityUnitLabel}',
                        style: theme.monoStyle(fontSize: 11.5, color: theme.textDim),
                      ),
                    ),
                    OpticalButton(
                      label: '一键清仓',
                      variant: OpticalButtonVariant.tonal,
                      size: OpticalButtonSize.xs,
                      pill: true,
                      // 直接回填精确十进制份额字符串，避免留下极小僵尸残渣。
                      onPressed: () => setState(() { _qtyCtrl.text = MoneyUtils.toApiString(widget.position!.quantity); _error = null; }),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qtyCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText:
                            _eventType == 'DIVIDEND_CASH' ? '分红金额' : '数量/份额',
                      ),
                      style: theme.monoStyle(fontSize: 14.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: '单价/净值'),
                      style: theme.monoStyle(fontSize: 14.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _feeCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: '手续费'),
                      style: theme.monoStyle(fontSize: 14.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(labelText: '备注（可选）'),
                    ),
                  ),
                ],
              ),
              if (!_isEdit) ...[
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('联动更新资金账户余额'),
                  value: _linkCash,
                  onChanged: (v) => setState(() => _linkCash = v),
                ),
                if (_linkCash && activeAccounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: _cashAccountId ?? _accountId,
                    decoration: const InputDecoration(labelText: '联动资金账户'),
                    items: activeAccounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(a.name),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (v) => setState(() => _cashAccountId = v),
                  ),
              ],
              const SizedBox(height: 14),
              OpticalButton(
                label: _isEdit ? '保存修改' : '确认录入',
                variant: OpticalButtonVariant.primary,
                size: OpticalButtonSize.lg,
                expand: true,
                loading: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
