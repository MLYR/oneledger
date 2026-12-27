import 'dart:convert';

import 'package:flutter/services.dart';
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

part 'csv_import_preview_widgets.dart';

/// 支付宝/微信 CSV 导入抽屉：原生文件选择器 + 文本粘贴双兜底，按 `dedupHash` 勾选防重。
class CsvImportSheet extends ConsumerStatefulWidget {
  const CsvImportSheet({super.key});

  static const MethodChannel _filePickerChannel =
      MethodChannel('com.oneledger/file_picker');

  static Future<bool?> show(BuildContext context) {
    final optical = OpticalTheme.of(context);
    final plain = OpticalTheme.plainSurfacesOf(context);
    final plates = OpticalTheme.platesOf(context);
    final frosted = OpticalTheme.frostedOf(context);
    final motionOff = OpticalTheme.motionOff(context);

    // 透传当前光学玻璃主题参数，确保 ModalBottomSheet 脱离父子树后材质一致。
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpticalTheme(
        data: optical,
        preferPlainSurfaces: plain,
        plateTransmission: plates,
        frosted: frosted,
        reduceMotion: motionOff,
        child: const CsvImportSheet(),
      ),
    );
  }

  @override
  ConsumerState<CsvImportSheet> createState() => _CsvImportSheetState();
}

class _CsvImportSheetState extends ConsumerState<CsvImportSheet> {
  final TextEditingController _pasteCtrl = TextEditingController();
  bool _showPasteInput = false;
  bool _loading = false;
  bool _skipDuplicates = true;
  String? _fileName;
  String? _error;
  CsvPreviewResponse? _preview;
  String? _defaultAccountId;
  final Set<String> _selectedHashes = <String>{};

  @override
  void dispose() {
    _pasteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final result = await CsvImportSheet._filePickerChannel
          .invokeMethod<Map<Object?, Object?>>('pickCsvFile');
      if (result == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final name = result['name']?.toString() ?? 'bill.csv';
      final rawBytes = result['bytes'];
      final bytes = rawBytes is Uint8List
          ? rawBytes
          : (rawBytes is List ? rawBytes.cast<int>() : <int>[]);
      if (bytes.isEmpty) {
        setState(() {
          _error = '所选文件内容为空，请重新选择';
          _loading = false;
        });
        return;
      }
      await _uploadPreview(bytes, name);
    } on MissingPluginException {
      // 无原生文件选择插件或调用失败时，自动展开文本粘贴框作为兜底入口。
      setState(() {
        _showPasteInput = true;
        _error = '当前平台不支持系统文件选择，请粘贴 CSV 文本导入';
        _loading = false;
      });
    } on PlatformException catch (e) {
      setState(() {
        _showPasteInput = true;
        _error = e.message ?? '打开文件选择器失败，可改用粘贴 CSV 文本导入';
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = '读取文件失败，请重试或改用粘贴导入';
        _loading = false;
      });
    }
  }

