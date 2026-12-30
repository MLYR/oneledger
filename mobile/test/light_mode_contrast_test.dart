// 浅色模式对比度校准、极性锁定、壁纸薄雾遮罩与平面文字光晕回归测试（UI-MOBILE-19）。
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/ui/glass/dock_optics.dart';
import 'package:oneledger_mobile/ui/surfaces/optical_page_bar.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme_contrast.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

void main() {
  test('全部 8 套浅色预设在常规与壁纸模式下均显著深化次级文字对比度', () {
    final lightPresets =
        OneLedgerThemeCatalog.presets.where((p) => !p.isDark).toList();
    expect(lightPresets.length, 8);
    final oldDimLum = const Color(0xFF5C5858).computeLuminance();

    for (final preset in lightPresets) {
      final plainTheme = OpticalThemeData.fromPreset(
        preset,
        surfaceOpacityPercent: 100,
      );
      expect(
        OpticalThemeData.contrastRatio(plainTheme.textDim, plainTheme.surface),
        greaterThanOrEqualTo(8.5),
        reason: '${preset.id} 常规态 textDim 对比度不足',
      );
      expect(plainTheme.textDim.computeLuminance(), lessThan(oldDimLum));

      final artTheme = OpticalThemeData.fromPreset(
        preset,
        surfaceOpacityPercent: 25,
        backgroundFilePath: '/tmp/fake_wallpaper.jpg',
      );
      expect(
        OpticalThemeData.contrastRatio(artTheme.textDim, artTheme.surface),
        greaterThanOrEqualTo(11.0),
        reason: '${preset.id} 壁纸态 textDim 对比度不足',
      );
      expect(
        artTheme.textDim.computeLuminance(),
        lessThanOrEqualTo(plainTheme.textDim.computeLuminance()),
      );
    }
  });

  test('浅色叠深色壁纸锁定炭墨极性不反转白字，暗色模式保持亮色', () {
    final lightArt = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipLight,
      surfaceOpacityPercent: 25,
      backdropScrimAlpha: 64,
      backgroundFilePath: '/tmp/dark_wallpaper.jpg',
    );
    final lightInk = lightArt.cardInk(
      lightArt.textDim,
      plain: false,
      art: true,
      hero: false,
      plates: false,
      frosted: false,
    );
    expect(lightInk.computeLuminance(), lessThan(0.08));
    // 金融涨跌语义色保持品牌规范原值，非涨跌语义色仅在浅色下深化。
    expect(lightArt.finance.pnlUp.toARGB32(), 0xFFDC2626);
    expect(lightArt.finance.pnlDown.toARGB32(), 0xFF15803D);
    expect(lightArt.finance.warning.toARGB32(), 0xFF8A4B00);
    expect(lightArt.finance.income.toARGB32(), 0xFF0A5C56);

    final darkArt = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipDark,
      surfaceOpacityPercent: 25,
      backdropScrimAlpha: 64,
      backgroundFilePath: '/tmp/bright_wallpaper.jpg',
    );
    final darkInk = darkArt.cardInk(
      darkArt.textDim,
      plain: false,
      art: true,
      hero: false,
      plates: false,
      frosted: false,
    );
    expect(darkInk.computeLuminance(), greaterThan(0.3));
  });

  test('effectiveBackdropScrimAlpha 在暗色线性、在浅色非零抬升且严格单调', () {
    expect(
      OpticalThemeContrast.effectiveBackdropScrimAlpha(
        backdropScrimAlpha: 0,
        isDark: true,
      ),
      0.0,
    );
    expect(
      OpticalThemeContrast.effectiveBackdropScrimAlpha(
        backdropScrimAlpha: 64,
        isDark: true,
      ),
      closeTo(64 / 255.0, 1e-4),
    );
    expect(
      OpticalThemeContrast.effectiveBackdropScrimAlpha(
        backdropScrimAlpha: 255,
        isDark: true,
      ),
      1.0,
    );

    final s0 = OpticalThemeContrast.effectiveBackdropScrimAlpha(
      backdropScrimAlpha: 0,
      isDark: false,
    );
    final s64 = OpticalThemeContrast.effectiveBackdropScrimAlpha(
      backdropScrimAlpha: 64,
      isDark: false,
    );
    final s128 = OpticalThemeContrast.effectiveBackdropScrimAlpha(
      backdropScrimAlpha: 128,
      isDark: false,
    );
    final s255 = OpticalThemeContrast.effectiveBackdropScrimAlpha(
      backdropScrimAlpha: 255,
      isDark: false,
    );
    expect(s0, 0.0);
    expect(s64, closeTo(0.28 + (64 / 255.0) * 0.72, 1e-4));
    expect(s255, 1.0);
    expect(s0 < s64 && s64 < s128 && s128 < s255, isTrue);
  });

  testWidgets('DockOptics 在浅色壁纸模式下将未选标签保持为清晰炭墨', (tester) async {
    final theme = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipLight,
      surfaceOpacityPercent: 25,
      backdropScrimAlpha: 64,
      backgroundFilePath: '/tmp/dark_wallpaper.jpg',
    );
    Color? outsideInk;
    await tester.pumpWidget(
      MaterialApp(
        home: prism.Theme(
          data: theme.prismTheme,
          child: OpticalTheme(
            data: theme,
            artworkVisible: true,
            child: Builder(
              builder: (context) {
                outsideInk = DockOptics.of(context, enabled: false).outsideInk;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    expect(outsideInk, isNotNull);
    expect(outsideInk!.computeLuminance(), lessThan(0.08));
  });

  testWidgets('OpticalPageBar 仅在浅色壁纸态挂载柔和文字光晕', (tester) async {
    final lightArt = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipLight,
      surfaceOpacityPercent: 25,
      backgroundFilePath: '/tmp/dark_wallpaper.jpg',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: lightArt,
          artworkVisible: true,
          child: const Scaffold(
            body: OpticalPageBar(title: '首页', subtitle: '洞见账 · 全资产'),
          ),
        ),
      ),
    );
    expect(
      tester.widget<Text>(find.text('首页')).style?.shadows,
      isNotNull,
    );
    expect(
      tester.widget<Text>(find.text('洞见账 · 全资产')).style?.shadows,
      isNotNull,
    );

    final darkArt = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipDark,
      surfaceOpacityPercent: 25,
      backgroundFilePath: '/tmp/dark_wallpaper.jpg',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: darkArt,
          artworkVisible: true,
          child: const Scaffold(
            body: OpticalPageBar(title: '首页', subtitle: '洞见账 · 全资产'),
          ),
        ),
      ),
    );
    expect(tester.widget<Text>(find.text('首页')).style?.shadows, isNull);
    expect(tester.widget<Text>(find.text('洞见账 · 全资产')).style?.shadows, isNull);

    final lightPlain = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipLight,
      surfaceOpacityPercent: 80,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: lightPlain,
          artworkVisible: false,
          child: const Scaffold(
            body: OpticalPageBar(title: '首页', subtitle: '洞见账 · 全资产'),
          ),
        ),
      ),
    );
    expect(tester.widget<Text>(find.text('首页')).style?.shadows, isNull);
    expect(tester.widget<Text>(find.text('洞见账 · 全资产')).style?.shadows, isNull);
  });
}
