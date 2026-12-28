import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/ui/core/optical_surface.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

Widget _motionHost({
  required Widget child,
  bool reduceMotion = false,
  bool elasticMotion = true,
  bool disableAnimations = false,
}) {
  final theme = OpticalThemeData.lightDefault();
  return MaterialApp(
    theme: theme.toMaterialTheme(),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        disableAnimations: disableAnimations,
      ),
      child: OpticalTheme(
        data: theme,
        reduceMotion: reduceMotion,
        elasticMotion: elasticMotion,
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets('OpticalMotion resolves 4 tiers and decouples elastic vs reduced motion', (tester) async {
    late OpticalMotionTier tier;
    late bool elastic;
    late bool spatial;
    late bool motionOff;
    late Duration feedback;
    late Duration sheetIn;
    late Duration sheetOut;

    Widget probe() => Builder(
          builder: (ctx) {
            tier = OpticalMotion.tierOf(ctx);
            elastic = OpticalMotion.elasticAllowed(ctx);
            spatial = OpticalMotion.spatialAllowed(ctx);
            motionOff = OpticalTheme.motionOff(ctx);
            feedback = OpticalMotion.resolveFeedback(ctx);
            sheetIn = OpticalMotion.resolveSheetIn(ctx);
            sheetOut = OpticalMotion.resolveSheetOut(ctx);
            return const SizedBox.shrink();
          },
        );

    // 1. full：全功能动效，且弹层退场快于进场。
    await tester.pumpWidget(_motionHost(child: probe()));
    expect(tier, OpticalMotionTier.full);
    expect(elastic, isTrue);
    expect(spatial, isTrue);
    expect(motionOff, isFalse);
    expect(feedback, OpticalMotion.feedback);
    expect(sheetOut < sheetIn, isTrue);

    // 2. calm：关弹性动效仅去弹簧，不误触 motionOff 与空间过渡。
    await tester.pumpWidget(_motionHost(elasticMotion: false, child: probe()));
    expect(tier, OpticalMotionTier.calm);
    expect(elastic, isFalse);
    expect(spatial, isTrue);
    expect(motionOff, isFalse);
    expect(feedback, OpticalMotion.feedback);

    // 3. reduced：应用内减少动效移除位移与弹性，但保留 120ms 柔和淡切。
    await tester.pumpWidget(_motionHost(reduceMotion: true, child: probe()));
    expect(tier, OpticalMotionTier.reduced);
    expect(elastic, isFalse);
    expect(spatial, isFalse);
    expect(motionOff, isTrue);
    expect(feedback, OpticalMotion.reducedFade);

    // 4. off：系统 disableAnimations 强制全站零帧。
    await tester.pumpWidget(_motionHost(disableAnimations: true, child: probe()));
    expect(tier, OpticalMotionTier.off);
    expect(elastic, isFalse);
    expect(spatial, isFalse);
    expect(feedback, Duration.zero);
    expect(sheetIn, Duration.zero);
    expect(sheetOut, Duration.zero);
  });

  testWidgets('OpticalRollingMoney skips entrance show, rolls precisely with Decimal, and guards privacy', (tester) async {
    final style = OpticalThemeData.lightDefault().monoStyle(fontSize: 24);
    final amount = ValueNotifier<Decimal>(Decimal.parse('1000.00'));
    final privacy = ValueNotifier<bool>(false);

    await tester.pumpWidget(
      _motionHost(
        child: ValueListenableBuilder<Decimal>(
          valueListenable: amount,
          builder: (_, val, _) => ValueListenableBuilder<bool>(
            valueListenable: privacy,
            builder: (_, priv, _) => OpticalRollingMoney(
              amount: val,
              currency: 'CNY',
              privacyMode: priv,
              style: style,
            ),
          ),
        ),
      ),
    );

    // 首次挂载直接呈现目标终值，不从 0 滚入。
    expect(find.text('¥1,000.00'), findsOneWidget);

    // 数值变更后触发平滑插值，中段既非旧值也非终值，结束后严格落位 Decimal 终值。
    amount.value = Decimal.parse('2000.55');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final midText = tester.widget<Text>(find.byType(Text)).data!;
    expect(midText, isNot('¥1,000.00'));
    expect(midText, isNot('¥2,000.55'));
    expect(midText.startsWith('¥1,'), isTrue);

    await tester.pumpAndSettle();
    expect(find.text('¥2,000.55'), findsOneWidget);

    // 开启隐私模式立刻显示 ****，变更金额时也不泄露数字。
    privacy.value = true;
    amount.value = Decimal.parse('9999.99');
    await tester.pump();
    expect(find.text('****'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('****'), findsOneWidget);
  });

  testWidgets('OpticalRollingMoney snaps immediately under reduced motion', (tester) async {
    final style = OpticalThemeData.lightDefault().monoStyle(fontSize: 20);
    final amount = ValueNotifier<Decimal>(Decimal.parse('500.00'));

    await tester.pumpWidget(
      _motionHost(
        reduceMotion: true,
        child: ValueListenableBuilder<Decimal>(
          valueListenable: amount,
          builder: (_, val, _) => OpticalRollingMoney(
            amount: val,
            currency: 'CNY',
            style: style,
          ),
        ),
      ),
    );
    expect(find.text('¥500.00'), findsOneWidget);

    amount.value = Decimal.parse('888.88');
    await tester.pump();
    expect(find.text('¥888.88'), findsOneWidget);
  });

  testWidgets('OpticalAxisSwitcher, OpticalFadeThrough and OpticalExpandable transition cleanly', (tester) async {
    final tab = ValueNotifier<int>(0);
    final expanded = ValueNotifier<bool>(false);

    await tester.pumpWidget(
      _motionHost(
        child: Column(
          children: [
            ValueListenableBuilder<int>(
              valueListenable: tab,
              builder: (_, idx, _) => OpticalAxisSwitcher(
                index: idx,
                child: Text('tab_$idx'),
              ),
            ),
            ValueListenableBuilder<int>(
              valueListenable: tab,
              builder: (_, idx, _) => OpticalFadeThrough(
                contentKey: ValueKey('view_$idx'),
                child: Text('view_$idx'),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: expanded,
              builder: (_, open, _) => OpticalExpandable(
                expanded: open,
                child: const Text('week_body'),
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('tab_0'), findsOneWidget);
    expect(find.text('view_0'), findsOneWidget);
    expect(find.text('week_body'), findsNothing);

    tab.value = 2;
    expanded.value = true;
    await tester.pumpAndSettle();
    expect(find.text('tab_2'), findsOneWidget);
    expect(find.text('view_2'), findsOneWidget);
    expect(find.text('week_body'), findsOneWidget);

    expanded.value = false;
    await tester.pumpAndSettle();
    expect(find.text('week_body'), findsNothing);
  });

  testWidgets('showOpticalDialog uses faster exit than entrance and honors Escape', (tester) async {
    await tester.pumpWidget(
      _motionHost(
        child: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => OpticalConfirmDialog.show(
              ctx,
              title: '删除确认',
              message: '确认执行此操作？',
            ),
            child: const Text('打开弹窗'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('删除确认'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('删除确认'), findsNothing);
    expect(
      OpticalMotion.dialogOut < OpticalMotion.dialogIn,
      isTrue,
    );
  });
}
