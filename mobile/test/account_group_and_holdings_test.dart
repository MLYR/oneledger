import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/accounts/account_models.dart';
import 'package:oneledger_mobile/features/accounts/widgets/account_detail_hero.dart';
import 'package:oneledger_mobile/features/accounts/widgets/account_group_card.dart';
import 'package:oneledger_mobile/features/accounts/widgets/account_holdings_card.dart';
import 'package:oneledger_mobile/features/accounts/widgets/account_tx_list_card.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

AccountSummaryItem _makeAccount({
  required String id,
  required String name,
  required String accountType,
  required String group,
  String currency = 'CNY',
  String currentBalance = '0.00',
  String cashBalanceBase = '0.00',
  String investMarketValueBase = '0.00',
  String totalAssetBase = '0.00',
  int positionCount = 0,
  bool hasEstimated = false,
  bool isArchived = false,
}) {
  return AccountSummaryItem(
    id: id,
    name: name,
    accountType: accountType,
    group: group,
    currency: currency,
    initialBalance: Decimal.zero,
    currentBalance: Decimal.parse(currentBalance),
    isArchived: isArchived,
    sortOrder: 0,
    fxRateToBase: Decimal.one,
    cashBalanceBase: Decimal.parse(cashBalanceBase),
    investMarketValueBase: Decimal.parse(investMarketValueBase),
    totalAssetBase: Decimal.parse(totalAssetBase),
    todayPnlBase: Decimal.zero,
    unrealizedPnlBase: Decimal.zero,
    positionCount: positionCount,
    hasEstimated: hasEstimated,
    monthExpenseBase: Decimal.zero,
    monthIncomeBase: Decimal.zero,
    monthTxCount: 0,
  );
}

PositionItem _makePosition({
  required String id,
  required String accountId,
  required String accountName,
  required String name,
  required String symbol,
  required String assetClass,
  required String marketValueBase,
  String unrealizedPnlBase = '0.00',
  String? unrealizedPnlPct,
  bool isEstimated = false,
}) {
  return PositionItem(
    positionId: id,
    accountId: accountId,
    accountName: accountName,
    assetId: 'asset_$id',
    assetClass: assetClass,
    symbol: symbol,
    name: name,
    currency: 'CNY',
    quantity: Decimal.fromInt(1000),
    avgCost: Decimal.parse('1.50'),
    avgCostFx: Decimal.one,
    realizedPnl: Decimal.zero,
    dividendTotal: Decimal.zero,
    latestPrice: Decimal.parse('1.60'),
    isEstimated: isEstimated,
    baseCurrency: 'CNY',
    currentFxRate: Decimal.one,
    costBasisBase: Decimal.parse('1500.00'),
    marketValueNative: Decimal.parse(marketValueBase),
    marketValueBase: Decimal.parse(marketValueBase),
    unrealizedPnlBase: Decimal.parse(unrealizedPnlBase),
    unrealizedPnlPct:
        unrealizedPnlPct != null ? Decimal.parse(unrealizedPnlPct) : null,
    assetPnlBase: Decimal.parse(unrealizedPnlBase),
    fxPnlBase: Decimal.zero,
    todayPnlBase: Decimal.zero,
    realizedPnlBase: Decimal.zero,
    dividendTotalBase: Decimal.zero,
    weightPct: Decimal.parse('100.00'),
  );
}

