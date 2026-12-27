part of 'csv_import_sheet.dart';

class _CsvPreviewHeader extends StatelessWidget {
  const _CsvPreviewHeader({
    required this.preview,
    required this.fileName,
    required this.accounts,
    required this.effectiveAccountId,
    required this.skipDuplicates,
    required this.onAccountChanged,
    required this.onToggleSkipDuplicates,
  });

  final CsvPreviewResponse preview;
  final String? fileName;
  final List<AccountOption> accounts;
  final String? effectiveAccountId;
  final bool skipDuplicates;
  final ValueChanged<String?> onAccountChanged;
  final ValueChanged<bool> onToggleSkipDuplicates;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${preview.providerLabel} · ${fileName ?? ''} · 编码 ${preview.encoding}\n'
          '解析 ${preview.parsedCount} 笔 · 重复 ${preview.duplicateCount} 笔 · 跳过 ${preview.skippedCount} 行',
          style: TextStyle(fontSize: 12, color: theme.textDim, height: 1.4),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: effectiveAccountId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: '默认入账账户',
                  isDense: true,
                  filled: true,
                  fillColor: theme.surfaceRaised,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: theme.divider),
                  ),
                ),
                items: [
                  for (final a in accounts)
                    DropdownMenuItem<String>(
                      value: a.id,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onAccountChanged,
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('跳过重复', style: TextStyle(fontSize: 11.5)),
              selected: skipDuplicates,
              onSelected: onToggleSkipDuplicates,
            ),
          ],
        ),
      ],
    );
  }
}

class _CsvPreviewRow extends StatelessWidget {
  const _CsvPreviewRow({
    required this.item,
    required this.checked,
    required this.onToggle,
  });

  final CsvPreviewItem item;
  final bool checked;
  final ValueChanged<bool?> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final isIncome = item.txType == 'income';

    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: checked,
      onChanged: onToggle,
      title: Row(
        children: [
          Expanded(
            child: Text(
              item.note.isNotEmpty ? item.note : item.counterparty,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: item.isDuplicate ? theme.textDim : theme.text,
              ),
            ),
          ),
          if (item.isDuplicate) ...[
            const SizedBox(width: 4),
            Text(
              '重复',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: theme.finance.warning,
              ),
            ),
          ],
          if (item.isRefund) ...[
            const SizedBox(width: 4),
            Text(
              '退款',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: theme.primary,
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        '${DateRangeFilter.formatYmd(item.occurredAt)} · ${item.paymentMethod}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, color: theme.textDim),
      ),
      secondary: Text(
        isIncome
            ? MoneyUtils.formatCurrency(
                item.amount,
                currency: item.currency,
                showPlus: true,
              )
            : '−${MoneyUtils.formatCurrency(item.amount, currency: item.currency)}',
        style: theme.monoStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: isIncome ? theme.finance.income : theme.text,
        ),
      ),
    );
  }
}
