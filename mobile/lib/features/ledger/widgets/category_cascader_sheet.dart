// 光学玻璃双列联动二级分类选择器：左列一级分类、右列二级子类与「不细分」快捷项。
import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';

/// 弹出双列联动二级分类底部抽屉。
///
/// 返回值：选中的分类 ID；`''` 表示设为「未分类」；`null` 表示取消。
Future<String?> showCategoryCascaderSheet({
  required BuildContext context,
  required List<CategoryNode> roots,
  required String txType,
  required String? selectedCategoryId,
}) {
  return showOpticalBottomSheet<String>(
    context: context,
    builder: (_) => _CategoryCascaderSheet(
      roots: roots,
      txType: txType,
      selectedCategoryId: selectedCategoryId,
    ),
  );
}

class _CategoryCascaderSheet extends StatefulWidget {
  const _CategoryCascaderSheet({
    required this.roots,
    required this.txType,
    required this.selectedCategoryId,
  });

  final List<CategoryNode> roots;
  final String txType;
  final String? selectedCategoryId;

  @override
  State<_CategoryCascaderSheet> createState() => _CategoryCascaderSheetState();
}

class _CategoryCascaderSheetState extends State<_CategoryCascaderSheet> {
  String? _activeRootId;

  @override
  void initState() {
    super.initState();
    final matched = CategoryNode.findRootParent(
      widget.roots,
      widget.selectedCategoryId,
    );
    _activeRootId =
        matched?.id ?? (widget.roots.isNotEmpty ? widget.roots.first.id : null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxBodyHeight = math.min(screenHeight * 0.56, 380.0);
    final activeRoot = widget.roots
            .where((r) => r.id == _activeRootId)
            .firstOrNull ??
        widget.roots.firstOrNull;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        0,
        10,
        opticalSheetBottomPadding(context, extra: 10),
      ),
      child: OpticalSurfaceCard(
        borderRadius: theme.cornerRadius + 6,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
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
                Text(
                  '选择分类',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
                const Spacer(),
                OpticalButton(
                  key: const ValueKey('cat_cascader_clear_btn'),
                  label: '未分类',
                  variant: widget.selectedCategoryId == null
                      ? OpticalButtonVariant.tonal
                      : OpticalButtonVariant.ghost,
                  size: OpticalButtonSize.xs,
                  pill: true,
                  onPressed: () => Navigator.of(context).pop(''),
                ),
                const SizedBox(width: 4),
                OpticalIconAction.close(
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Divider(height: 1, color: theme.divider),
            if (widget.roots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    '暂无可用分类',
                    style: TextStyle(color: theme.textDim),
                  ),
                ),
              )
            else
              SizedBox(
                height: maxBodyHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 4,
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: widget.roots.length,
                        itemBuilder: (_, idx) {
                          final root = widget.roots[idx];
                          final isActive = root.id == activeRoot?.id;
                          return _RootCategoryRow(
                            node: root,
                            txType: widget.txType,
                            active: isActive,
                            onTap: () {
                              if (root.children.isEmpty) {
                                Navigator.of(context).pop(root.id);
                                return;
                              }
                              setState(() => _activeRootId = root.id);
                            },
                          );
                        },
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 0.8,
                      color: theme.divider,
                    ),
                    Expanded(
                      flex: 5,
                      child: activeRoot == null
                          ? const SizedBox.shrink()
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
                              children: [
                                _SubCategoryRow(
                                  key: ValueKey('cat_parent_${activeRoot.id}'),
                                  label: '不细分（仅选「${activeRoot.name}」）',
                                  iconKey: activeRoot.icon,
                                  txType: widget.txType,
                                  selected:
                                      widget.selectedCategoryId == activeRoot.id,
                                  onTap: () =>
                                      Navigator.of(context).pop(activeRoot.id),
                                ),
                                for (final child in activeRoot.children) ...[
                                  const SizedBox(height: 4),
                                  _SubCategoryRow(
                                    key: ValueKey('cat_child_${child.id}'),
                                    label: child.name,
                                    iconKey: child.icon ?? activeRoot.icon,
                                    txType: widget.txType,
                                    selected:
                                        widget.selectedCategoryId == child.id,
                                    onTap: () =>
                                        Navigator.of(context).pop(child.id),
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RootCategoryRow extends StatelessWidget {
  const _RootCategoryRow({
    required this.node,
    required this.txType,
    required this.active,
    required this.onTap,
  });

  final CategoryNode node;
  final String txType;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 4),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('cat_root_${node.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: active
                  ? theme.primaryContainer.withValues(
                      alpha: theme.isDark ? 0.55 : 0.72,
                    )
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: active
                  ? Border(
                      left: BorderSide(color: theme.primary, width: 3),
                    )
                  : null,
            ),
            child: Row(
              children: [
                CategoryIconBadge(
                  iconKey: node.icon,
                  categoryName: node.name,
                  txType: txType,
                  size: 26,
                  borderRadius: 8,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    node.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? theme.primaryOnContainer : theme.text,
                    ),
                  ),
                ),
                if (node.children.isNotEmpty)
                  Icon(
                    LucideIcons.chevronRight,
                    size: 14,
                    color: active ? theme.primaryOnContainer : theme.textDim,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubCategoryRow extends StatelessWidget {
  const _SubCategoryRow({
    super.key,
    required this.label,
    required this.iconKey,
    required this.txType,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? iconKey;
  final String txType;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? theme.primaryContainer.withValues(
                    alpha: theme.isDark ? 0.55 : 0.72,
                  )
                : theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.45 : 0.65),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? theme.primary : theme.rimBorder,
              width: selected ? 1.0 : 0.6,
            ),
          ),
          child: Row(
            children: [
              CategoryIconBadge(
                iconKey: iconKey,
                categoryName: label,
                txType: txType,
                size: 24,
                borderRadius: 7,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? theme.primaryOnContainer : theme.text,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 4),
                Icon(
                  LucideIcons.check,
                  size: 15,
                  color: theme.primaryOnContainer,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
