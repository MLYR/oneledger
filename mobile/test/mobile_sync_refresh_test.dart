// 移动端跨端数据自动同步与记账页下拉刷新回归测试（BUG-33）。
import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/core/database/app_database.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_bridge.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_controller.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_models.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/features/investments/investment_providers.dart';
import 'package:oneledger_mobile/features/investments/widgets/holding_category_footer.dart';
import 'package:oneledger_mobile/features/investments/widgets/holding_compact_list.dart';
import 'package:oneledger_mobile/features/ledger/ledger_providers.dart';
import 'package:oneledger_mobile/features/overview/overview_providers.dart';
import 'package:oneledger_mobile/features/shell/app_shell.dart';
import 'package:oneledger_mobile/features/shell/shell_tabs.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

class _FakeSyncAdapter implements HttpClientAdapter {
  int categoryCalls = 0;
  int accountCalls = 0;
  int positionsCalls = 0;
  int trendsCalls = 0;
  int investStatsCalls = 0;
  bool includeLifeService = false;

  ResponseBody _json(Object body) => ResponseBody.fromString(
        jsonEncode(body),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    if (path.endsWith('/categories')) {
      categoryCalls += 1;
      return _json([
        {
          'id': 'cat_food',
          'parent_id': null,
          'name': '餐饮美食',
          'flow_type': 'expense',
          'icon': 'fork-spoon',
          'sort_order': 0,
          'tx_count': 2,
          'children': [],
        },
        if (includeLifeService)
          {
            'id': 'cat_life',
            'parent_id': null,
            'name': '生活服务',
            'flow_type': 'expense',
            'icon': 'haircut',
            'sort_order': 30,
            'tx_count': 0,
            'children': [],
          },
      ]);
    }
    if (path.endsWith('/accounts')) {
      accountCalls += 1;
      return _json([
        {
          'id': 'acc_1',
          'name': '微信零钱',
          'account_type': 'wechat',
          'currency': 'CNY',
          'initial_balance': '100.00',
          'current_balance': '100.00',
          'is_archived': false,
          'created_at': '2026-01-01T00:00:00Z',
        },
      ]);
    }
    if (path.endsWith('/transactions')) {
      return _json({
        'items': [],
        'total': 0,
        'page': 1,
        'page_size': 200,
        'base_currency': 'CNY',
        'filtered_expense_base': '0.00',
        'filtered_income_base': '0.00',
        'filtered_net_base': '0.00',
      });
    }
    if (path.endsWith('/positions')) {
      positionsCalls += 1;
      return _json({
        'summary': {
          'base_currency': 'CNY',
          'total_market_value': '0.00',
          'total_cost_basis': '0.00',
          'total_unrealized_pnl': '0.00',
          'total_asset_pnl': '0.00',
          'total_fx_pnl': '0.00',
          'total_today_pnl': '0.00',
          'total_realized_pnl': '0.00',
          'total_dividend': '0.00',
          'futures_equity_base': '0.00',
          'futures_unrealized_pnl_base': '0.00',
          'futures_today_pnl_base': '0.00',
          'futures_position_count': 0,
        },
        'items': [],
        'fetched_at': '2026-12-30T15:00:00Z',
      });
    }
    if (path.endsWith('/futures/overview')) {
      return _json({
        'connected': false,
        'mode': 'none',
        'base_currency': 'CNY',
        'total_equity_usd': '0.00',
        'total_equity_base': '0.00',
        'total_unrealized_pnl_usd': '0.00',
        'total_unrealized_pnl_base': '0.00',
        'today_pnl_usd': '0.00',
        'today_pnl_base': '0.00',
        'positions': [],
      });
    }
    if (path.endsWith('/dashboard/today')) {
      return _json({
        'base_currency': 'CNY',
        'net_worth': '100.00',
        'total_assets': '100.00',
        'total_liabilities': '0.00',
        'cash_total': '100.00',
        'invest_total': '0.00',
        'today_expense': '0.00',
        'today_income': '0.00',
        'today_pnl': '0.00',
        'allocation': [],
        'top_movers': [],
        'today_expenses': [],
        'recent_points': [],
      });
    }
    if (path.endsWith('/dashboard/trends')) {
      trendsCalls += 1;
      return _json({'base_currency': 'CNY', 'points': []});
    }
    if (path.endsWith('/dashboard/investment-stats')) {
      investStatsCalls += 1;
      return _json({'base_currency': 'CNY', 'points': []});
    }
    if (path.endsWith('/accounts/summary')) {
      return _json({
        'base_currency': 'CNY',
        'total_assets': '100.00',
        'total_cash': '100.00',
        'total_invest': '0.00',
        'total_liabilities': '0.00',
        'net_worth': '100.00',
        'items': [],
      });
    }
    return _json({});
  }

