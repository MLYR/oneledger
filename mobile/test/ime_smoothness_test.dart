// 移动端系统输入法（IME）拉起丝滑化回归测试：验证零误截屏、零根重建、零丢焦与固定底板贴键位移。
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/ledger/ledger_providers.dart';
import 'package:oneledger_mobile/features/ledger/widgets/quick_entry_category_grid.dart';
import 'package:oneledger_mobile/features/ledger/widgets/quick_entry_sections.dart';
import 'package:oneledger_mobile/features/shell/quick_entry_sheet.dart';
import 'package:oneledger_mobile/ui/glass/optical_glass_host.dart';
import 'package:oneledger_mobile/ui/surfaces/optical_surface_card.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

class _CountedChild extends StatelessWidget {
  const _CountedChild({required this.onBuild, required this.focusNode});

  final VoidCallback onBuild;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    onBuild();
    return TextField(focusNode: focusNode);
  }
}

void main() {
  testWidgets('OpticalThemeCrossFade ignores rebuilt identical prism ThemeData and captures on real theme switch', (tester) async {
    OpticalThemeCrossFade.debugCaptureAttempts = 0;
    final darkA = OpticalThemeData.darkDefault();
    final darkB = OpticalThemeData.darkDefault();
    final light = OpticalThemeData.lightDefault();

    Widget wrap(prism.ThemeData theme) => Directionality(
          textDirection: TextDirection.ltr,
          child: OpticalThemeCrossFade(
            theme: theme,
            animationsDisabled: false,
            child: const SizedBox(width: 200, height: 200),
          ),
        );

    await tester.pumpWidget(wrap(darkA.prismTheme));
    await tester.pump();
    // 新实例但语义色值完全一致时，不得误触发全屏 toImageSync 截屏与旧帧混合。
    await tester.pumpWidget(wrap(darkB.prismTheme));
    await tester.pump();
    expect(OpticalThemeCrossFade.debugCaptureAttempts, 0);

    // 真实切换深浅色主题时，应当正常触发一次快照淡出转场。
    await tester.pumpWidget(wrap(light.prismTheme));
    await tester.pump();
    expect(OpticalThemeCrossFade.debugCaptureAttempts, 1);
  });

  testWidgets('PrismGlassStage does not rebuild appBuilder across MediaQuery viewInsets frames', (tester) async {
    final controller = OpticalGlassHostController();
    addTearDown(controller.dispose);
    var appBuilderCalls = 0;
    final theme = OpticalThemeData.darkDefault();
    // 复用同一 PrismGlassStage 实例：仅当它真的依赖 MediaQuery.viewInsets 时，父层更新 viewInsets 才会触发重建。
    final stage = OpticalTheme(
      data: theme,
      child: PrismGlassStage(
        controller: controller,
        reduceTransparency: false,
        highContrast: false,
        lowRamDevice: false,
        autoAttachFrameMetrics: false,
        appBuilder: (_, _) {
          appBuilderCalls += 1;
          return const Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox.expand(),
          );
        },
        child: const SizedBox.shrink(),
      ),
    );

    Widget buildWithInset(double inset) => MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            viewInsets: EdgeInsets.only(bottom: inset),
          ),
          child: stage,
        );

    await tester.pumpWidget(buildWithInset(0));
    final baseline = appBuilderCalls;
    for (final inset in <double>[80, 180, 300, 120, 0]) {
      await tester.pumpWidget(buildWithInset(inset));
    }
    expect(appBuilderCalls, baseline);
  });

  testWidgets('OpticalSurfaceCard isolates viewInsets so overlay child and EditableText never rebuild', (tester) async {
    final theme = OpticalThemeData.darkDefault();
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    var childBuilds = 0;
    final countedChild = _CountedChild(
      onBuild: () => childBuilds += 1,
      focusNode: focusNode,
    );

    Widget buildWithInset(double inset) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: inset),
            ),
            child: OpticalTheme(
              data: theme,
              isOverlay: true,
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: OpticalSurfaceCard(child: countedChild),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildWithInset(0));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final initialState = tester.state(find.byType(EditableText));
    expect(childBuilds, 1);
    expect(focusNode.hasFocus, isTrue);

    for (final inset in <double>[100, 260, 0]) {
      await tester.pumpWidget(buildWithInset(inset));
      await tester.pump();
      expect(identical(tester.state(find.byType(EditableText)), initialState), isTrue);
      expect(focusNode.hasFocus, isTrue);
    }
    expect(childBuilds, 1);
  });

  testWidgets('QuickEntrySheet keeps fixed category plate, lifts input bar over IME, dismisses on scrim, and avoids overflow on 360dp x 1.3x', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final theme = OpticalThemeData.darkDefault();
    final accounts = [
      AccountOption(
        id: 'acc_1',
        name: '招商银行',
        accountType: 'bank',
        currency: 'CNY',
        initialBalance: Decimal.fromInt(10000),
        currentBalance: Decimal.fromInt(10000),
        createdAt: DateTime(2026, 1, 1),
      ),
    ];
    final categories = [
      const CategoryNode(
        id: 'cat_food',
        name: '餐饮',
        flowType: 'expense',
        icon: 'fork-spoon',
      ),
    ];

    Widget buildSheet(double inset, {double textScale = 1.0}) => ProviderScope(
          overrides: [
            accountsListProvider.overrideWith((_) async => accounts),
            categoriesTreeProvider.overrideWith((_) async => categories),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 800),
                textScaler: TextScaler.linear(textScale),
                viewInsets: EdgeInsets.only(bottom: inset),
              ),
              child: OpticalTheme(
                data: theme,
                isOverlay: true,
                child: const Scaffold(
                  backgroundColor: Colors.transparent,
                  resizeToAvoidBottomInset: false,
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: QuickEntrySheet(),
                  ),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildSheet(0));
    await tester.pumpAndSettle();

    final baseCardHeight = tester.getSize(find.byType(OpticalSurfaceCard)).height;
    final baseGridHeight = tester.getSize(find.byType(QuickEntryCategoryGrid)).height;

    // 聚焦备注：底板高度必须恒定（严禁塌陷骤缩），输入条保持同一 EditableTextState 引用。
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final editableState = tester.state(find.byType(EditableText));
    expect(tester.getSize(find.byType(OpticalSurfaceCard)).height, baseCardHeight);
    expect(tester.getSize(find.byType(QuickEntryCategoryGrid)).height, baseGridHeight);

    // 键盘逐帧抬升至 330：底板不变、输入条不丢焦且底边位于键盘上沿之上。
    for (final inset in <double>[120, 260, 330]) {
      await tester.pumpWidget(buildSheet(inset));
      await tester.pump();
      expect(tester.getSize(find.byType(OpticalSurfaceCard)).height, baseCardHeight);
      expect(identical(tester.state(find.byType(EditableText)), editableState), isTrue);
    }
    final barRectAt330 = tester.getRect(find.byType(QuickEntryInputBar));
    expect(barRectAt330.bottom <= 800 - 330 + 1, isTrue);

    // 点击暗化遮罩上半区（分类网格处）收起焦点而不关闭抽屉（中心点此时正被贴键输入条遮挡）。
    final scrimRect = tester.getRect(find.byKey(const ValueKey('quick_entry_ime_scrim')));
    await tester.tapAt(Offset(scrimRect.center.dx, scrimRect.top + 80));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isFalse);

    // 再次聚焦并模拟系统收起键盘 330 -> 0，应当自动失焦恢复静止态。
    await tester.tap(find.byType(TextField));
    await tester.pumpWidget(buildSheet(330));
    await tester.pump();
    await tester.pumpWidget(buildSheet(0));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isFalse);

    // 360×800 + 1.3x 字号缩放下静止与弹键盘双态均无溢出异常。
    await tester.pumpWidget(buildSheet(0, textScale: 1.3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(buildSheet(320, textScale: 1.3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
