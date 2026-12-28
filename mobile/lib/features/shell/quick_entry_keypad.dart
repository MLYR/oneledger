// 记一笔内置纯 `Decimal` 数字计算键盘（4×4 单手排布：含日期键、长按退格清零与主色完成键）。
import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme/optical_theme.dart';
import '../shared/date_range_state.dart';

/// 记一笔内置纯 `Decimal` 数字计算键盘（支持 `+` / `−` 加减表达式，零 `double`）。
///
/// 布局：
/// - `7 | 8 | 9 | 日期(今天/昨天/MM-dd)`
/// - `4 | 5 | 6 | +`
/// - `1 | 2 | 3 | −`
/// - `. | 0 | 退格(长按清零) | 完成`
class QuickEntryKeypad extends StatelessWidget {
  const QuickEntryKeypad({
    super.key,
    required this.onDigit,
    required this.onOperator,
    required this.onBackspace,
    required this.onClear,
    required this.onSave,
    required this.occurredAt,
    required this.onPickDate,
    this.isSaving = false,
    this.saveLabel = '完成',
  });

  final ValueChanged<String> onDigit;
  final ValueChanged<String> onOperator;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onSave;
  final DateTime occurredAt;
  final VoidCallback onPickDate;
  final bool isSaving;
  final String saveLabel;

  /// 使用纯 [Decimal] 解析并计算只含 `+` / `-` / `−` 的金额表达式。
  static Decimal evaluateAmountExpression(String expr) {
    final normalized = expr
        .replaceAll('−', '-')
        .replaceAll(',', '')
        .replaceAll(' ', '')
        .trim();
    if (normalized.isEmpty) return Decimal.zero;

    var total = Decimal.zero;
    var sign = 1;
    final token = StringBuffer();
    var hasDot = false;

    void flush() {
      if (token.isEmpty) return;
      var raw = token.toString();
      token.clear();
      hasDot = false;
      // 容错处理末尾小数点（如 "12." → "12"），避免编辑过程中表达式求值失败。
      if (raw.endsWith('.')) {
        raw = raw.substring(0, raw.length - 1);
      }
      if (raw.isEmpty || raw == '.') return;
      final parsed = Decimal.tryParse(raw);
      if (parsed == null) return;
      total += sign < 0 ? -parsed : parsed;
    }

    for (var i = 0; i < normalized.length; i++) {
      final ch = normalized[i];
      if (ch == '+' || ch == '-') {
        flush();
        sign = ch == '-' ? -1 : 1;
      } else if (ch == '.') {
        if (!hasDot) {
          hasDot = true;
          if (token.isEmpty) token.write('0');
          token.write('.');
        }
      } else if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        token.write(ch);
      }
    }
    flush();
    return total;
  }

  /// 判断表达式内是否包含运算符号（用于决定是否展示实时计算结果）。
  static bool hasExpressionOperator(String expr) {
    final cleaned = expr.replaceAll('−', '-').trim();
    if (cleaned.isEmpty) return false;
    final body = cleaned.startsWith('-') ? cleaned.substring(1) : cleaned;
    return body.contains('+') || body.contains('-');
  }

  String _dateLabel() {
    final target = DateRangeFilter.dateOnly(occurredAt);
    final today = DateRangeFilter.dateOnly(DateTime.now());
    final diff = today.difference(target).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '昨天';
    return DateRangeFilter.formatMd(target);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    const gap = 7.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _keyBtn(theme, label: '7', onTap: () => onDigit('7')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '8', onTap: () => onDigit('8')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '9', onTap: () => onDigit('9')),
            const SizedBox(width: gap),
            _dateBtn(theme),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: [
            _keyBtn(theme, label: '4', onTap: () => onDigit('4')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '5', onTap: () => onDigit('5')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '6', onTap: () => onDigit('6')),
            const SizedBox(width: gap),
            _opBtn(theme, label: '+', onTap: () => onOperator('+')),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: [
            _keyBtn(theme, label: '1', onTap: () => onDigit('1')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '2', onTap: () => onDigit('2')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '3', onTap: () => onDigit('3')),
            const SizedBox(width: gap),
            _opBtn(theme, label: '−', onTap: () => onOperator('−')),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: [
            _keyBtn(theme, label: '.', onTap: () => onDigit('.')),
            const SizedBox(width: gap),
            _keyBtn(theme, label: '0', onTap: () => onDigit('0')),
            const SizedBox(width: gap),
            _backspaceBtn(theme),
            const SizedBox(width: gap),
            _saveBtn(theme),
          ],
        ),
      ],
    );
  }

  Widget _keyBtn(
    OpticalThemeData theme, {
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: theme.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        // 严禁改动键盘 ValueKey，供自动化测试稳定定位按键。
        child: InkWell(
          key: ValueKey('keypad_key_$label'),
          borderRadius: BorderRadius.circular(14),
          onTap: isSaving
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.rimBorder, width: 0.8),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: theme.monoStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: theme.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _opBtn(
    OpticalThemeData theme, {
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: theme.primaryContainer.withValues(alpha: theme.isDark ? 0.6 : 0.85),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: ValueKey('keypad_op_$label'),
          borderRadius: BorderRadius.circular(14),
          onTap: isSaving
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.primary.withValues(alpha: 0.25),
                width: 0.8,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: theme.primaryOnContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateBtn(OpticalThemeData theme) {
    final label = _dateLabel();
    return Expanded(
      child: Semantics(
        button: true,
        label: '选择日期，当前$label',
        child: Material(
          color: theme.primaryContainer.withValues(alpha: theme.isDark ? 0.6 : 0.85),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const ValueKey('keypad_date_btn'),
            borderRadius: BorderRadius.circular(14),
            onTap: isSaving
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onPickDate();
                  },
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.primary.withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.calendar,
                      size: 14,
                      color: theme.primaryOnContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryOnContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _backspaceBtn(OpticalThemeData theme) {
    return Expanded(
      child: Semantics(
        button: true,
        label: '退格',
        hint: '长按清零',
        child: Material(
          color: theme.surfaceRaised,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const ValueKey('keypad_backspace'),
            borderRadius: BorderRadius.circular(14),
            onTap: isSaving
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onBackspace();
                  },
            onLongPress: isSaving
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    onClear();
                  },
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.rimBorder, width: 0.8),
              ),
              child: Icon(LucideIcons.delete, size: 19, color: theme.text),
            ),
          ),
        ),
      ),
    );
  }

  Widget _saveBtn(OpticalThemeData theme) {
    return Expanded(
      child: Material(
        color: theme.primary,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const ValueKey('keypad_save'),
          borderRadius: BorderRadius.circular(14),
          onTap: isSaving
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onSave();
                },
          child: Container(
            height: 48,
            alignment: Alignment.center,
            child: isSaving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.onPrimary,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      saveLabel,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.onPrimary,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
