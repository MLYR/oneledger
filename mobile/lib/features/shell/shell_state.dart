import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 总览 4 子页索引：0 首页 / 1 总览 / 2 投资 / 3 收支。
final overviewSubTabProvider = StateProvider<int>((ref) => 0);

/// 账本一级 Tab 索引：0 记账 / 1 投资。
final ledgerPrimaryTabProvider = StateProvider<int>((ref) => 0);

/// 账本 → 记账子页索引：0 账单流水 / 1 月度预算 / 2 周期账单。
final ledgerBookSubTabProvider = StateProvider<int>((ref) => 0);

/// 账本 → 投资子页索引：0 股票 / 1 基金 / 2 虚拟货币 / 3 合约。
final ledgerInvestSubTabProvider = StateProvider<int>((ref) => 0);

/// 从收支统计或预算跳转至消费账本时的分类筛选条件。
@immutable
class LedgerCategoryFilter {
  const LedgerCategoryFilter({
    this.id,
    required this.name,
  });

  final String? id;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is LedgerCategoryFilter && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

final ledgerCategoryFilterProvider =
    StateProvider<LedgerCategoryFilter?>((ref) => null);

/// 呼出「记一笔」半屏抽屉时的预填参数（金额严禁使用 double）。
@immutable
class QuickEntryPrefill {
  const QuickEntryPrefill({
    this.txType,
    this.amount,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.categoryName,
    this.occurredAt,
    this.note,
  });

  final String? txType;
  final Decimal? amount;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? categoryName;
  final DateTime? occurredAt;
  final String? note;
}

typedef OpenQuickEntryCallback = void Function(QuickEntryPrefill? prefill);
typedef ShellGoBranchCallback = void Function(int branchIndex);

/// 由 AppShell 注入的全局回调：任意子页面均可唤起带预填参数的记一笔抽屉。
final openQuickEntryCallbackProvider =
    StateProvider<OpenQuickEntryCallback?>((ref) => null);

/// 由 AppShell 注入的全局回调：任意子页面均可切换底栏分支。
final shellGoBranchCallbackProvider =
    StateProvider<ShellGoBranchCallback?>((ref) => null);

/// 顶栏动态左上角标题信息。
@immutable
class ShellHeaderInfo {
  const ShellHeaderInfo({
    required this.title,
    this.badge,
    this.subtitle,
  });

  final String title;
  final String? badge;
  final String? subtitle;
}

/// 根据当前底栏分支与二级子 Tab 联动解析顶栏动态标题（保持单源同步）。
ShellHeaderInfo resolveShellHeader(int branchIndex, WidgetRef ref) {
  switch (branchIndex) {
    case 0:
      final sub = ref.watch(overviewSubTabProvider);
      return switch (sub) {
        1 => const ShellHeaderInfo(
            title: '资产总览',
            badge: '总览',
            subtitle: '净资产曲线与每日变化日历',
          ),
        2 => const ShellHeaderInfo(
            title: '投资统计',
            badge: '总览',
            subtitle: '收益归因日历与持仓盈亏排行',
          ),
        3 => const ShellHeaderInfo(
            title: '收支统计',
            badge: '总览',
            subtitle: '区间收支走势与分类下钻',
          ),
        _ => const ShellHeaderInfo(
            title: '首页',
            badge: '总览',
            subtitle: 'OneLedger · 全资产与近期流水',
          ),
      };
    case 1:
      final primary = ref.watch(ledgerPrimaryTabProvider);
      if (primary == 0) {
        final bookSub = ref.watch(ledgerBookSubTabProvider);
        return switch (bookSub) {
          1 => const ShellHeaderInfo(
              title: '月度预算',
              badge: '账本',
              subtitle: '总预算与分类额度进度',
            ),
          2 => const ShellHeaderInfo(
              title: '周期账单',
              badge: '账本',
              subtitle: '到期提醒与一键预填记账',
            ),
          _ => const ShellHeaderInfo(
              title: '消费账本',
              badge: '账本',
              subtitle: '按周汇总 · 每日收支明细',
            ),
        };
      }
      final investSub = ref.watch(ledgerInvestSubTabProvider);
      return switch (investSub) {
        1 => const ShellHeaderInfo(
            title: '基金持仓',
            badge: '投资',
            subtitle: '场内 / QDII 估值与盈亏',
          ),
        2 => const ShellHeaderInfo(
            title: '虚拟货币',
            badge: '投资',
            subtitle: '7×24 现货持仓与估值',
          ),
        3 => const ShellHeaderInfo(
            title: '合约持仓',
            badge: '投资',
            subtitle: '统一账户仓位与历史流水',
          ),
        _ => const ShellHeaderInfo(
            title: '股票持仓',
            badge: '投资',
            subtitle: 'A股 / 港美股紧凑持仓列表',
          ),
      };
    case 2:
      return const ShellHeaderInfo(
        title: '账户资产',
        subtitle: '日常资金、信用卡与投资账户',
      );
    case 3:
      return const ShellHeaderInfo(
        title: '系统设置',
        subtitle: '外观、自动记账与运维偏好',
      );
    default:
      return const ShellHeaderInfo(title: '首页', badge: '总览');
  }
}
