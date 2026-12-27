import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/theme/optical_theme.dart';

final Decimal _tenThousand = Decimal.fromInt(10000);
final Decimal _thousand = Decimal.fromInt(1000);

/// 盈亏着色：零值中性，正负严格遵循独立金融语义色（CN/Global 解耦）。
Color overviewPnlColor(OpticalThemeData theme, Decimal value) {
  if (value > Decimal.zero) return theme.finance.pnlUp;
  if (value < Decimal.zero) return theme.finance.pnlDown;
  return theme.text;
}

/// 紧凑金额格式化（用于日历单元格，全链路 Decimal 零 double）。
String overviewCompactAmount(
  Decimal value, {
  bool showPlus = false,
  bool privacyMode = false,
}) {
  if (privacyMode) return '***';
  final isNeg = value < Decimal.zero;
  final isPos = value > Decimal.zero;
  final abs = value.abs();
  final prefix = isNeg ? '−' : (isPos && showPlus ? '+' : '');
  if (abs >= _tenThousand) {
    final scaled = MoneyUtils.safeDivide(abs, _tenThousand, scale: 1);
    return '$prefix${scaled.toStringAsFixed(1)}w';
  }
  if (abs >= _thousand) {
    final scaled = MoneyUtils.safeDivide(abs, _thousand, scale: 1);
    return '$prefix${scaled.toStringAsFixed(1)}k';
  }
  return '$prefix${MoneyUtils.roundHalfUp(abs, 0).toStringAsFixed(0)}';
}

/// 本地时区格式化 `MM-DD HH:mm`。
String formatLocalMdHm(DateTime dt) {
  final local = dt.toLocal();
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final h = local.hour.toString().padLeft(2, '0');
  final min = local.minute.toString().padLeft(2, '0');
  return '$m-$d $h:$min';
}

/// 本地时区格式化 `MM-DD`。
String formatLocalMd(DateTime dt) {
  final local = dt.toLocal();
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$m-$d';
}

/// 从当前光学主题动态派生多序列图表色板（严禁硬编码十六进制色值）。
List<Color> deriveOverviewPalette(OpticalThemeData theme) {
  final base = HSLColor.fromColor(theme.primary);
  final accent = HSLColor.fromColor(theme.accent);
  final light = theme.isDark ? 0.66 : 0.44;
  return <Color>[
    theme.primary,
    theme.finance.income,
    theme.accent,
    theme.finance.warning,
    base
        .withHue((base.hue + 48) % 360)
        .withSaturation(base.saturation.clamp(0.45, 0.78))
        .withLightness(light)
        .toColor(),
    accent
        .withHue((accent.hue + 145) % 360)
        .withSaturation(accent.saturation.clamp(0.42, 0.75))
        .withLightness(light)
        .toColor(),
    base
        .withHue((base.hue + 210) % 360)
        .withSaturation(base.saturation.clamp(0.38, 0.72))
        .withLightness(light)
        .toColor(),
    theme.textDim,
  ];
}

/// 品类短标签映射（统一简洁中文）。
String overviewAssetClassLabel(String assetClass) {
  return switch (assetClass.toUpperCase()) {
    'CN_STOCK' => 'A股',
    'HK_STOCK' => '港股',
    'US_STOCK' => '美股',
    'CN_FUND' => '基金',
    'CN_QDII' => 'QDII',
    'CRYPTO' => '虚拟币',
    'CRYPTO_FUTURES' => '合约',
    'CASH' => '现金',
    final other => other,
  };
}
