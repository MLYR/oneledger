// 金额高精度算术与格式化工具（全链路强制 `Decimal`，严禁使用 `double`）。
import 'package:decimal/decimal.dart';

/// 金融高精度计算与格式化工具（全链路严格使用 Decimal，禁止 double 运算）。
class MoneyUtils {
  const MoneyUtils._();

  static final Decimal zero = Decimal.zero;
  static final Decimal hundred = Decimal.fromInt(100);

  /// 安全解析后端/表单传来的金额字符串或整数为 [Decimal]。
  static Decimal parse(Object? value, {Decimal? fallback}) {
    final defaultVal = fallback ?? Decimal.zero;
    if (value == null) return defaultVal;
    if (value is Decimal) return value;
    if (value is int) return Decimal.fromInt(value);
    final raw = value.toString().trim().replaceAll(',', '');
    if (raw.isEmpty) return defaultVal;
    return Decimal.tryParse(raw) ?? defaultVal;
  }

  /// 严格解析，非法字符串返回 null（用于表单校验）。
  static Decimal? tryParse(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.trim().replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    return Decimal.tryParse(cleaned);
  }

  /// 转换为发往 FastAPI 的标准十进制字符串（无科学计数法、去除多余尾零）。
  static String toApiString(Decimal value, {int? maxFractionDigits}) {
    final target =
        maxFractionDigits != null ? roundHalfUp(value, maxFractionDigits) : value;
    return target.toString();
  }

  /// 标准四舍五入（Half-Up，纯 Decimal/Rational 实现，零 double）。
  static Decimal roundHalfUp(Decimal value, int scale) {
    if (scale < 0) {
      throw ArgumentError.value(scale, 'scale', '必须 >= 0');
    }
    final factor = Decimal.ten.pow(scale).toDecimal();
    final shifted = value * factor;
    final isNeg = shifted < Decimal.zero;
    final absShifted = shifted.abs();
    final floored = absShifted.floor();
    final remainder = absShifted - floored;
    final half = Decimal.parse('0.5');
    final roundedAbs = remainder >= half ? floored + Decimal.one : floored;
    final signed = isNeg ? -roundedAbs : roundedAbs;
    return (signed / factor).toDecimal(scaleOnInfinitePrecision: scale);
  }

  /// 安全除法（分母为 0 返回 0，默认保留 6 位小数）。
  static Decimal safeDivide(
    Decimal numerator,
    Decimal denominator, {
    int scale = 6,
  }) {
    if (denominator == Decimal.zero) return Decimal.zero;
    final ratio = numerator / denominator;
    return roundHalfUp(
      ratio.toDecimal(scaleOnInfinitePrecision: scale + 4),
      scale,
    );
  }

  /// 计算百分比数值（例如 numerator=15, denominator=100 -> 15.00）。
  static Decimal percentOf(
    Decimal numerator,
    Decimal denominator, {
    int scale = 2,
  }) {
    if (denominator == Decimal.zero) return Decimal.zero;
    final ratio = (numerator * hundred) / denominator;
    return roundHalfUp(
      ratio.toDecimal(scaleOnInfinitePrecision: scale + 4),
      scale,
    );
  }

  /// 格式化纯数字金额（支持千分位、正负号、隐私遮罩 `****`）。
  static String formatAmount(
    Decimal value, {
    int fractionDigits = 2,
    bool withCommas = true,
    bool showPlus = false,
    bool privacyMode = false,
    bool typographicMinus = true,
  }) {
    if (privacyMode) return '****';
    final rounded = roundHalfUp(value, fractionDigits);
    final isNeg = rounded < Decimal.zero;
    final isPos = rounded > Decimal.zero;
    final absStr = rounded.abs().toStringAsFixed(fractionDigits);

    final parts = absStr.split('.');
    final intPart = withCommas ? _insertCommas(parts[0]) : parts[0];
    final formattedAbs =
        parts.length > 1 ? '$intPart.${parts[1]}' : intPart;

    if (isNeg) {
      return '${typographicMinus ? '−' : '-'}$formattedAbs';
    }
    if (isPos && showPlus) {
      return '+$formattedAbs';
    }
    return formattedAbs;
  }

  /// 格式化带币种符号的金额。
  static String formatCurrency(
    Decimal value, {
    String currency = 'CNY',
    int fractionDigits = 2,
    bool withCommas = true,
    bool showPlus = false,
    bool privacyMode = false,
  }) {
    if (privacyMode) return '${currencySymbol(currency)}****';
    final rounded = roundHalfUp(value, fractionDigits);
    final isNeg = rounded < Decimal.zero;
    final isPos = rounded > Decimal.zero;
    final symbol = currencySymbol(currency);
    final absFormatted = formatAmount(
      rounded.abs(),
      fractionDigits: fractionDigits,
      withCommas: withCommas,
      showPlus: false,
      privacyMode: false,
    );
    if (isNeg) return '−$symbol$absFormatted';
    if (isPos && showPlus) return '+$symbol$absFormatted';
    return '$symbol$absFormatted';
  }

  /// 格式化涨跌幅/百分比。
  static String formatPercent(
    Decimal value, {
    bool isAlreadyPercent = true,
    int fractionDigits = 2,
    bool showPlus = true,
    bool privacyMode = false,
  }) {
    if (privacyMode) return '****%';
    final pct = isAlreadyPercent ? value : value * hundred;
    final formatted = formatAmount(
      pct,
      fractionDigits: fractionDigits,
      withCommas: false,
      showPlus: showPlus,
    );
    return '$formatted%';
  }

  /// 常用币种符号映射。
  static String currencySymbol(String currency) {
    return switch (currency.toUpperCase()) {
      'CNY' || 'RMB' => '¥',
      'USD' => r'$',
      'HKD' => r'HK$',
      'EUR' => '€',
      'GBP' => '£',
      'JPY' => '¥',
      'USDT' || 'USDC' => r'$',
      final code => '$code ',
    };
  }

  /// 按整数位从右向左每 3 位插入千分位逗号（纯字符串处理，不经浮点转换）。
  static String _insertCommas(String digits) {
    if (digits.length <= 3) return digits;
    final buffer = StringBuffer();
    final mod = digits.length % 3;
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (i - mod) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
