import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/investments/futures_models.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/features/investments/position_detail_models.dart';
import 'package:oneledger_mobile/features/investments/widgets/closed_positions_section.dart';
import 'package:oneledger_mobile/features/investments/widgets/holding_category_footer.dart';
import 'package:oneledger_mobile/features/investments/widgets/holding_compact_list.dart';
import 'package:oneledger_mobile/features/investments/widgets/position_rounds_tx_card.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/ledger/widgets/ledger_timeline_widgets.dart';
import 'package:oneledger_mobile/features/overview/overview_models.dart';
import 'package:oneledger_mobile/features/overview/views/overview_invest_helpers.dart';
import 'package:oneledger_mobile/features/overview/widgets/expense_grouping_helpers.dart';
import 'package:oneledger_mobile/features/overview/widgets/overview_home_extra.dart';
import 'package:oneledger_mobile/features/shell/shell_state.dart';
import 'package:oneledger_mobile/ui/surfaces/optical_surface_card.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

PositionItem _mkPos({
  required String id,
  required String assetClass,
  required String name,
  required String mv,
  required String cost,
  required String qty,
  required String avgCost,
  String unr = '0',
  String realized = '0',
  String div = '0',
  bool isClosed = false,
  int roundCount = 1,
  String? closedAt,
}) {
  return PositionItem(
    positionId: id,
    accountId: 'a1',
    accountName: '券商',
    assetId: 'as_$id',
    assetClass: assetClass,
    symbol: id.toUpperCase(),
    name: name,
    currency: 'CNY',
    quantity: Decimal.parse(qty),
    avgCost: Decimal.parse(avgCost),
    avgCostFx: Decimal.one,
    realizedPnl: Decimal.parse(realized),
    dividendTotal: Decimal.parse(div),
    latestPrice: Decimal.parse(avgCost),
    baseCurrency: 'CNY',
    currentFxRate: Decimal.one,
    costBasisBase: Decimal.parse(cost),
    marketValueNative: Decimal.parse(mv),
    marketValueBase: Decimal.parse(mv),
    unrealizedPnlBase: Decimal.parse(unr),
    assetPnlBase: Decimal.parse(unr),
    fxPnlBase: Decimal.zero,
    todayPnlBase: Decimal.zero,
    realizedPnlBase: Decimal.parse(realized),
    dividendTotalBase: Decimal.parse(div),
    weightPct: Decimal.zero,
    isClosed: isClosed,
    roundCount: roundCount,
    closedAt: closedAt,
  );
}

