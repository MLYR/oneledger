import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/ui/core/optical_scroll_behavior.dart';
import 'package:oneledger_mobile/ui/glass/traveling_glass_tabs.dart';
import 'package:oneledger_mobile/ui/surfaces/optical_surface_card.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

void main() {
  for (final isDark in [false, true]) {
    testWidgets(
      'Non-overlay OpticalSurfaceCard shares uniform single-layer fill (${isDark ? "dark" : "light"})',
      (tester) async {
        final preset = isDark
            ? OneLedgerThemeCatalog.flagshipDark
            : OneLedgerThemeCatalog.flagshipLight;
        final theme = OpticalThemeData.fromPreset(
          preset,
          surfaceOpacityPercent: 25,
          backgroundFilePath: '/tmp/fake_wallpaper.jpg',
        );
        final expected = theme.effectiveCardSurface(hasBackdropArtwork: true);

        await tester.pumpWidget(
          MaterialApp(
            home: OpticalTheme(
              data: theme,
              artworkVisible: true,
              child: const Scaffold(
                body: Column(
                  children: [
                    OpticalSurfaceCard(
                      key: ValueKey('card_highlighted'),
                      highlighted: true,
                      child: Text('总净资产'),
                    ),
                    OpticalSurfaceCard(
                      key: ValueKey('card_hero'),
                      heroHighlight: true,
                      child: Text('投资总市值'),
                    ),
                    OpticalSurfaceCard(
                      key: ValueKey('card_plain'),
                      child: Text('本月收支'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        Color fillOf(String key) {
          final box = tester.widget<ColoredBox>(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(ColoredBox),
            ),
          );
          return box.color;
        }

        final highlightedColor = fillOf('card_highlighted');
        final heroColor = fillOf('card_hero');
        final plainColor = fillOf('card_plain');

        expect(highlightedColor, expected);
        expect(heroColor, expected);
        expect(plainColor, expected);
        expect(highlightedColor.a, closeTo(0.25, 0.005));
        expect(find.byType(prism.LiquidGlass), findsNothing);
        expect(find.byKey(const ValueKey('prism_feature_pane')), findsNothing);
      },
    );
  }

  testWidgets('Overlay OpticalSurfaceCard respects configurable overlayOpacityPercent and keeps BackdropFilter', (tester) async {
    final theme = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipDark,
      surfaceOpacityPercent: 20,
      overlayOpacityPercent: 40,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: theme,
          isOverlay: true,
          child: const Scaffold(
            body: OpticalSurfaceCard(
              key: ValueKey('overlay_hero'),
              heroHighlight: true,
              child: Text('弹窗内容'),
            ),
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('overlay_hero')),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    final box = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byKey(const ValueKey('overlay_hero')),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(box.color.a, closeTo(0.40, 0.01));
    expect(OpticalThemeData.darkDefault().overlayOpacityPercent, 85);
  });

  testWidgets('TravelingGlassTabs rail shares card surfaceOpacityPercent', (tester) async {
    final theme = OpticalThemeData.fromPreset(
      OneLedgerThemeCatalog.flagshipDark,
      surfaceOpacityPercent: 22,
      backgroundFilePath: '/tmp/fake_wallpaper.jpg',
    );
    final expected = theme.effectiveCardSurface(hasBackdropArtwork: true);
    await tester.pumpWidget(
      MaterialApp(
        home: prism.Theme(
          data: theme.prismTheme,
          child: OpticalTheme(
            data: theme,
            artworkVisible: true,
            child: Scaffold(
              body: TravelingGlassTabs(
                compact: true,
                labels: const ['首页', '总览', '投资', '收支'],
                selectedIndex: 0,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    final railBox = tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)).firstWhere(
          (w) =>
              w.decoration is ShapeDecoration &&
              (w.decoration as ShapeDecoration).shape is StadiumBorder &&
              (w.decoration as ShapeDecoration).color == expected,
        );
    expect((railBox.decoration as ShapeDecoration).color, expected);
    expect(expected.a, closeTo(0.22, 0.005));
  });

  testWidgets(
    'OneLedgerScrollBehavior removes Android StretchingOverscrollIndicator while keeping RefreshIndicator working',
    (tester) async {
      var refreshed = false;
      final theme = OpticalThemeData.darkDefault();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android, useMaterial3: true),
          scrollBehavior: const OneLedgerScrollBehavior(),
          home: OpticalTheme(
            data: theme,
            child: Scaffold(
              body: RefreshIndicator(
                onRefresh: () async => refreshed = true,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  children: const [
                    SizedBox(height: 120, child: Text('股票持仓')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      expect(find.byType(StretchEffect), findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0, 320));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(refreshed, isTrue);
    },
  );
}
