// 移动端跨端数据自动同步与记账页下拉刷新回归测试（BUG-33）。
import 'dart:convert';
import 'dart:typed_data';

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
import 'package:oneledger_mobile/features/ledger/ledger_providers.dart';
import 'package:oneledger_mobile/features/shell/app_shell.dart';
import 'package:oneledger_mobile/features/shell/shell_tabs.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

class _FakeSyncAdapter implements HttpClientAdapter {
  int categoryCalls = 0;
  int accountCalls = 0;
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
    final callsAfterBoot = adapter.categoryCalls;

    // 模拟切回前台：立即重新拉取最新分类树。
    adapter.includeLifeService = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester, count: 10);
    final callsAfterFirstResume = adapter.categoryCalls;
    expect(callsAfterFirstResume > callsAfterBoot, isTrue);
    expect(
      container.read(categoriesTreeProvider).valueOrNull?.map((c) => c.name).contains('生活服务'),
      isTrue,
    );

    // 5 秒内再次 resumed 应被防抖拦截，不触发重复请求。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester, count: 6);
    expect(adapter.categoryCalls, callsAfterFirstResume + 1); // 仅 syncOnAppResumed 快照 1 次，页面目录不再二次失效
  });
}
