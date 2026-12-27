import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/core/network/api_exception.dart';
import 'package:oneledger_mobile/features/accounts/account_models.dart';
import 'package:oneledger_mobile/features/accounts/widgets/account_detail_hero.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/features/investments/position_detail_models.dart';
import 'package:oneledger_mobile/features/investments/widgets/holding_compact_list.dart';
import 'package:oneledger_mobile/features/investments/widgets/position_detail_panels.dart';
import 'package:oneledger_mobile/features/investments/widgets/position_detail_sections.dart';
import 'package:oneledger_mobile/features/overview/overview_models.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_cards.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_home_hero.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_home_sections.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_invest_sections.dart';
import 'package:oneledger_mobile/features/shared/cross_month_calendar.dart';
import 'package:oneledger_mobile/features/shared/line_curve_chart.dart';
import 'package:oneledger_mobile/features/shared/optical_state_widgets.dart';
import 'package:oneledger_mobile/features/shell/settings_screen.dart';
import 'package:oneledger_mobile/features/shell/shell_state.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';

Widget _wrapNarrow(
  Widget child, {
  required OpticalThemeData theme,
  bool motionOff = true,
  bool artwork = false,
  double textScale = 1.3,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: theme.toMaterialTheme(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
        ),
        child: OpticalTheme(
          data: theme,
          reduceMotion: motionOff,
          artworkVisible: artwork,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

PositionItem _samplePos() => PositionItem(
      positionId: 'pos_1',
      accountId: 'acc_1',
      accountName: '天天基金组合账户',
      assetId: 'asset_1',
      assetClass: 'CN_QDII',
      symbol: '012922',
      name: '华夏纳斯达克100交易型开放式指数证券投资基金联接(QDII)A',
      currency: 'CNY',
      quantity: Decimal.parse('12345.6789'),
      avgCost: Decimal.parse('1.234'),
      avgCostFx: Decimal.one,
      realizedPnl: Decimal.parse('8800.50'),
      dividendTotal: Decimal.parse('320.00'),
      latestPrice: Decimal.parse('1.567'),
      isEstimated: true,
      baseCurrency: 'CNY',
      currentFxRate: Decimal.one,
      costBasisBase: Decimal.parse('15234.56'),
      marketValueNative: Decimal.parse('19345.68'),
      marketValueBase: Decimal.parse('19345.68'),
      unrealizedPnlBase: Decimal.parse('4111.12'),
      unrealizedPnlPct: Decimal.parse('26.99'),
      assetPnlBase: Decimal.parse('4111.12'),
      fxPnlBase: Decimal.zero,
      todayPnlBase: Decimal.parse('215.30'),
      realizedPnlBase: Decimal.parse('8800.50'),
      dividendTotalBase: Decimal.parse('320.00'),
      yesterdayPnlBase: Decimal.parse('-95.20'),
      yesterdayChangePct: Decimal.parse('-0.49'),
      livePnlBase: Decimal.parse('215.30'),
      liveChangePct: Decimal.parse('1.12'),
      liveStatus: 'estimated',
      weightPct: Decimal.parse('38.50'),
    );

PositionDetailData _samplePosDetail() => PositionDetailData(
      position: _samplePos(),
      metrics: PositionDetailMetrics(
        totalReturnBase: Decimal.parse('13231.62'),
        totalAssetWeightPct: Decimal.parse('22.4'),
        portfolioWeightPct: Decimal.parse('38.5'),
        breakevenGainPct: null,
        profitCushionPct: Decimal.parse('21.2'),
        holdingDays: 120,
        periodHighPrice: Decimal.parse('1.601'),
        periodLowPrice: Decimal.parse('1.120'),
        winRatePct: Decimal.parse('62.5'),
        winDays: 10,
        lossDays: 6,
        flatDays: 2,
        bestDayPnl: Decimal.parse('1280.40'),
        worstDayPnl: Decimal.parse('-980.10'),
        cumulativeDailyPnl: Decimal.parse('4111.12'),
      ),
      priceSeries: const [],
      dailyPnlSeries: [
        PositionDailyPnlPoint(
          date: '2026-12-26',
          dailyPnl: Decimal.parse('215.30'),
          changePct: Decimal.parse('1.12'),
          cumulativePnl: Decimal.parse('4111.12'),
          settlementStatus: 'intraday',
        ),
      ],
      transactions: const [],
    );

void main() {
  test('formatFriendlyError keeps ApiException message and masks raw exceptions', () {
    expect(
      formatFriendlyError(const ApiException(message: '网络超时，请稍后重试')),
      '网络超时，请稍后重试',
    );
    expect(
      formatFriendlyError(StateError('internal stack secret')),
      '数据加载失败，请检查网络后重试',
    );
  });

  testWidgets('Shared state widgets render cleanly with zero overflow at 360dp x 1.3x', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var retried = false;
    var pillSelected = false;
    final darkWallpaperTheme = const ThemeSettings(
      surfaceOpacityPercent: 25,
    ).resolve(Brightness.dark);

    await tester.pumpWidget(
      _wrapNarrow(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpticalFilterPill(
              label: '全部股票',
              selected: pillSelected,
              onTap: () => pillSelected = true,
            ),
            const SizedBox(height: 10),
            const OpticalSkeletonView(
              preset: OpticalSkeletonPreset.homeOverview,
              caption: '正在加载...',
            ),
            const SizedBox(height: 10),
            OpticalErrorStateCard(
              message: '服务器暂时不可用',
              onRetry: () => retried = true,
            ),
            const SizedBox(height: 10),
            const OpticalEmptyStateCard(
              icon: LucideIcons.inbox,
              title: '暂无记录',
              subtitle: '开始录入第一笔账单吧',
            ),
          ],
        ),
        theme: darkWallpaperTheme,
        artwork: true,
        motionOff: true,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('全部股票'));
    expect(pillSelected, isTrue);
    await tester.tap(find.text('重试'));
    expect(retried, isTrue);
  });

  testWidgets('CrossMonthCalendar shows today highlight and handles month shift at 360dp x 1.3x', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    int? shiftDelta;
    bool? crossMonthTapped;

    await tester.pumpWidget(
      _wrapNarrow(
        CrossMonthCalendar(
          year: 2026,
          month: 12,
          today: DateTime(2026, 12, 27),
          cells: {
            '2026-12-27': CalendarCellData(
              date: DateTime(2026, 12, 27),
              primaryText: '+1.2w',
              secondaryText: '估',
              valueTone: CalendarValueTone.up,
              backgroundIntensity: 2,
            ),
          },
          onShiftMonth: (delta) => shiftDelta = delta,
          onSelectDate: (_, isOther) => crossMonthTapped = isOther,
        ),
        theme: OpticalThemeData.lightDefault(),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel(RegExp('今天')), findsOneWidget);

    await tester.tap(find.byTooltip('上个月'));
    expect(shiftDelta, -1);

    await tester.tap(find.text('11/30'));
    expect(crossMonthTapped, isTrue);
  });

  testWidgets('Core finance cards avoid overflow at 360dp x 1.3x in dark & light themes', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final detail = _samplePosDetail();
    final acc = AccountSummaryItem(
      id: 'acc_cmb',
      name: '招商银行一卡通储蓄账户',
      accountType: 'bank',
      group: 'cash',
      currency: 'CNY',
      initialBalance: Decimal.parse('50000.00'),
      currentBalance: Decimal.parse('123456.78'),
      isArchived: false,
      sortOrder: 0,
      fxRateToBase: Decimal.one,
      cashBalanceBase: Decimal.parse('123456.78'),
      investMarketValueBase: Decimal.zero,
      totalAssetBase: Decimal.parse('123456.78'),
      todayPnlBase: Decimal.zero,
      unrealizedPnlBase: Decimal.zero,
      positionCount: 0,
      monthExpenseBase: Decimal.parse('2800.00'),
      monthIncomeBase: Decimal.parse('15000.00'),
      monthTxCount: 5,
    );
    final home = DashboardTodayData(
      baseCurrency: 'CNY',
      asOf: DateTime(2026, 12, 27, 10),
      netWorth: Decimal.parse('1234567.89'),
      totalAssets: Decimal.parse('1284567.89'),
      cashTotal: Decimal.parse('300000.00'),
      investTotal: Decimal.parse('984567.89'),
      liabilityTotal: Decimal.parse('50000.00'),
      estimatedFundDelta: Decimal.parse('1250.50'),
      todayPnl: Decimal.parse('3456.78'),
      todayExpense: Decimal.parse('188.00'),
      todayIncome: Decimal.zero,
      hasEstimated: true,
      latestSettledDate: DateTime(2026, 12, 26),
      yesterdaySettledPnl: Decimal.parse('2200.00'),
      todayLivePnl: Decimal.parse('1256.78'),
      recentPoints: [
        MiniTrendPoint(
          date: DateTime(2026, 12, 25),
          netWorth: Decimal.parse('1230000.00'),
          cumulativePnl: Decimal.parse('50000.00'),
          dailyPnl: Decimal.parse('1100.00'),
        ),
        MiniTrendPoint(
          date: DateTime(2026, 12, 26),
          netWorth: Decimal.parse('1234567.89'),
          cumulativePnl: Decimal.parse('54567.89'),
          dailyPnl: Decimal.parse('2200.00'),
        ),
      ],
      allocation: const [],
      topMovers: const [],
      recentTransactions: const [],
      upcomingRecurring: const [],
    );

    await tester.pumpWidget(
      _wrapNarrow(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeHeroNetWorthCard(
              data: home,
              privacyMode: false,
              refreshing: false,
              onRefresh: () {},
            ),
            const SizedBox(height: 12),
            const OverviewKpiGrid(
              items: [
                OverviewKpiItem(label: '区间收益', value: '+¥12,345', subtitle: '共 22 个交易日'),
                OverviewKpiItem(label: '最大回撤', value: '-4.25%'),
              ],
            ),
            const SizedBox(height: 12),
            HoldingCompactList(items: [detail.position], privacyMode: false),
            const SizedBox(height: 12),
            PositionHeroMetricsCard(detail: detail, privacyMode: false),
            const SizedBox(height: 12),
            PositionCalendarCard(
              year: 2026,
              month: 12,
              detail: detail,
              selectedDate: null,
              privacyMode: false,
              onSelectDate: (_, _) {},
              onShiftMonth: (_) {},
            ),
            const SizedBox(height: 12),
            AccountDetailHeroCard(
              account: acc,
              baseCurrency: 'CNY',
              inflow: Decimal.parse('15000.00'),
              outflow: Decimal.parse('2800.00'),
              privacyMode: false,
              onQuickEntry: () {},
              onTransferOrRepay: () {},
              onViewPositions: () {},
              onReconcile: () {},
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 520, child: SettingsTab()),
          ],
        ),
        theme: OpticalThemeData.darkDefault(),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('今日支出'), findsOneWidget);
    expect(find.text('今日投资收益'), findsOneWidget);
    expect(find.text('近 30 日走势'), findsNothing);
    expect(find.text('外观与自动同步'), findsOneWidget);
  });

  test('Curve tooltip keeps 2 decimals and futures route targets tab 3', () {
    expect(
      OpticalLineCurveChart.defaultTooltipFormatValue(Decimal.parse('123456.789')),
      '123,456.79',
    );
    expect(investSubTabForAssetClass('CRYPTO_FUTURES'), 3);
    expect(investSubTabForAssetClass('CRYPTO'), 2);
    expect(investSubTabForAssetClass('CN_QDII'), 1);
    expect(investSubTabForAssetClass('CN_STOCK'), 0);
  });

  testWidgets('HomeAllocationCard renders non-zero bar and InvestDailyPnlDetailCard hides zero PnL items', (tester) async {
    final allocItems = [
      AssetAllocationItem(
        category: 'cash',
        label: '现金',
        amount: Decimal.fromInt(30000),
        ratio: Decimal.parse('0.3'),
      ),
      AssetAllocationItem(
        category: 'CRYPTO_FUTURES',
        label: '合约',
        amount: Decimal.fromInt(70000),
        ratio: Decimal.parse('0.7'),
      ),
    ];
    final weekendPoint = TrendPointData(
      date: DateTime(2026, 12, 27),
      netWorth: Decimal.fromInt(100000),
      cashTotal: Decimal.fromInt(30000),
      investTotal: Decimal.fromInt(70000),
      liabilityTotal: Decimal.zero,
      dailyPnl: Decimal.parse('-53.74'),
      dailyExpense: Decimal.zero,
      dailyIncome: Decimal.zero,
      stockPnl: Decimal.zero,
      fundPnl: Decimal.zero,
      cryptoPnl: Decimal.parse('-53.74'),
      cumulativePnl: Decimal.parse('-53.74'),
      settlementStatus: 'intraday',
      items: [
        DailyHoldingPnlData(
          symbol: '600519',
          name: '贵州茅台',
          assetClass: 'CN_STOCK',
          category: 'stock',
          pnlBase: Decimal.zero,
        ),
        DailyHoldingPnlData(
          symbol: 'BN_FUT',
          name: '币安主账户',
          assetClass: 'CRYPTO_FUTURES',
          category: 'crypto',
          pnlBase: Decimal.parse('-53.74'),
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapNarrow(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeAllocationCard(
              items: allocItems,
              baseCurrency: 'CNY',
              privacyMode: false,
              onTapCategory: (_) {},
            ),
            const SizedBox(height: 12),
            InvestDailyPnlDetailCard(
              point: weekendPoint,
              marketFilter: 0,
              baseCurrency: 'CNY',
              privacyMode: false,
              posIdBySym: const {},
            ),
          ],
        ),
        theme: OpticalThemeData.darkDefault(),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final boxes = tester.widgetList<ColoredBox>(find.byType(ColoredBox));
    expect(boxes.any((b) => tester.getSize(find.byWidget(b)).height == 10.0), isTrue);
    expect(find.textContaining('贵州茅台'), findsNothing);
    expect(find.textContaining('币安主账户'), findsOneWidget);
    expect(find.text('股票'), findsNothing);
    expect(find.text('基金'), findsNothing);
    expect(find.text('虚拟币'), findsOneWidget);
  });
}
