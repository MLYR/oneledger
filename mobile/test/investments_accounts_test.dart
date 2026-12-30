import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/accounts/account_models.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/features/investments/investment_providers.dart';
import 'package:oneledger_mobile/features/investments/widgets/holding_compact_list.dart';
import 'package:oneledger_mobile/features/investments/widgets/investment_summary_header.dart';
import 'package:oneledger_mobile/features/shared/category_donut_chart.dart';
import 'package:oneledger_mobile/features/shared/line_curve_chart.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

PositionItem _samplePosition({
  required String id,
  required String name,
  required String symbol,
  required String assetClass,
  bool isEstimated = false,
}) {
  return PositionItem(
    positionId: id,
    accountId: 'acc_1',
    accountName: '证券账户',
    assetId: 'asset_$id',
    assetClass: assetClass,
    symbol: symbol,
    name: name,
    currency: 'CNY',
    quantity: Decimal.fromInt(100),
    avgCost: Decimal.parse('10.00'),
    avgCostFx: Decimal.one,
    realizedPnl: Decimal.parse('120.00'),
    dividendTotal: Decimal.parse('30.00'),
    latestPrice: Decimal.parse('11.50'),
    isEstimated: isEstimated,
    baseCurrency: 'CNY',
    currentFxRate: Decimal.one,
    costBasisBase: Decimal.parse('1000.00'),
    marketValueNative: Decimal.parse('1150.00'),
    marketValueBase: Decimal.parse('1150.00'),
    unrealizedPnlBase: Decimal.parse('150.00'),
    unrealizedPnlPct: Decimal.parse('15.00'),
    assetPnlBase: Decimal.parse('150.00'),
    fxPnlBase: Decimal.zero,
    todayPnlBase: Decimal.parse('25.00'),
    realizedPnlBase: Decimal.parse('120.00'),
    dividendTotalBase: Decimal.parse('30.00'),
    yesterdayPnlBase: Decimal.parse('-10.00'),
    yesterdayChangePct: Decimal.parse('-0.86'),
    livePnlBase: Decimal.parse('25.00'),
    liveChangePct: Decimal.parse('2.22'),
    liveStatus: 'live',
    weightPct: Decimal.parse('50.00'),
  );
}