  Future<void> _parsePastedText() async {
    final text = _pasteCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _error = '请先粘贴支付宝或微信账单 CSV 内容');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    await _uploadPreview(utf8.encode(text), 'pasted_bill.csv');
  }

  Future<void> _uploadPreview(List<int> bytes, String filename) async {
    try {
      final preview = await ref
          .read(ledgerRepositoryProvider)
          .previewCsvImport(bytes: bytes, filename: filename);
      final accounts = ref.read(accountsListProvider).valueOrNull ??
          const <AccountOption>[];
      setState(() {
        _fileName = filename;
        _preview = preview;
        _defaultAccountId ??= accounts.firstOrNull?.id;
        _selectedHashes
          ..clear()
          ..addAll(
            preview.items
                .where((it) => !it.isDuplicate || !_skipDuplicates)
                .map((it) => it.dedupHash),
          );
        _loading = false;
      });
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = '解析 CSV 失败，请检查文件格式';
        _loading = false;
      });
    }
  }

  Future<void> _confirmImport() async {
    final preview = _preview;
    if (preview == null) return;
    final accounts = ref.read(accountsListProvider).valueOrNull ??
        const <AccountOption>[];
    final fallbackId = _defaultAccountId ?? accounts.firstOrNull?.id;
    if (fallbackId == null || fallbackId.isEmpty) {
      setState(() => _error = '请先选择默认入账账户');
      return;
    }

    final payload = preview.items
        .where((it) => _selectedHashes.contains(it.dedupHash))
        .map((it) => it.toConfirmJson(fallbackAccountId: fallbackId))
        .toList(growable: false);
    if (payload.isEmpty) {
      setState(() => _error = '请至少勾选 1 条待导入流水');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(ledgerRepositoryProvider)
          .confirmCsvImport(items: payload);
      invalidateAfterLedgerMutation(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已导入 ${res.importedCount} 笔，跳过重复 ${res.skippedDuplicateCount} 笔',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = '确认导入失败，请稍后重试';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final accounts =
        ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final effectiveAccountId = _defaultAccountId ?? accounts.firstOrNull?.id;
    final screenH = MediaQuery.sizeOf(context).height;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: screenH * 0.86),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(LucideIcons.fileSpreadsheet,
                      size: 18, color: theme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'CSV 账单导入',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed:
                        _loading ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              if (_preview == null) ...[
                Text(
                  '支持支付宝 / 微信官方导出的 CSV 账单，上传后自动识别编码、分类与重复项。',
                  style: TextStyle(fontSize: 12, color: theme.textDim),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _loading ? null : _pickFile,
                        icon: const Icon(LucideIcons.upload, size: 16),
                        label: const Text('选择 CSV 文件'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _loading
                          ? null
                          : () => setState(
                                () => _showPasteInput = !_showPasteInput,
                              ),
                      icon: const Icon(LucideIcons.clipboardPaste, size: 15),
                      label: const Text('粘贴文本'),
                    ),
                  ],
                ),
                if (_showPasteInput) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pasteCtrl,
                    maxLines: 5,
                    style: theme.monoStyle(fontSize: 11.5),
                    decoration: InputDecoration(
                      hintText: '在此粘贴 CSV 账单全文...',
                      filled: true,
                      fillColor: theme.surfaceRaised,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: theme.divider),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: _loading ? null : _parsePastedText,
                      child: const Text('解析预览'),
                    ),
                  ),
                ],
              ] else ...[
                _CsvPreviewHeader(
                  preview: _preview!,
                  fileName: _fileName,
                  accounts: accounts,
                  effectiveAccountId: effectiveAccountId,
                  skipDuplicates: _skipDuplicates,
                  onAccountChanged: (v) =>
                      setState(() => _defaultAccountId = v),
                  onToggleSkipDuplicates: (val) => setState(() {
                    _skipDuplicates = val;
                    if (val) {
                      _selectedHashes.removeWhere(
                        (h) => _preview!.items
                            .any((it) => it.dedupHash == h && it.isDuplicate),
                      );
                    } else {
                      _selectedHashes
                          .addAll(_preview!.items.map((it) => it.dedupHash));
                    }
                  }),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _preview!.items.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: theme.divider),
                    itemBuilder: (_, idx) {
                      final item = _preview!.items[idx];
                      return _CsvPreviewRow(
                        item: item,
                        checked: _selectedHashes.contains(item.dedupHash),
                        onToggle: (val) => setState(() {
                          if (val == true) {
                            _selectedHashes.add(item.dedupHash);
                          } else {
                            _selectedHashes.remove(item.dedupHash);
                          }
                        }),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () => setState(() => _preview = null),
                      child: const Text('重选文件'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _loading ? null : _confirmImport,
                      child: Text('确认导入 (${_selectedHashes.length})'),
                    ),
                  ],
                ),
              ],
              if (_loading) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: theme.finance.danger),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
