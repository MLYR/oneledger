// 金融涨跌与业务语义色定义（独立于主题强调色，支持 CN 红涨绿跌与 Global 绿涨红跌）。
import 'package:material_ui/material_ui.dart';

/// 涨跌色语义（独立锁定，不随主题强调色变化，防止换色导致盈亏误读）。
enum PnlColorScheme { cn, global }

/// 金融语义色（与主题强调色彻底解耦）。
@immutable
class FinancialSemanticColors {
  const FinancialSemanticColors({
    required this.pnlUp,
    required this.pnlDown,
    required this.income,
    required this.danger,
    required this.warning,
    required this.success,
  });

  final Color pnlUp;
  final Color pnlDown;
  final Color income;
  final Color danger;
  final Color warning;
  final Color success;

  factory FinancialSemanticColors.resolve({
    required bool isDark,
    required PnlColorScheme scheme,
  }) {
    final red = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final green = isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    return FinancialSemanticColors(
      pnlUp: scheme == PnlColorScheme.cn ? red : green,
      pnlDown: scheme == PnlColorScheme.cn ? green : red,
      income: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0A5C56),
      danger: red,
      warning: isDark ? const Color(0xFFFBBF24) : const Color(0xFF8A4B00),
      success: green,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FinancialSemanticColors &&
      other.pnlUp == pnlUp &&
      other.pnlDown == pnlDown &&
      other.income == income &&
      other.danger == danger &&
      other.warning == warning &&
      other.success == success;

  @override
  int get hashCode =>
      Object.hash(pnlUp, pnlDown, income, danger, warning, success);
}
