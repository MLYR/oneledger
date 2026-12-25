import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';

/// 1. 总览页（内置 3 子 Tab：今日总览 / 投资统计 / 收支统计）。
class OverviewTab extends ConsumerStatefulWidget {
  const OverviewTab({super.key});

  @override
  ConsumerState<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends ConsumerState<OverviewTab> {
  int _subTab = 0;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 116),
      children: [
        TravelingGlassTabs(
          labels: const ['今日总览', '投资统计', '收支统计'],
          selectedIndex: _subTab,
          onSelected: (i) => setState(() => _subTab = i),
        ),
        const SizedBox(height: 14),
        if (_subTab == 0) ...[
          OpticalSurfaceCard(
            highlighted: true,
            breathing: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '总净资产',
                      style: TextStyle(fontSize: 13.5, color: theme.textDim),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'P2-M3 接入',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  privacy ? '****' : '—',
                  style: theme.monoStyle(fontSize: 30, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Text(
                  '登录与安全底座已就绪，将在 P2-M3 接入 /dashboard/today 实时净资产、昨日已结算与今日盘中盈亏。',
                  style: TextStyle(fontSize: 12.5, color: theme.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OpticalSurfaceCard(
            onTap: () => context.push('/settings/theme-studio'),
            child: Row(
              children: [
                Icon(LucideIcons.palette, color: theme.primary, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '外观与材质',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: theme.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '8 组金融双生主题、自定义强调色、壁纸模糊与三档光学玻璃',
                        style: TextStyle(fontSize: 12, color: theme.textDim),
                      ),
                    ],
                  ),
                ),
                Icon(LucideIcons.chevronRight, color: theme.textDim, size: 18),
              ],
            ),
          ),
        ] else if (_subTab == 1) ...[
          const _ModulePlaceholderCard(
            icon: LucideIcons.calendarDays,
            title: '投资统计（P2-M3）',
            description:
                '将接入 /dashboard/investment-stats：自研收益日历热力图、三维度资产曲线、周期柱状图与品种累计归因。',
          ),
        ] else ...[
          const _ModulePlaceholderCard(
            icon: LucideIcons.pieChart,
            title: '收支统计（P2-M3）',
            description:
                '将接入 /dashboard/expenses：月度/自定义区间收支环比、二级分类环形图、支付渠道分布与大额消费 Top 10。',
          ),
        ],
      ],
    );
  }
}

/// 2. 账本页（合并「记账」与「投资」：顶部切换记账 / 投资，投资内再切换持仓 / 合约）。
class LedgerInvestTab extends StatefulWidget {
  const LedgerInvestTab({super.key});

  @override
  State<LedgerInvestTab> createState() => _LedgerInvestTabState();
}

class _LedgerInvestTabState extends State<LedgerInvestTab> {
  int _primaryTab = 0; // 0: 记账, 1: 投资
  int _investSubTab = 0; // 0: 持仓, 1: 合约

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 116),
      children: [
        TravelingGlassTabs(
          labels: const ['记账', '投资'],
          selectedIndex: _primaryTab,
          onSelected: (i) => setState(() => _primaryTab = i),
        ),
        const SizedBox(height: 14),
        if (_primaryTab == 0) ...[
          const _ModulePlaceholderCard(
            icon: LucideIcons.receiptText,
            title: '消费账本与时间轴（P2-M3）',
            description:
                '将接入 /transactions、/budgets、/recurring-rules 与 CSV 导入：支持按月/全部历史、左滑编辑删除、月度预算、周期规则与离线 Outbox 待发同步。',
          ),
        ] else ...[
          Row(
            children: [
              _MiniModePill(
                label: '持仓',
                selected: _investSubTab == 0,
                onTap: () => setState(() => _investSubTab = 0),
                theme: theme,
              ),
              const SizedBox(width: 8),
              _MiniModePill(
                label: '合约',
                selected: _investSubTab == 1,
                onTap: () => setState(() => _investSubTab = 1),
                theme: theme,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_investSubTab == 0)
            const _ModulePlaceholderCard(
              icon: LucideIcons.trendingUp,
              title: '多市场持仓与 QDII 估值（P2-M4）',
              description:
                  '将接入 /positions、/positions/{id}/detail 与 /assets/{id}/qdii-config：支持 8 类投资事件、账户迁移与 QDII 映射配置。',
            )
          else
            const _ModulePlaceholderCard(
              icon: LucideIcons.activity,
              title: '币安合约仓位与历史流水（P2-M4）',
              description:
                  '将接入 /exchanges/futures、/trades 与 /incomes：统一账户风险率 uniMMR、UM/CM 全维度明细与成交/资金费率筛选分页。',
            ),
        ],
      ],
    );
  }
}

/// 3. 账户页（资产汇总 / 分组卡片 / 划转 / 对账）。
class AccountsTab extends StatelessWidget {
  const AccountsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 116),
      children: const [
        _ModulePlaceholderCard(
          icon: LucideIcons.wallet,
          title: '多账户资产与资金闭环（P2-M4）',
          description:
              '将接入 /accounts/summary 与 /accounts：4-KPI 汇总、三色结构条、日常/负债/投资分组卡片、一键还款、银证划转与余额对账。',
        ),
      ],
    );
  }
}

class _MiniModePill extends StatelessWidget {
  const _MiniModePill({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.theme,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final OpticalThemeData theme;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: theme.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? theme.primaryContainer
              : theme.surface.withValues(alpha: theme.isDark ? 0.55 : 0.70),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? theme.primary.withValues(alpha: 0.45)
                : theme.rimBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? theme.primary : theme.textDim,
          ),
        ),
      ),
    );
  }
}

class _ModulePlaceholderCard extends StatelessWidget {
  const _ModulePlaceholderCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return OpticalSurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: theme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: theme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: theme.textDim,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
