// 极速记账 4 列大图标分类网格：支持一级 → 二级分类平滑下钻与返回。
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';

/// 支出/收入分类 4 列网格（点击有子类的一级分类滑入二级视图，可一键返回并支持「不细分」）。
class QuickEntryCategoryGrid extends StatelessWidget {
  const QuickEntryCategoryGrid({
    super.key,
    required this.txType,
    required this.roots,
    required this.activeParent,
    required this.selectedCategoryId,
    required this.onTapRoot,
    required this.onBackToRoots,
    required this.onSelectCategory,
  });

  final String txType;
  final List<CategoryNode> roots;
  final CategoryNode? activeParent;
  final String? selectedCategoryId;
  final ValueChanged<CategoryNode> onTapRoot;
  final VoidCallback onBackToRoots;
  final ValueChanged<String> onSelectCategory;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk =
        OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);

    if (roots.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            '暂无分类，可直接输入金额保存',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: dimInk),
          ),
        ),
      );
    }

    // 使用方向感知切换器实现一级（0）↔ 二级（1）顺滑下钻与返回动画。
    return OpticalAxisSwitcher(
      index: activeParent == null ? 0 : 1,
      alignment: Alignment.topCenter,
      child: activeParent == null
          ? _buildRootGrid(context, theme, dimInk)
          : _buildChildrenGrid(context, theme, dimInk, activeParent!),
    );
  }

  Widget _buildRootGrid(
    BuildContext context,
    OpticalThemeData theme,
    Color dimInk,
  ) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 6,
        mainAxisExtent: 82,
      ),
      itemCount: roots.length,
      itemBuilder: (context, i) {
        final root = roots[i];
        final isSelected = selectedCategoryId == root.id ||
            root.children.any((c) => c.id == selectedCategoryId);
        return _CategoryGridTile(
          key: ValueKey('quick_entry_cat_${root.id}'),
          label: root.name,
          iconKey: root.icon,
          txType: txType,
          selected: isSelected,
          hasChildren: root.children.isNotEmpty,
          theme: theme,
          dimInk: dimInk,
          onTap: () {
            HapticFeedback.selectionClick();
            onTapRoot(root);
          },
        );
      },
    );
  }

  Widget _buildChildrenGrid(
    BuildContext context,
    OpticalThemeData theme,
    Color dimInk,
    CategoryNode parent,
  ) {
    final children = parent.children;
    final total = children.length + 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 4, 6),
          child: Row(
            children: [
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const ValueKey('quick_entry_category_back'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onBackToRoots();
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: theme.surfaceRaised,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: theme.rimBorder, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.arrowLeft,
                          size: 14,
                          color: theme.primaryOnSurface,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '返回',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.primaryOnSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${parent.name} · 选择细分',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: dimInk,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            physics: const BouncingScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 6,
              mainAxisExtent: 82,
            ),
            itemCount: total,
            itemBuilder: (context, i) {
              if (i == 0) {
                return _CategoryGridTile(
                  key: const ValueKey('quick_entry_subcat_root'),
                  label: '不细分',
                  iconKey: parent.icon,
                  txType: txType,
                  selected: selectedCategoryId == parent.id,
                  hasChildren: false,
                  theme: theme,
                  dimInk: dimInk,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelectCategory(parent.id);
                  },
                );
              }
              final child = children[i - 1];
              return _CategoryGridTile(
                key: ValueKey('quick_entry_subcat_${child.id}'),
                label: child.name,
                iconKey: child.icon ?? parent.icon,
                txType: txType,
                selected: selectedCategoryId == child.id,
                hasChildren: false,
                theme: theme,
                dimInk: dimInk,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelectCategory(child.id);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategoryGridTile extends StatelessWidget {
  const _CategoryGridTile({
    super.key,
    required this.label,
    required this.iconKey,
    required this.txType,
    required this.selected,
    required this.hasChildren,
    required this.theme,
    required this.dimInk,
    required this.onTap,
  });

  final String label;
  final String? iconKey;
  final String txType;
  final bool selected;
  final bool hasChildren;
  final OpticalThemeData theme;
  final Color dimInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = categoryAccentColor(theme, iconKey, txType: txType);

    return Semantics(
      button: true,
      selected: selected,
      label: hasChildren ? '$label，点击展开细分' : label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? theme.primaryContainer.withValues(
                              alpha: theme.isDark ? 0.55 : 0.78,
                            )
                          : Colors.transparent,
                      border: Border.all(
                        color: selected
                            ? theme.primary
                            : tone.withValues(alpha: theme.isDark ? 0.22 : 0.16),
                        width: selected ? 1.8 : 0.85,
                      ),
                    ),
                    child: CategoryIconBadge(
                      iconKey: iconKey,
                      txType: txType,
                      size: 42,
                      borderRadius: 999,
                    ),
                  ),
                  if (hasChildren)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 16,
                        height: 16,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.surfaceFloating,
                          border: Border.all(color: theme.rimBorder, width: 0.7),
                        ),
                        child: Icon(
                          LucideIcons.chevronRight,
                          size: 10,
                          color: theme.primaryOnSurface,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? theme.primaryOnSurface : dimInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