void main() {
  test('computeCurrentCategoryMarketValues sums active holdings and futures equity', () {
    final resp = PositionsResponse(
      summary: PositionsSummary(
        baseCurrency: 'CNY',
        totalMarketValue: Decimal.parse('10000'),
        totalCostBasis: Decimal.parse('9000'),
        totalUnrealizedPnl: Decimal.parse('1000'),
        totalAssetPnl: Decimal.parse('1000'),
        totalFxPnl: Decimal.zero,
        totalTodayPnl: Decimal.zero,
        totalRealizedPnl: Decimal.parse('500'),
        totalDividend: Decimal.zero,
        futuresEquityBase: Decimal.parse('2500'),
        futuresUnrealizedPnlBase: Decimal.zero,
        futuresTodayPnlBase: Decimal.zero,
        futuresPositionCount: 1,
      ),
      items: [
        _mkPos(id: 's1', assetClass: 'CN_STOCK', name: '茅台', mv: '3000', cost: '2500', qty: '2', avgCost: '1250'),
        _mkPos(id: 's2', assetClass: 'CN_STOCK', name: '已清', mv: '9999', cost: '0', qty: '0', avgCost: '0', isClosed: true),
        _mkPos(id: 'f1', assetClass: 'CN_QDII', name: '纳指', mv: '4000', cost: '3500', qty: '100', avgCost: '35'),
        _mkPos(id: 'c1', assetClass: 'CRYPTO', name: 'BTC', mv: '500', cost: '500', qty: '0.01', avgCost: '50000'),
      ],
      fetchedAt: DateTime(2026, 12, 29),
    );
    final mv = computeCurrentCategoryMarketValues(resp);
    expect(mv.stockMv, Decimal.parse('3000'));
    expect(mv.fundMv, Decimal.parse('4000'));
    expect(mv.cryptoMv, Decimal.parse('3000')); // 500 现货 + 2500 合约净权益
  });

  test('nested expense grouping clamps cross-month weeks and excludes investment_link', () {
    final txs = [
      LedgerTransaction(
        id: 't1', txType: 'expense', accountId: 'a1', amount: Decimal.parse('100'),
        currency: 'CNY', occurredAt: DateTime(2026, 11, 30, 12, 0), createdAt: DateTime(2026, 11, 30, 12, 0),
      ),
      LedgerTransaction(
        id: 't2', txType: 'expense', accountId: 'a1', amount: Decimal.parse('50'),
        currency: 'CNY', occurredAt: DateTime(2026, 12, 1, 12, 0), createdAt: DateTime(2026, 12, 1, 12, 0),
      ),
      LedgerTransaction(
        id: 't3', txType: 'income', accountId: 'a1', amount: Decimal.parse('500'),
        currency: 'CNY', occurredAt: DateTime(2026, 12, 2, 12, 0), createdAt: DateTime(2026, 12, 2, 12, 0),
        source: 'investment_link',
      ),
    ];
    final weeks = groupExpenseTransactionsByWeekClamped(
      txs,
      rangeStart: DateTime(2026, 12, 1),
      rangeEnd: DateTime(2026, 12, 31),
      today: DateTime(2026, 12, 15),
    );
    expect(weeks.length, 1);
    expect(weeks.first.label, '12月1日 - 12月6日');
    expect(weeks.first.expenseTotal, Decimal.parse('50'));
    expect(weeks.first.incomeTotal, Decimal.zero);

    final months = groupExpenseTransactionsByMonthWeekDay(
      txs,
      rangeStart: DateTime(2026, 1, 1),
      rangeEnd: DateTime(2026, 12, 31),
      today: DateTime(2026, 12, 15),
    );
    expect(months.map((m) => m.monthKey).toList(), ['2026-12', '2026-11']);
    expect(months.first.expenseTotal, Decimal.parse('50'));
    expect(months.last.expenseTotal, Decimal.parse('100'));
  });

  testWidgets('HomeTopMoversCard trailing action and dock reset vs history pop', (tester) async {
    var seeAllTapped = false;
    final theme = OpticalThemeData.darkDefault();
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: OpticalTheme(
            data: theme,
            child: Scaffold(
              body: Column(
                children: [
                  HomeTopMoversCard(
                    items: [
                      TopMoverItem(
                        assetId: 'a1', symbol: '600519', name: '贵州茅台',
                        assetClass: 'CN_STOCK', latestPrice: Decimal.fromInt(1500),
                        todayPnlBase: Decimal.fromInt(200),
                        livePnlBase: Decimal.fromInt(200),
                      ),
                    ],
                    baseCurrency: 'CNY',
                    privacyMode: false,
                    onSeeAll: () => seeAllTapped = true,
                    onTapMover: (_) {},
                  ),
                  Consumer(
                    builder: (_, ref, _) => Row(
                      children: [
                        TextButton(
                          key: const Key('jump_ledger'),
                          onPressed: () => navigateInShell(ref, branchIndex: 1, ledgerPrimaryTab: 1, ledgerInvestSubTab: 2),
                          child: const Text('跳币种'),
                        ),
                        TextButton(
                          key: const Key('pop_back'),
                          onPressed: () => popShellNavHistory(ref),
                          child: const Text('返回'),
                        ),
                        TextButton(
                          key: const Key('dock_overview'),
                          onPressed: () => selectDockBranch(ref, 0),
                          child: const Text('底栏总览'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('全部持仓'));
    expect(seeAllTapped, isTrue);

    // 模拟在总览→收支页点击跳至账本→投资→虚拟货币，返回后应恢复收支页。
    container.read(overviewSubTabProvider.notifier).state = 3;
    await tester.tap(find.byKey(const Key('jump_ledger')));
    expect(container.read(ledgerPrimaryTabProvider), 1);
    expect(container.read(ledgerInvestSubTabProvider), 2);
    await tester.tap(find.byKey(const Key('pop_back')));
    expect(container.read(shellCurrentBranchProvider), 0);
    expect(container.read(overviewSubTabProvider), 3);

    // 点击底栏「总览」必须清空历史并回到首页(0)。
    await tester.tap(find.byKey(const Key('jump_ledger')));
    await tester.tap(find.byKey(const Key('dock_overview')));
    expect(container.read(overviewSubTabProvider), 0);
    expect(container.read(shellNavHistoryProvider), isEmpty);
  });

  testWidgets('HoldingCompactList col 4 shows qty/avg, footer totals, closed section, rounds card, and zero-expense hide', (tester) async {
    final theme = OpticalThemeData.darkDefault();
    final activeStock = _mkPos(
      id: '600666', assetClass: 'CN_STOCK', name: '奥瑞德',
      mv: '3978', cost: '6584', qty: '1700', avgCost: '3.873',
      unr: '-2606', realized: '200', roundCount: 2,
    );
    final closedStock = _mkPos(
      id: '600519', assetClass: 'CN_STOCK', name: '贵州茅台',
      mv: '0', cost: '0', qty: '0', avgCost: '0',
      realized: '500', div: '50', isClosed: true, roundCount: 1, closedAt: '2026-12-20',
    );
    final futPos = FuturesPositionItem(
      id: 'fp1', connectionId: 'c1', connectionLabel: '币安', marketType: 'UM',
      symbol: 'BTCUSDT', positionSide: 'LONG', positionAmt: Decimal.parse('0.1'),
      entryPrice: Decimal.fromInt(90000), markPrice: Decimal.fromInt(95000),
      leverage: 5, marginType: 'cross', notionalUsd: Decimal.fromInt(9500),
      unrealizedPnlUsd: Decimal.fromInt(500), unrealizedPnlBase: Decimal.fromInt(3600),
      initialMarginUsd: Decimal.fromInt(1900), maintMarginUsd: Decimal.fromInt(50),
      openOrderInitialMarginUsd: Decimal.zero, bidNotionalUsd: Decimal.zero,
      askNotionalUsd: Decimal.zero, marginAsset: 'USDT',
    );
    final detail = PositionDetailData(
      position: activeStock,
      metrics: PositionDetailMetrics(
        portfolioWeightPct: Decimal.fromInt(100),
        totalAssetWeightPct: Decimal.fromInt(100),
        totalReturnBase: Decimal.parse('-2406'),
        holdingDays: 5, winDays: 2, lossDays: 3, flatDays: 0,
        cumulativeDailyPnl: Decimal.parse('-2406'),
        roundCount: 2,
      ),
      priceSeries: const [],
      dailyPnlSeries: const [],
      transactions: [
        InvestmentTxItem(
          id: 'tx1', accountId: 'a1', accountName: '券商', assetId: 'as_600666',
          assetClass: 'CN_STOCK', symbol: '600666', assetName: '奥瑞德',
          eventType: 'BUY', quantityDelta: Decimal.fromInt(100), unitPrice: Decimal.fromInt(3),
          fee: Decimal.zero, currency: 'CNY', fxRateUsed: Decimal.one, occurredAt: DateTime(2026, 1, 1),
        ),
        InvestmentTxItem(
          id: 'tx2', accountId: 'a1', accountName: '券商', assetId: 'as_600666',
          assetClass: 'CN_STOCK', symbol: '600666', assetName: '奥瑞德',
          eventType: 'BUY', quantityDelta: Decimal.fromInt(1700), unitPrice: Decimal.parse('3.873'),
          fee: Decimal.zero, currency: 'CNY', fxRateUsed: Decimal.one, occurredAt: DateTime(2026, 12, 24),
        ),
      ],
      rounds: [
        PositionRoundItem(
          roundNo: 2, status: 'open', startedAt: '2026-12-24', holdingDays: 5,
          buyCostBase: Decimal.parse('6584'), realizedPnlBase: Decimal.zero,
          dividendBase: Decimal.zero, unrealizedPnlBase: Decimal.parse('-2606'),
          totalPnlBase: Decimal.parse('-2606'), txCount: 1, txIds: const ['tx2'],
        ),
        PositionRoundItem(
          roundNo: 1, status: 'closed', startedAt: '2026-01-01', endedAt: '2026-02-01', holdingDays: 32,
          buyCostBase: Decimal.parse('300'), realizedPnlBase: Decimal.parse('200'),
          dividendBase: Decimal.zero, unrealizedPnlBase: Decimal.zero,
          totalPnlBase: Decimal.parse('200'), txCount: 1, txIds: const ['tx1'],
        ),
      ],
    );
    final weekIncomeOnly = LedgerWeekGroup(
      weekKey: '2026-12-21', weekStart: DateTime(2026, 12, 21), weekEnd: DateTime(2026, 12, 27),
      label: '12月21日 - 12月27日', expenseTotal: Decimal.zero, incomeTotal: Decimal.parse('88.00'),
      count: 1, days: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: theme,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  HoldingCompactList(items: [activeStock], privacyMode: false),
                  HoldingCategoryFooterCard(
                    title: '股票合计',
                    activeItems: [activeStock],
                    closedItems: [closedStock],
                    baseCurrency: 'CNY',
                    privacyMode: false,
                  ),
                  ClosedPositionsSection(items: [closedStock], baseCurrency: 'CNY', privacyMode: false),
                  FuturesPositionsFooterCard(positions: [futPos], privacyMode: false),
                  PositionRoundsTxCard(detail: detail, privacyMode: false, onEditTx: (_) {}, onDeleteTx: (_) {}),
                  LedgerWeekGroupCard(
                    week: weekIncomeOnly, collapsed: true, privacyMode: false,
                    baseCurrency: 'CNY', accountNames: const {}, categories: const [],
                    onToggleCollapse: () {}, onTapTransaction: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1,700股'), findsOneWidget);
    // _mkPos 默认 latestPrice == avgCost，故列表第 1 列现价与第 4 列均价各渲染一次 3.873。
    expect(find.text('3.873'), findsNWidgets(2));
    expect(find.text('第2轮'), findsOneWidget);
    expect(find.text('股票合计'), findsOneWidget);
    expect(find.text('累计（含清仓）'), findsOneWidget);
    expect(find.text('已清仓 (1)'), findsOneWidget);
    expect(find.text('合约仓位合计'), findsOneWidget);
    expect(find.text('第 2 轮'), findsOneWidget);
    expect(find.text('第 1 轮'), findsOneWidget);
    // 支出为 0 时不得展示 `支 ¥0.00`
    expect(find.textContaining('支 ¥0.00'), findsNothing);
    expect(find.textContaining('收 +¥88.00'), findsOneWidget);
  });

  testWidgets('Overlay OpticalSurfaceCard keeps TextField mounted and focused across IME open/close', (tester) async {
    final theme = OpticalThemeData.darkDefault();
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    Widget buildWithInset(double inset) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(390, 844), viewInsets: EdgeInsets.only(bottom: inset)),
            child: OpticalTheme(
              data: theme,
              isOverlay: true,
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: OpticalSurfaceCard(
                  key: const ValueKey('ime_overlay'),
                  child: TextField(focusNode: focusNode),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildWithInset(0));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final initialState = tester.state(find.byType(EditableText));
    expect(focusNode.hasFocus, isTrue);
    expect(
      find.descendant(of: find.byKey(const ValueKey('ime_overlay')), matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );

    // 软键盘抬起：暂停 BackdropFilter，但 EditableText 实例与焦点绝不可卸载重建。
    await tester.pumpWidget(buildWithInset(300));
    await tester.pump();
    expect(
      find.descendant(of: find.byKey(const ValueKey('ime_overlay')), matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    expect(focusNode.hasFocus, isTrue);
    expect(identical(tester.state(find.byType(EditableText)), initialState), isTrue);

    // 软键盘收起：恢复 BackdropFilter，EditableText 实例依旧同一引用。
    await tester.pumpWidget(buildWithInset(0));
    await tester.pump();
    expect(
      find.descendant(of: find.byKey(const ValueKey('ime_overlay')), matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
    expect(identical(tester.state(find.byType(EditableText)), initialState), isTrue);
  });

  testWidgets('HoldingCompactList renders fund items in 3 rows with clear gap between 今日 and 持有 on 360dp', (tester) async {
    final theme = OpticalThemeData.darkDefault();
    final fund = _mkPos(
      id: '270042',
      assetClass: 'CN_QDII',
      name: '广发纳斯达克100ETF联接(QDII)C',
      mv: '41200',
      cost: '38000',
      qty: '5210.45',
      avgCost: '7.293',
      unr: '3200',
    );

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: theme,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: HoldingCompactList(items: [fund], privacyMode: false),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final nameRect = tester.getRect(find.text('广发纳斯达克100ETF联接(QDII)C'));
    final badgeRect = tester.getRect(find.text('基金·QDII'));
    final codeRect = tester.getRect(find.text('270042'));
    final mvRect = tester.getRect(find.text('41,200'));
    final todayHdrRect = tester.getRect(find.text('今日'));
    final holdHdrRect = tester.getRect(find.text('持有'));

    // 三行垂直顺序：名称 -> 徽标与代码 -> 5 列指标
    expect(nameRect.bottom <= badgeRect.top + 1, isTrue);
    expect(badgeRect.bottom <= mvRect.top + 1, isTrue);
    expect((badgeRect.center.dy - codeRect.center.dy).abs() < 4, isTrue);
    // 表头「今日」与「持有」之间保持清晰安全留白
    expect(holdHdrRect.left - todayHdrRect.right >= 4, isTrue);
  });
}
