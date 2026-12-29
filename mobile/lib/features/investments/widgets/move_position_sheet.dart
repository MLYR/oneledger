import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../accounts/account_providers.dart';
import '../investment_models.dart';
import '../investment_providers.dart';

/// 呼出迁移持仓账户弹窗。
Future<String?> showMovePositionAccountSheet(
  BuildContext context, {
  required PositionItem position,
}) {
  return showOpticalBottomSheet<String>(
    context: context,
    builder: (_) => _MoveAccountSheet(position: position),
  );
}

class _MoveAccountSheet extends ConsumerStatefulWidget {
  const _MoveAccountSheet({required this.position});

  final PositionItem position;

  @override
  ConsumerState<_MoveAccountSheet> createState() => _MoveAccountSheetState();
}

class _MoveAccountSheetState extends ConsumerState<_MoveAccountSheet> {
  String? _targetId;
  bool _moveCash = true;
  bool _saving = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final bottom = opticalSheetBottomPadding(context);
    final candidates =
        (ref.watch(accountsSummaryProvider).valueOrNull?.items ?? [])
            .where((a) => !a.isArchived && a.id != widget.position.accountId)
            .toList(growable: false);
    _targetId ??= candidates.isNotEmpty ? candidates.first.id : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottom),
      child: OpticalSurfaceCard(
        borderRadius: theme.cornerRadius + 4,
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '迁移「${widget.position.name}」',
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
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: theme.finance.danger),
              ),
            if (candidates.isEmpty)
              Text('暂无其他可用目标账户。', style: TextStyle(color: theme.textDim))
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _targetId,
                decoration: const InputDecoration(labelText: '目标账户'),
                items: candidates
                    .map(
                      (a) => DropdownMenuItem(value: a.id, child: Text(a.name)),
                    )
                    .toList(growable: false),
                onChanged: (v) => setState(() => _targetId = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('同步迁移关联资金流水'),
                value: _moveCash,
                onChanged: (v) => setState(() => _moveCash = v),
              ),
              const SizedBox(height: 10),
              OpticalButton(
                label: '确认迁移',
                variant: OpticalButtonVariant.primary,
                size: OpticalButtonSize.lg,
                expand: true,
                loading: _saving,
                onPressed: _targetId == null
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        try {
                          final newId = await ref
                              .read(investmentRepositoryProvider)
                              .movePositionAccount(
                                positionId: widget.position.positionId,
                                targetAccountId: _targetId!,
                                moveLinkedCashTxs: _moveCash,
                              );
                          ref.invalidate(positionsProvider);
                          ref.invalidate(accountsSummaryProvider);
                          if (context.mounted) Navigator.of(context).pop(newId);
                        } on ApiException catch (err) {
                          if (mounted) setState(() => _error = err.message);
                        } finally {
                          if (mounted) setState(() => _saving = false);
                        }
                      },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