  @override
  void close({bool force = false}) {}
}

class _NoopAutoBridge extends AutoBookkeepingBridge {
  @override
  bool get isSupported => false;
  @override
  Stream<Map<Object?, Object?>> get rawEvents => const Stream.empty();
  @override
  Future<AutoPermissionsState> getPermissions() async =>
      const AutoPermissionsState(
        supported: false,
        accessibilityEnabled: false,
        notificationListenerEnabled: false,
        overlayEnabled: false,
      );
  @override
  Future<AutoConfigState> getAutoConfig() async => const AutoConfigState();
  @override
  Future<List<Map<Object?, Object?>>> drainConfirmedQueue() async => const [];
  @override
  Future<List<Map<Object?, Object?>>> getPendingEvents() async => const [];
  @override
  Future<void> clearPendingEvents() async {}
  @override
  Future<void> syncSnapshot(Map<String, dynamic> snapshot) async {}
  @override
  Future<void> syncOverlayTheme(Map<String, dynamic> theme) async {}
  @override
  Future<List<AutoDiagnosticEntry>> getDiagnostics() async => const [];
}

Future<void> _pumpFrames(WidgetTester tester, {int count = 6}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  testWidgets('LedgerInvestTab 下拉刷新同步最新分类与账户，且 refreshCatalogProviders 保鲜目录', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _FakeSyncAdapter();
    final theme = const ThemeSettings().resolve(Brightness.light);
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'tok', refreshToken: 'rt'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: adapter,
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        apiDioProvider.overrideWithValue(dio),
        pendingOutboxCountProvider.overrideWith((_) => Stream.value(0)),
        autoBookkeepingBridgeProvider.overrideWithValue(_NoopAutoBridge()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: OpticalTheme(
            data: theme,
            child: prism.Theme(
              data: theme.prismTheme,
              child: const Scaffold(body: LedgerInvestTab()),
            ),
          ),
        ),
      ),
    );
    await _pumpFrames(tester);
    expect(container.read(categoriesTreeProvider).valueOrNull?.map((c) => c.name), ['餐饮美食']);

    // 模拟 Web 端新增一级分类「生活服务」后在手机记账页下拉刷新。
    adapter.includeLifeService = true;
    await tester.fling(find.byType(ListView).first, const Offset(0, 320), 1000);
    await _pumpFrames(tester, count: 14);
    expect(
      container.read(categoriesTreeProvider).valueOrNull?.map((c) => c.name).contains('生活服务'),
      isTrue,
    );
  });

  testWidgets('AppShell 切回前台自动同步分类且 5 秒内防抖不重复请求', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _FakeSyncAdapter();
    final theme = const ThemeSettings().resolve(Brightness.light);
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'tok', refreshToken: 'rt'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: adapter,
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        apiDioProvider.overrideWithValue(dio),
        pendingOutboxCountProvider.overrideWith((_) => Stream.value(0)),
        autoBookkeepingBridgeProvider.overrideWithValue(_NoopAutoBridge()),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/book',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => AppShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/book', builder: (_, _) => const LedgerInvestTab()),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: OpticalTheme(
          data: theme,
          child: prism.Theme(
            data: theme.prismTheme,
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      ),
    );
    await _pumpFrames(tester);
    final posSub = container.listen(positionsProvider, (_, _) {});
    addTearDown(posSub.close);
    await _pumpFrames(tester);
    final callsAfterBoot = adapter.categoryCalls;
    final posCallsAfterBoot = adapter.positionsCalls;

    // 模拟切回前台：立即重新拉取最新分类树与投资持仓。
    adapter.includeLifeService = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester, count: 10);
    final callsAfterFirstResume = adapter.categoryCalls;
    final posCallsAfterFirstResume = adapter.positionsCalls;
    expect(callsAfterFirstResume > callsAfterBoot, isTrue);
    expect(posCallsAfterFirstResume > posCallsAfterBoot, isTrue);
    expect(
      container.read(categoriesTreeProvider).valueOrNull?.map((c) => c.name).contains('生活服务'),
      isTrue,
    );

    // 5 秒内再次 resumed 应被防抖与自动记账目录 60s 冷却同时拦截，零重复请求。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester, count: 6);
    expect(adapter.categoryCalls, callsAfterFirstResume);
    expect(adapter.positionsCalls, posCallsAfterFirstResume);
  });

  testWidgets('LedgerRepository 并发同 key 请求单飞合并且 activeOnly 前台刷新跳过隐藏统计页', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _FakeSyncAdapter();
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'tok', refreshToken: 'rt'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: adapter,
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        apiDioProvider.overrideWithValue(dio),
      ],
    );
    addTearDown(container.dispose);

    final repo = container.read(ledgerRepositoryProvider);
    // testWidgets 运行于 FakeAsync，直接 await Drift 真实异步写缓存需包入 runAsync。
    await tester.runAsync(
      () => Future.wait([
        repo.fetchAccounts(),
        repo.fetchAccounts(),
        repo.fetchAccounts(),
      ]),
    );
    expect(adapter.accountCalls, 1);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              return TextButton(
                onPressed: () => refreshOverviewAll(ref, activeOnly: true, includeCatalog: false),
                child: const Text('run'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('run'));
    await _pumpFrames(tester, count: 8);
    expect(adapter.trendsCalls, 0);
    expect(adapter.investStatsCalls, 0);
  });

  testWidgets('LedgerInvestTab 切入投资 Tab 时自动刷新持仓，且已结算文案动态切换', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _FakeSyncAdapter();
    final theme = const ThemeSettings().resolve(Brightness.light);
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'tok', refreshToken: 'rt'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: adapter,
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        apiDioProvider.overrideWithValue(dio),
        pendingOutboxCountProvider.overrideWith((_) => Stream.value(0)),
        autoBookkeepingBridgeProvider.overrideWithValue(_NoopAutoBridge()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: OpticalTheme(
            data: theme,
            child: prism.Theme(
              data: theme.prismTheme,
              child: const Scaffold(body: LedgerInvestTab()),
            ),
          ),
        ),
      ),
    );
    await _pumpFrames(tester);
    final posSub = container.listen(positionsProvider, (_, _) {});
    addTearDown(posSub.close);
    await _pumpFrames(tester);
    final beforeTap = adapter.positionsCalls;

    await tester.tap(find.text('投资'));
    await _pumpFrames(tester, count: 10);
    expect(adapter.positionsCalls > beforeTap, isTrue);

    // 验证纯函数与组件文案：工作日当日已结算 QDII 显示「已结 / 今日已结 / 待开盘」，周末与历史日仍按各自口径显示。
    final wed = DateTime(2026, 12, 30, 21, 15);
    final sat = DateTime(2026, 12, 26, 12, 0);
    final nowLocal = DateTime.now().toLocal();
    final todayYmd =
        '${nowLocal.year.toString().padLeft(4, '0')}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')}';

    final qdiiToday = PositionItem(
      positionId: 'pos_1',
      accountId: 'acc_1',
      accountName: '支付宝',
      assetId: 'asset_1',
      assetClass: 'CN_QDII',
      symbol: '021842',
      name: '国富全球科技互联混合(QDII)人民币C',
      currency: 'CNY',
      quantity: Decimal.parse('303.43'),
      avgCost: Decimal.parse('5.960'),
      avgCostFx: Decimal.one,
      realizedPnl: Decimal.zero,
      dividendTotal: Decimal.zero,
      latestPrice: Decimal.parse('5.550'),
      baseCurrency: 'CNY',
      currentFxRate: Decimal.one,
      costBasisBase: Decimal.parse('1808.44'),
      marketValueNative: Decimal.parse('1684.04'),
      marketValueBase: Decimal.parse('1684.04'),
      unrealizedPnlBase: Decimal.parse('-124.40'),
      assetPnlBase: Decimal.parse('-124.40'),
      fxPnlBase: Decimal.zero,
      todayPnlBase: Decimal.zero,
      realizedPnlBase: Decimal.zero,
      dividendTotalBase: Decimal.zero,
      yesterdayPnlBase: Decimal.parse('-17.30'),
      yesterdayChangePct: Decimal.parse('-1.02'),
      settledDate: '2026-12-30',
      liveStatus: 'closed',
      weightPct: Decimal.fromInt(100),
    );

    expect(settledMetricLabel('2026-12-30', short: true, now: wed), '已结');
    expect(settledMetricLabel('2026-12-30', footer: true, now: wed), '今日已结');
    expect(settledMetricLabel('2026-12-30', now: wed), '今日已结');
    expect(
      closedNoLiveLabel(item: qdiiToday, latestSettledDate: '2026-12-30', now: wed),
      '待开盘',
    );
    expect(
      closedNoLiveLabel(item: qdiiToday, latestSettledDate: '2026-12-30', now: sat),
      '休市',
    );
    expect(settledMetricLabel('2026-12-29', short: true, now: wed), '昨日');
    expect(settledMetricLabel('2026-12-29', now: wed), '昨日结算');
    expect(
      closedNoLiveLabel(item: qdiiToday, latestSettledDate: '2026-12-29', now: wed),
      '待开盘',
    );

    // 另测当日已结算持仓组件渲染（使用运行日 todayYmd 确保跨日稳定）
    final qdiiWidget = PositionItem(
      positionId: qdiiToday.positionId,
      accountId: qdiiToday.accountId,
      accountName: qdiiToday.accountName,
      assetId: qdiiToday.assetId,
      assetClass: qdiiToday.assetClass,
      symbol: qdiiToday.symbol,
      name: qdiiToday.name,
      currency: qdiiToday.currency,
      quantity: qdiiToday.quantity,
      avgCost: qdiiToday.avgCost,
      avgCostFx: qdiiToday.avgCostFx,
      realizedPnl: qdiiToday.realizedPnl,
      dividendTotal: qdiiToday.dividendTotal,
      latestPrice: qdiiToday.latestPrice,
      baseCurrency: qdiiToday.baseCurrency,
      currentFxRate: qdiiToday.currentFxRate,
      costBasisBase: qdiiToday.costBasisBase,
      marketValueNative: qdiiToday.marketValueNative,
      marketValueBase: qdiiToday.marketValueBase,
      unrealizedPnlBase: qdiiToday.unrealizedPnlBase,
      assetPnlBase: qdiiToday.assetPnlBase,
      fxPnlBase: qdiiToday.fxPnlBase,
      todayPnlBase: qdiiToday.todayPnlBase,
      realizedPnlBase: qdiiToday.realizedPnlBase,
      dividendTotalBase: qdiiToday.dividendTotalBase,
      yesterdayPnlBase: qdiiToday.yesterdayPnlBase,
      yesterdayChangePct: qdiiToday.yesterdayChangePct,
      settledDate: todayYmd,
      liveStatus: qdiiToday.liveStatus,
      weightPct: qdiiToday.weightPct,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: OpticalTheme(
            data: theme,
            child: prism.Theme(
              data: theme.prismTheme,
              child: Scaffold(
                body: ListView(
                  children: [
                    HoldingCompactList(
                      items: [qdiiWidget],
                      privacyMode: false,
                      latestSettledDate: todayYmd,
                    ),
                    HoldingCategoryFooterCard(
                      title: '基金合计',
                      activeItems: [qdiiWidget],
                      closedItems: const [],
                      baseCurrency: 'CNY',
                      privacyMode: false,
                      latestSettledDate: todayYmd,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _pumpFrames(tester, count: 4);
    expect(find.text('已结'), findsOneWidget);
    expect(find.text('今日已结'), findsOneWidget);
    expect(
      find.text(nowLocal.weekday >= DateTime.saturday ? '休市' : '待开盘'),
      findsOneWidget,
    );
  });
}