void main() {
  testWidgets('HoldingCompactList shows shared 5-column header, full name, and privacy mask', (tester) async {
    final items = [
      _samplePosition(
        id: 'p1',
        name: '华夏纳斯达克100交易型开放式指数证券投资基金联接(QDII)A',
        symbol: '012922',
        assetClass: 'CN_QDII',
        isEstimated: true,
      ),
      _samplePosition(
        id: 'p2',
        name: '贵州茅台',
        symbol: '600519',
        assetClass: 'CN_STOCK',
      ),
    ];

    Widget wrap({required bool privacy}) => MaterialApp(
          home: OpticalTheme(
            data: OpticalThemeData.lightDefault(),
            child: Scaffold(
              body: HoldingCompactList(items: items, privacyMode: privacy),
            ),
          ),
        );

    await tester.pumpWidget(wrap(privacy: false));
    expect(find.text('总市值'), findsOneWidget);
    expect(find.text('昨日'), findsOneWidget);
    expect(find.text('今日'), findsOneWidget);
    expect(find.text('持有'), findsOneWidget);
    expect(find.text('累计'), findsOneWidget);
    expect(find.text('华夏纳斯达克100交易型开放式指数证券投资基金联接(QDII)A'), findsOneWidget);
    expect(find.text('估'), findsOneWidget);
    expect(find.text('基金·QDII'), findsOneWidget);
    expect(find.text('股票·A股'), findsOneWidget);
    expect(find.text('+300.00'), findsNWidgets(2));

    await tester.pumpWidget(wrap(privacy: true));
    expect(find.text('****'), findsWidgets);
    expect(find.text('+300.00'), findsNothing);
  });

  test('AccountDailyHistoryData parses backend daily-history JSON with Decimal precision', () {
    final parsed = AccountDailyHistoryData.fromJson({
      'account_id': 'acc_1',
      'account_name': '富途证券',
      'account_type': 'brokerage_cash',
      'group': 'investment',
      'currency': 'USD',
      'base_currency': 'CNY',
      'start_date': '2026-12-25',
      'end_date': '2026-12-26',
      'current_balance': '100.00',
      'total_inflow': '500.50',
      'total_outflow': '100.25',
      'net_change': '400.25',
      'points': [
        {
          'date': '2026-12-25',
          'inflow': '0.00',
          'outflow': '100.25',
          'net_change': '-100.25',
          'closing_balance': '100.00',
          'invest_market_value_base': '2940.00',
          'total_asset_base': '3640.00',
          'total_asset_delta_base': '-100.25',
          'tx_count': 1,
        },
        {
          'date': '2026-12-26',
          'inflow': '500.50',
          'outflow': '0.00',
          'net_change': '500.50',
          'closing_balance': '600.50',
          'invest_market_value_base': '3080.00',
          'total_asset_base': '3780.00',
          'total_asset_delta_base': '140.00',
          'tx_count': 2,
        },
      ],
    });

    expect(parsed.group, 'investment');
    expect(parsed.points.length, 2);
    expect(parsed.totalInflow, Decimal.parse('500.50'));
    expect(parsed.points[0].investMarketValueBase, Decimal.parse('2940.00'));
    expect(parsed.points[1].totalAssetBase, Decimal.parse('3780.00'));
    expect(parsed.points[1].totalAssetDeltaBase, Decimal.parse('140.00'));
  });

  testWidgets('OpticalLineCurveChart and OpticalDonutChart render via fl_chart with privacy mask', (tester) async {
    DonutSlice? tappedSlice;
    final theme = OpticalThemeData.lightDefault();

    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: theme,
          child: Scaffold(
            body: Column(
              children: [
                OpticalLineCurveChart(
                  labels: const ['12-24', '12-25', '12-26'],
                  series: [
                    CurveSeries(
                      label: '总资产',
                      color: theme.primary,
                      values: [
                        Decimal.parse('10000.00'),
                        Decimal.parse('10250.50'),
                        Decimal.parse('10500.00'),
                      ],
                    ),
                  ],
                  refLine: CurveRefLine(
                    value: Decimal.parse('10100.00'),
                    label: '均价 10100',
                  ),
                ),
                OpticalDonutChart(
                  slices: [
                    DonutSlice(
                      key: 'food',
                      label: '餐饮',
                      value: Decimal.parse('600.00'),
                      color: theme.primary,
                    ),
                    DonutSlice(
                      key: 'shop',
                      label: '购物',
                      value: Decimal.parse('400.00'),
                      color: theme.accent,
                    ),
                  ],
                  onSelectSlice: (s) => tappedSlice = s,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LineChart), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    await tester.tap(find.text('餐饮'));
    expect(tappedSlice?.key, 'food');

    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: theme,
          child: Scaffold(
            body: OpticalDonutChart(
              privacyMode: true,
              slices: [
                DonutSlice(
                  key: 'food',
                  label: '餐饮',
                  value: Decimal.parse('600.00'),
                  color: theme.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('****'), findsWidgets);
  });

  test('formatInvestmentsRefreshFeedback covers all 5 sync and quote result states', () {
    expect(
      formatInvestmentsRefreshFeedback(syncedCount: 1, quotesFromCache: false),
      '行情与币安资产已刷新（已同步 1 个交易所）',
    );
    expect(
      formatInvestmentsRefreshFeedback(syncedCount: 0, quotesFromCache: false),
      '行情已刷新',
    );
    expect(
      formatInvestmentsRefreshFeedback(
        syncedCount: 0,
        quotesFromCache: false,
        exchangeError: '授权失效',
      ),
      '行情已刷新，币安同步失败：授权失效',
    );
    expect(
      formatInvestmentsRefreshFeedback(syncedCount: 1, quotesFromCache: true),
      '币安资产已同步，行情刷新受限（当前展示离线缓存）',
    );
    expect(
      formatInvestmentsRefreshFeedback(
        syncedCount: 0,
        quotesFromCache: true,
        exchangeError: '超时',
        quoteError: '网络错误',
      ),
      '网络异常，刷新失败，当前展示离线缓存',
    );
  });

  testWidgets('InvestmentSummaryHeader renders a single unified 刷新 button', (tester) async {
    var tapped = 0;
    final resp = PositionsResponse(
      summary: PositionsSummary(
        baseCurrency: 'CNY',
        totalMarketValue: Decimal.parse('1000.00'),
        totalCostBasis: Decimal.parse('900.00'),
        totalUnrealizedPnl: Decimal.parse('100.00'),
        totalAssetPnl: Decimal.parse('100.00'),
        totalFxPnl: Decimal.zero,
        totalTodayPnl: Decimal.parse('10.00'),
        totalRealizedPnl: Decimal.zero,
        totalDividend: Decimal.zero,
        futuresEquityBase: Decimal.zero,
        futuresUnrealizedPnlBase: Decimal.zero,
        futuresTodayPnlBase: Decimal.zero,
        futuresPositionCount: 0,
        todayLivePnl: Decimal.parse('10.00'),
        yesterdaySettledPnl: Decimal.parse('5.00'),
        hasEstimated: false,
      ),
      items: const <PositionItem>[],
      fetchedAt: DateTime(2026, 12, 30),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: OpticalTheme(
            data: OpticalThemeData.lightDefault(),
            child: Scaffold(
              body: InvestmentSummaryHeader(
                response: resp,
                privacyMode: false,
                onRefresh: () => tapped += 1,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('刷新'), findsOneWidget);
    expect(find.text('同步币安'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('investments_refresh_button')));
    expect(tapped, 1);
  });
}
