import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/features/investments/position_detail_models.dart';
import 'package:oneledger_mobile/features/investments/widgets/position_detail_sections.dart';
import 'package:oneledger_mobile/features/investments/widgets/position_trend_chart_card.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/ledger/widgets/category_cascader_sheet.dart';
import 'package:oneledger_mobile/features/overview/overview_models.dart';
import 'package:oneledger_mobile/features/overview/widgets/expense_grouping_helpers.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_cards.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_home_hero.dart';
import 'package:oneledger_mobile/features/shared/date_range_state.dart';
import 'package:oneledger_mobile/ui/surfaces/optical_surface_card.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

void main() {
  test('resolveExpenseGroupingUnit maps week/month/year/all/custom presets automatically', () {
    final now = DateTime(2026, 12, 29);
    expect(resolveExpenseGroupingUnit(DateRangeFilter.forWeek(now, today: now)), ExpenseGroupingUnit.day);
    expect(resolveExpenseGroupingUnit(DateRangeFilter.forCurrentMonth(now)), ExpenseGroupingUnit.week);
    expect(resolveExpenseGroupingUnit(DateRangeFilter.forYear(2026, today: now)), ExpenseGroupingUnit.month);
    expect(
      resolveExpenseGroupingUnit(DateRangeFilter.forCurrentMonth(now).withPreset(DateRangePreset.all, now: now)),
      ExpenseGroupingUnit.year,
    );
    expect(
      resolveExpenseGroupingUnit(
        DateRangeFilter(
          preset: DateRangePreset.custom,
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 10),
          calendarYear: 2026,
          calendarMonth: 12,
        ),
      ),
      ExpenseGroupingUnit.day,
    );
    expect(
      resolveExpenseGroupingUnit(
        DateRangeFilter(
          preset: DateRangePreset.custom,
          start: DateTime(2026, 1, 1),
          end: DateTime(2026, 12, 1),
          calendarYear: 2026,
          calendarMonth: 12,
        ),
      ),
      ExpenseGroupingUnit.month,
    );
  });

  test('groupExpenseTransactions and aggregateDayExpenseCategories preserve Decimal accuracy', () {
    final roots = [
      const CategoryNode(
        id: 'food',
        name: '餐饮',
        flowType: 'expense',
        icon: 'utensils',
        children: [
          CategoryNode(id: 'lunch', parentId: 'food', name: '午餐', flowType: 'expense'),
        ],
      ),
    ];
    final txs = [
      LedgerTransaction(
        id: 't1',
        txType: 'expense',
        accountId: 'a1',
        categoryId: 'lunch',
        amount: Decimal.parse('30.25'),
        currency: 'CNY',
        occurredAt: DateTime(2026, 12, 28, 12, 0),
        createdAt: DateTime(2026, 12, 28, 12, 0),
      ),
      LedgerTransaction(
        id: 't2',
        txType: 'expense',
        accountId: 'a1',
        categoryId: 'food',
        amount: Decimal.parse('19.75'),
        currency: 'CNY',
        occurredAt: DateTime(2026, 12, 28, 18, 0),
        createdAt: DateTime(2026, 12, 28, 18, 0),
      ),
      LedgerTransaction(
        id: 't3',
        txType: 'income',
        accountId: 'a1',
        amount: Decimal.parse('100.00'),
        currency: 'CNY',
        occurredAt: DateTime(2026, 12, 28, 9, 0),
        createdAt: DateTime(2026, 12, 28, 9, 0),
      ),
    ];

    final groups = groupExpenseTransactions(txs, ExpenseGroupingUnit.day);
    expect(groups.length, 1);
    expect(groups.first.expenseTotal, Decimal.parse('50.00'));
    expect(groups.first.incomeTotal, Decimal.parse('100.00'));

    final cats = aggregateDayExpenseCategories(txs, roots);
    expect(cats.length, 1);
    expect(cats.first.categoryName, '餐饮');
    expect(cats.first.amount, Decimal.parse('50.00'));
    expect(cats.first.children.length, 1);
    expect(cats.first.children.first.categoryName, '午餐');
    expect(cats.first.children.first.ratio, Decimal.parse('60.50'));
  });

  test('buildPositionMarketValueSeries replays BUY, SPLIT, and SELL chronologically', () {
    final pos = PositionItem(
      positionId: 'p1',
      accountId: 'a1',
      accountName: '富途',
      assetId: 'as1',
      assetClass: 'US_STOCK',
      symbol: 'AAPL',
      name: 'Apple',
      currency: 'USD',
      quantity: Decimal.fromInt(15),
      avgCost: Decimal.parse('100'),
      avgCostFx: Decimal.parse('7'),
      realizedPnl: Decimal.zero,
      dividendTotal: Decimal.zero,
      latestPrice: Decimal.parse('120'),
      baseCurrency: 'CNY',
      currentFxRate: Decimal.parse('7'),
      costBasisBase: Decimal.parse('10500'),
      marketValueNative: Decimal.parse('1800'),
      marketValueBase: Decimal.parse('12600'),
      unrealizedPnlBase: Decimal.parse('2100'),
      assetPnlBase: Decimal.parse('2100'),
      fxPnlBase: Decimal.zero,
      todayPnlBase: Decimal.zero,
      realizedPnlBase: Decimal.zero,
      dividendTotalBase: Decimal.zero,
      weightPct: Decimal.parse('100'),
    );
    final detail = PositionDetailData(
      position: pos,
      metrics: PositionDetailMetrics(
        portfolioWeightPct: Decimal.parse('100'),
        totalAssetWeightPct: Decimal.parse('100'),
        totalReturnBase: Decimal.parse('2100'),
        holdingDays: 3,
        winDays: 1,
        lossDays: 0,
        flatDays: 0,
        cumulativeDailyPnl: Decimal.parse('2100'),
      ),
      priceSeries: [
        PositionPricePoint(tradeDate: '2026-12-25', closePrice: Decimal.fromInt(100)),
        PositionPricePoint(tradeDate: '2026-12-26', closePrice: Decimal.fromInt(100)),
        PositionPricePoint(tradeDate: '2026-12-27', closePrice: Decimal.fromInt(110)),
        PositionPricePoint(tradeDate: '2026-12-28', closePrice: Decimal.fromInt(120)),
      ],
      dailyPnlSeries: const [],
      transactions: [
        InvestmentTxItem(
          id: '1', accountId: 'a1', accountName: '富途', assetId: 'as1',
          assetClass: 'US_STOCK', symbol: 'AAPL', assetName: 'Apple',
          eventType: 'BUY', quantityDelta: Decimal.fromInt(10),
          unitPrice: Decimal.fromInt(100), fee: Decimal.zero, currency: 'USD',
          fxRateUsed: Decimal.parse('7'), occurredAt: DateTime(2026, 12, 26, 10),
        ),
        InvestmentTxItem(
          id: '2', accountId: 'a1', accountName: '富途', assetId: 'as1',
          assetClass: 'US_STOCK', symbol: 'AAPL', assetName: 'Apple',
          eventType: 'SPLIT', quantityDelta: Decimal.fromInt(2),
          unitPrice: Decimal.zero, fee: Decimal.zero, currency: 'USD',
          fxRateUsed: Decimal.parse('7'), occurredAt: DateTime(2026, 12, 27, 10),
        ),
        InvestmentTxItem(
          id: '3', accountId: 'a1', accountName: '富途', assetId: 'as1',
          assetClass: 'US_STOCK', symbol: 'AAPL', assetName: 'Apple',
          eventType: 'SELL', quantityDelta: Decimal.fromInt(5),
          unitPrice: Decimal.fromInt(120), fee: Decimal.zero, currency: 'USD',
          fxRateUsed: Decimal.parse('7'), occurredAt: DateTime(2026, 12, 28, 10),
        ),
      ],
    );

    final res = buildPositionMarketValueSeries(detail);
    // 跳过建仓前的 2026-12-25
    expect(res.labels, ['12-26', '12-27', '12-28']);
    // 10*100*7=7000, 20*110*7=15400, 15*120*7=12600
    expect(res.values, [Decimal.fromInt(7000), Decimal.fromInt(15400), Decimal.fromInt(12600)]);
  });

  testWidgets('OverviewKpiGrid merges 4 items into one card, hero aligns columns, and breakeven pill centers text', (tester) async {
    final theme = OpticalThemeData.darkDefault();
    final todayData = DashboardTodayData(
      baseCurrency: 'CNY',
      asOf: DateTime(2026, 12, 29),
      netWorth: Decimal.parse('83280.05'),
      totalAssets: Decimal.parse('83928.92'),
      cashTotal: Decimal.parse('28856.48'),
      investTotal: Decimal.parse('55072.44'),
      liabilityTotal: Decimal.parse('648.87'),
      estimatedFundDelta: Decimal.zero,
      todayPnl: Decimal.parse('375.76'),
      todayPnlPct: Decimal.parse('0.69'),
      todayLivePnl: Decimal.parse('375.76'),
      todayExpense: Decimal.zero,
      todayIncome: Decimal.zero,
      yesterdaySettledPnl: Decimal.parse('-430.89'),
      yesterdaySettledPct: Decimal.parse('-0.78'),
      latestSettledDate: DateTime(2026, 12, 28),
      hasEstimated: true,
    );
    final pos = PositionItem(
      positionId: 'p1', accountId: 'a1', accountName: '华泰', assetId: 'as1',
      assetClass: 'CN_STOCK', symbol: '600666', name: '奥瑞德', currency: 'CNY',
      quantity: Decimal.fromInt(100), avgCost: Decimal.parse('4'), avgCostFx: Decimal.one,
      realizedPnl: Decimal.zero, dividendTotal: Decimal.zero, latestPrice: Decimal.parse('2.34'),
      baseCurrency: 'CNY', currentFxRate: Decimal.one, costBasisBase: Decimal.fromInt(400),
      marketValueNative: Decimal.fromInt(234), marketValueBase: Decimal.fromInt(234),
      unrealizedPnlBase: Decimal.fromInt(-166), assetPnlBase: Decimal.fromInt(-166),
      fxPnlBase: Decimal.zero, todayPnlBase: Decimal.zero, realizedPnlBase: Decimal.zero,
      dividendTotalBase: Decimal.zero, weightPct: Decimal.parse('100'),
    );
    final detail = PositionDetailData(
      position: pos,
      metrics: PositionDetailMetrics(
        portfolioWeightPct: Decimal.fromInt(100),
        totalAssetWeightPct: Decimal.fromInt(100),
        breakevenGainPct: Decimal.parse('65.50'),
        totalReturnBase: Decimal.fromInt(-166),
        holdingDays: 10, winDays: 4, lossDays: 6, flatDays: 0,
        cumulativeDailyPnl: Decimal.fromInt(-166),
      ),
      priceSeries: const [], dailyPnlSeries: const [], transactions: const [],
    );

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 800), textScaler: TextScaler.linear(1.3)),
          child: OpticalTheme(
            data: theme,
            child: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    OverviewKpiGrid(
                      items: const [
                        OverviewKpiItem(label: '本段盈亏', value: '+¥100'),
                        OverviewKpiItem(label: '股票盈亏', value: '+¥50'),
                        OverviewKpiItem(label: '基金盈亏', value: '+¥30'),
                        OverviewKpiItem(label: '加密盈亏', value: '+¥20'),
                      ],
                    ),
                    HomeHeroNetWorthCard(
                      data: todayData,
                      privacyMode: false,
                      refreshing: false,
                      onRefresh: () {},
                    ),
                    PositionHeroMetricsCard(detail: detail, privacyMode: false),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // 1 张合并 KPI 卡 + 1 张 HomeHero + 1 张 PositionHero = 3
    expect(find.byType(OpticalSurfaceCard), findsNWidgets(3));
    final pillText = tester.widget<Text>(find.text('距回本需涨 +65.5%'));
    expect(pillText.textAlign, TextAlign.center);
    // 验证三行右侧金额列右边缘对齐
    final r0 = tester.getRect(find.text('¥0.00')).right;
    final r1 = tester.getRect(find.text('+¥375.76')).right;
    final r2 = tester.getRect(find.text('−¥430.89')).right;
    expect((r0 - r1).abs() < 1.0, isTrue);
    expect((r1 - r2).abs() < 1.0, isTrue);
  });

  testWidgets('showCategoryCascaderSheet selects child category and supports clear', (tester) async {
    final theme = OpticalThemeData.darkDefault();
    final roots = [
      const CategoryNode(
        id: 'food',
        name: '餐饮',
        flowType: 'expense',
        icon: 'utensils',
        children: [
          CategoryNode(id: 'coffee', parentId: 'food', name: '咖啡饮品', flowType: 'expense'),
        ],
      ),
    ];
    String? picked;

    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: theme,
          child: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  picked = await showCategoryCascaderSheet(
                    context: ctx,
                    roots: roots,
                    txType: 'expense',
                    selectedCategoryId: null,
                  );
                },
                child: const Text('打开分类'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('咖啡饮品'));
    await tester.pumpAndSettle();
    expect(picked, 'coffee');

    await tester.tap(find.text('打开分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cat_cascader_clear_btn')));
    await tester.pumpAndSettle();
    expect(picked, '');
  });
}