Widget _scaledHost(Widget child, {required OpticalThemeData theme}) {
  return MaterialApp(
    home: MediaQuery(
      data: const MediaQueryData(
        size: Size(360, 800),
        textScaler: TextScaler.linear(1.3),
      ),
      child: OpticalTheme(
        data: theme,
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  test('computeAccountGroupTotals and showsHoldingsView handle active, archived, and alipay funds', () {
    final alipay = _makeAccount(
      id: 'alipay',
      name: '支付宝',
      accountType: 'alipay',
      group: 'cash',
      currentBalance: '4.83',
      cashBalanceBase: '4.83',
      investMarketValueBase: '45123.45',
      totalAssetBase: '45128.28',
      positionCount: 7,
      hasEstimated: true,
    );
    final wallet = _makeAccount(
      id: 'cash_1',
      name: '现金钱包',
      accountType: 'cash',
      group: 'cash',
      currentBalance: '1000.00',
      cashBalanceBase: '1000.00',
      totalAssetBase: '1000.00',
    );
    final archived = _makeAccount(
      id: 'old',
      name: '停用银行卡',
      accountType: 'bank',
      group: 'cash',
      currentBalance: '9999.00',
      cashBalanceBase: '9999.00',
      totalAssetBase: '9999.00',
      isArchived: true,
    );

    expect(alipay.isInvestment, isFalse);
    expect(alipay.hasActiveHoldings, isTrue);
    expect(alipay.showsHoldingsView, isTrue);
    expect(wallet.showsHoldingsView, isFalse);

    // 混合组仅汇总活跃账户（忽略已归档 9999.00）。
    final mixed = computeAccountGroupTotals([alipay, wallet, archived]);
    expect(mixed.cashBase, Decimal.parse('1004.83'));
    expect(mixed.investBase, Decimal.parse('45123.45'));
    expect(mixed.totalAssetBase, Decimal.parse('46128.28'));

    // 全归档组汇总组内全部账户。
    final archivedOnly = computeAccountGroupTotals([archived]);
    expect(archivedOnly.totalAssetBase, Decimal.parse('9999.00'));

    // 负债组取负向资金余额。
    final card = _makeAccount(
      id: 'cc',
      name: '招商信用卡',
      accountType: 'credit_card',
      group: 'liability',
      currentBalance: '-2928.97',
      cashBalanceBase: '-2928.97',
      totalAssetBase: '-2928.97',
    );
    final liab = computeAccountGroupTotals([card]);
    expect(liab.totalAssetBase, Decimal.parse('-2928.97'));
  });

  test('resolveAccountInvestSubTab chooses dominant holding category and futures fallback', () {
    final alipay = _makeAccount(
      id: 'alipay',
      name: '支付宝',
      accountType: 'alipay',
      group: 'cash',
      positionCount: 2,
      investMarketValueBase: '20000.00',
    );
    final broker = _makeAccount(
      id: 'broker',
      name: '富途证券',
      accountType: 'brokerage_cash',
      group: 'investment',
      positionCount: 1,
      investMarketValueBase: '30000.00',
    );
    final exchangeFuturesOnly = _makeAccount(
      id: 'binance',
      name: '币安主账户',
      accountType: 'exchange_cash',
      group: 'investment',
      investMarketValueBase: '5000.00',
    );
    final positions = [
      _makePosition(
        id: 'p1',
        accountId: 'alipay',
        accountName: '支付宝',
        name: '纳指QDII',
        symbol: '012922',
        assetClass: 'CN_QDII',
        marketValueBase: '12000.00',
      ),
      _makePosition(
        id: 'p2',
        accountId: 'alipay',
        accountName: '支付宝',
        name: '沪深300联接',
        symbol: '014002',
        assetClass: 'CN_FUND',
        marketValueBase: '8000.00',
      ),
      _makePosition(
        id: 'p3',
        accountId: 'broker',
        accountName: '富途证券',
        name: '苹果',
        symbol: 'AAPL',
        assetClass: 'US_STOCK',
        marketValueBase: '30000.00',
      ),
    ];

    expect(resolveAccountInvestSubTab(alipay, positions), 1);
    expect(resolveAccountInvestSubTab(broker, positions), 0);
    expect(resolveAccountInvestSubTab(exchangeFuturesOnly, positions), 3);
  });

  testWidgets('AccountGroupCard shows group totals, alipay fund breakdown, neutral debt, and zero overflow at 360dp x 1.3x', (tester) async {
    final theme = OpticalThemeData.lightDefault();
    final alipay = _makeAccount(
      id: 'alipay',
      name: '支付宝',
      accountType: 'alipay',
      group: 'cash',
      currentBalance: '4.83',
      cashBalanceBase: '4.83',
      investMarketValueBase: '45123.45',
      totalAssetBase: '45128.28',
      positionCount: 7,
      hasEstimated: true,
    );
    final wallet = _makeAccount(
      id: 'cash_1',
      name: '现金钱包',
      accountType: 'cash',
      group: 'cash',
      currentBalance: '1000.00',
      cashBalanceBase: '1000.00',
      totalAssetBase: '1000.00',
    );
    final broker = _makeAccount(
      id: 'broker',
      name: '华泰证券',
      accountType: 'brokerage_cash',
      group: 'investment',
      currentBalance: '2000.00',
      cashBalanceBase: '2000.00',
      investMarketValueBase: '10000.00',
      totalAssetBase: '12000.00',
      positionCount: 3,
    );
    final card = _makeAccount(
      id: 'cc',
      name: '招行信用卡',
      accountType: 'credit_card',
      group: 'liability',
      currentBalance: '-2928.97',
      cashBalanceBase: '-2928.97',
      totalAssetBase: '-2928.97',
    );

    Widget buildGroups({required bool privacy}) {
      return _scaledHost(
        Column(
          children: [
            AccountGroupCard(
              title: '日常资金',
              groupKind: 'cash',
              items: [alipay, wallet],
              baseCurrency: 'CNY',
              privacyMode: privacy,
              onTapAccount: (_) {},
              onQuickEntry: (_) {},
              onTransferOrRepay: (_) {},
              onViewPositions: (_) {},
              onCalibrate: (_) {},
            ),
            const SizedBox(height: 10),
            AccountGroupCard(
              title: '投资账户',
              groupKind: 'investment',
              items: [broker],
              baseCurrency: 'CNY',
              privacyMode: privacy,
              onTapAccount: (_) {},
              onQuickEntry: (_) {},
              onTransferOrRepay: (_) {},
              onViewPositions: (_) {},
              onCalibrate: (_) {},
            ),
            const SizedBox(height: 10),
            AccountGroupCard(
              title: '信用卡负债',
              groupKind: 'liability',
              items: [card],
              baseCurrency: 'CNY',
              privacyMode: privacy,
              onTapAccount: (_) {},
              onQuickEntry: (_) {},
              onTransferOrRepay: (_) {},
              onViewPositions: (_) {},
              onCalibrate: (_) {},
            ),
          ],
        ),
        theme: theme,
      );
    }

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildGroups(privacy: false));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // 日常资金总计与资金/持仓拆解（含支付宝基金）
    expect(find.text('¥46,128.28'), findsOneWidget);
    expect(find.text('资金 ¥1,004.83 · 持仓 ¥45,123.45'), findsOneWidget);
    expect(find.text('¥45,128.28'), findsOneWidget);
    expect(find.text('7项持仓'), findsOneWidget);
    expect(find.text('估'), findsOneWidget);
    expect(find.text('资金 ¥4.83 · 持仓 ¥45,123.45'), findsOneWidget);
    expect(find.text('看持仓'), findsNWidgets(2));
    // 投资账户总计
    expect(find.text('¥12,000.00'), findsNWidgets(2));
    // 信用卡负债中性负号金额（非涨跌色）
    final debtTexts = tester.widgetList<Text>(find.text('−¥2,928.97'));
    expect(debtTexts.length, 2);
    for (final widget in debtTexts) {
      expect(widget.style?.color, theme.text);
    }

    // 隐私模式不泄露负号与真实数字
    await tester.pumpWidget(buildGroups(privacy: true));
    await tester.pumpAndSettle();
    expect(find.text('−¥2,928.97'), findsNothing);
    expect(find.text('−¥****'), findsNothing);
    expect(find.text('¥****'), findsWidgets);
  });

  testWidgets('AccountDetailHeroCard, compact AccountHoldingsCard, and clickable AccountTxListCard work cleanly', (tester) async {
    final theme = OpticalThemeData.lightDefault();
    final alipay = _makeAccount(
      id: 'alipay',
      name: '支付宝',
      accountType: 'alipay',
      group: 'cash',
      currentBalance: '4.83',
      cashBalanceBase: '4.83',
      investMarketValueBase: '45123.45',
      totalAssetBase: '45128.28',
      positionCount: 7,
      hasEstimated: true,
    );
    var jumpTapped = false;
    AccountTxSummary? tappedTx;
    final sampleTx = AccountTxSummary(
      id: 'tx_1',
      txType: 'expense',
      accountId: 'alipay',
      amount: Decimal.parse('38.50'),
      currency: 'CNY',
      occurredAt: DateTime(2026, 12, 29, 10, 30),
      note: '午餐',
      source: 'manual',
      signedDelta: Decimal.parse('-38.50'),
    );

    Widget buildDetail({required bool privacy}) {
      return _scaledHost(
        Column(
          children: [
            AccountDetailHeroCard(
              account: alipay,
              baseCurrency: 'CNY',
              inflow: Decimal.parse('1000.00'),
              outflow: Decimal.parse('500.00'),
              privacyMode: privacy,
              onQuickEntry: () {},
              onTransferOrRepay: () {},
              onViewPositions: () {},
              onReconcile: () {},
            ),
            const SizedBox(height: 12),
            AccountHoldingsCard(
              account: alipay,
              baseCurrency: 'CNY',
              privacyMode: privacy,
              onViewAllPositions: () => jumpTapped = true,
            ),
            const SizedBox(height: 12),
            AccountTxListCard(
              displayedTxs: [sampleTx],
              txAsync: AsyncValue.data(
                AccountTxPage(
                  items: [sampleTx],
                  total: 1,
                  baseCurrency: 'CNY',
                ),
              ),
              hasCache: true,
              privacyMode: privacy,
              selectedDate: null,
              onlySelectedDay: false,
              onToggleOnlySelectedDay: () {},
              onTapTx: (tx) => tappedTx = tx,
            ),
          ],
        ),
        theme: theme,
      );
    }

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildDetail(privacy: false));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('账户总资产 (CNY)'), findsOneWidget);
    expect(find.text('可用资金 ¥4.83 · 持仓市值 ¥45,123.45 (7项)'), findsOneWidget);
    // 精简持仓摘要不展开明细行，点击整体跳转投资页
    expect(find.text('名下有 7 个持仓'), findsOneWidget);
    expect(find.text('去投资页'), findsOneWidget);
    await tester.tap(find.text('名下有 7 个持仓'));
    expect(jumpTapped, isTrue);

    // 账户流水支持点击查看详情
    await tester.tap(find.text('午餐'));
    expect(tappedTx?.id, 'tx_1');

    await tester.pumpWidget(buildDetail(privacy: true));
    await tester.pumpAndSettle();
    expect(find.text('¥45,128.28'), findsNothing);
    expect(find.text('¥****'), findsWidgets);
  });
}
