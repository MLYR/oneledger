import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../investment_providers.dart';
import '../position_detail_models.dart';

/// 呼出 QDII 估值映射配置弹窗。
Future<bool> showQdiiConfigSheet(
  BuildContext context, {
  required String assetId,
  required String assetName,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _QdiiConfigSheet(
      assetId: assetId,
      assetName: assetName,
    ),
  );
  return saved == true;
}

class _QdiiConfigSheet extends ConsumerStatefulWidget {
  const _QdiiConfigSheet({
    required this.assetId,
    required this.assetName,
  });

  final String assetId;
  final String assetName;

  @override
  ConsumerState<_QdiiConfigSheet> createState() => _QdiiConfigSheetState();
}

class _QdiiConfigSheetState extends ConsumerState<_QdiiConfigSheet> {
  QdiiConfigData? _config;
  String _mode = 'auto';
  String _proxyMarket = 'US_STOCK';
  late final TextEditingController _proxyCtrl;
  late final TextEditingController _ratioCtrl;
  late final TextEditingController _fxCtrl;
  bool _loading = true;
  bool _saving = false;
  bool _refreshingTop10 = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _proxyCtrl = TextEditingController();
    _ratioCtrl = TextEditingController(text: '0.9000');
    _fxCtrl = TextEditingController(text: 'USDCNY');
    _load();
  }

  @override
  void dispose() {
    _proxyCtrl.dispose();
    _ratioCtrl.dispose();
    _fxCtrl.dispose();
    super.dispose();
  }

  void _applyConfig(QdiiConfigData cfg) {
    _config = cfg;
    _mode = cfg.mode;
    _proxyMarket = cfg.proxyMarket ?? 'US_STOCK';
    _proxyCtrl.text = cfg.proxySymbol ?? '';
    _ratioCtrl.text = MoneyUtils.toApiString(
      cfg.equityRatio,
      maxFractionDigits: 4,
    );
    _fxCtrl.text = cfg.fxPair;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cfg = await ref
          .read(investmentRepositoryProvider)
          .fetchQdiiConfig(widget.assetId);
      if (mounted) setState(() => _applyConfig(cfg));
    } on ApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshTop10() async {
    setState(() {
      _refreshingTop10 = true;
      _error = null;
    });
    try {
      final cfg = await ref
          .read(investmentRepositoryProvider)
          .refreshQdiiTop10(widget.assetId);
      if (mounted) setState(() => _applyConfig(cfg));
    } on ApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _refreshingTop10 = false);
    }
  }

  Future<void> _save() async {
    final ratio = MoneyUtils.tryParse(_ratioCtrl.text);
    // 股票仓位系数限定在 (0, 1.5]（兼容适度杠杆 ETF，阻断异常负值或过大系数）。
    if (ratio == null ||
        ratio <= Decimal.zero ||
        ratio > Decimal.parse('1.5')) {
      setState(() => _error = '仓位系数需在 (0, 1.5] 范围内');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(investmentRepositoryProvider).updateQdiiConfig(
            widget.assetId,
            mode: _mode,
            proxySymbol: _proxyCtrl.text,
            proxyMarket: _proxyMarket,
            equityRatio: ratio,
            fxPair: _fxCtrl.text,
          );
      ref.invalidate(positionsProvider);
      ref.invalidate(positionDetailProvider);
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
    final presets = _config?.presets ?? const <QdiiPresetItem>[];
    // 三级估值模式映射：auto 智能回退 / proxy_index 代理指数 / top10_holdings 季报重仓。
    final modeIdx = switch (_mode) {
      'proxy_index' => 1,
      'top10_holdings' => 2,
      _ => 0,
    };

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
                  Expanded(
                    child: Text(
                      'QDII 估值 · ${widget.assetName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(LucideIcons.x, size: 19, color: theme.textDim),
                  ),
                ],
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: theme.finance.danger),
                  ),
                  const SizedBox(height: 8),
                ],
                TravelingGlassTabs(
                  compact: true,
                  labels: const ['自动智能', '代理指数', '重仓股加权'],
                  selectedIndex: modeIdx,
                  onSelected: (i) => setState(() {
                    _mode = switch (i) {
                      1 => 'proxy_index',
                      2 => 'top10_holdings',
                      _ => 'auto',
                    };
                  }),
                ),
                if (presets.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    '常用预设快选',
                    style: TextStyle(fontSize: 11.5, color: theme.textDim),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets.map((p) {
                      return ActionChip(
                        label: Text(p.label),
                        onPressed: () => setState(() {
                          _proxyCtrl.text = p.proxySymbol;
                          _proxyMarket = p.proxyMarket;
                          _ratioCtrl.text = MoneyUtils.toApiString(
                            p.equityRatio,
                            maxFractionDigits: 4,
                          );
                          _fxCtrl.text = p.fxPair;
                          // 仅在原为 auto 智能模式时随预设切为 proxy_index，保留用户显式重仓模式。
                          if (_mode == 'auto') _mode = 'proxy_index';
                        }),
                      );
                    }).toList(growable: false),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _proxyCtrl,
                        decoration:
                            const InputDecoration(labelText: '代理代码（如 QQQ）'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _proxyMarket,
                        decoration: const InputDecoration(labelText: '代理市场'),
                        items: const [
                          DropdownMenuItem(
                            value: 'US_STOCK',
                            child: Text('美股'),
                          ),
                          DropdownMenuItem(
                            value: 'HK_STOCK',
                            child: Text('港股'),
                          ),
                          DropdownMenuItem(
                            value: 'CN_STOCK',
                            child: Text('A股'),
                          ),
                          DropdownMenuItem(value: 'INDEX', child: Text('指数')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _proxyMarket = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ratioCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: '股票仓位系数'),
                        style: theme.monoStyle(fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _fxCtrl,
                        decoration: const InputDecoration(labelText: '汇率对'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _config?.top10CoveredCount != null &&
                                _config!.top10CoveredCount > 0
                            ? '重仓覆盖 ${_config!.top10CoveredCount} 只 · 权重 ${_config!.top10WeightSum ?? '--'}%'
                            : '暂未抓取前十重仓股',
                        style: TextStyle(fontSize: 11.5, color: theme.textDim),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _refreshingTop10 ? null : _refreshTop10,
                      icon: const Icon(LucideIcons.refreshCw, size: 14),
                      label: const Text('抓取重仓'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存估值配置'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
