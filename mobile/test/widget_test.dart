import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/app.dart';
import 'package:oneledger_mobile/core/database/app_database.dart';
import 'package:oneledger_mobile/core/database/outbox_sync_service.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/core/security/biometric_service.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';

class _MockAppAdapter implements HttpClientAdapter {
  _MockAppAdapter({this.requireTotp = false});

  final bool requireTotp;
  bool failTxPostOffline = false;
  int txPostCount = 0;

  ResponseBody _json(int code, Object body) => ResponseBody.fromString(
        jsonEncode(body),
        code,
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
    final method = options.method.toUpperCase();

    if (path == '/auth/status') return _json(200, {'initialized': true});
    if (path == '/auth/login') {
      if (requireTotp) {
        return _json(200, {'totp_required': true, 'pending_token': 'p_123'});
      }
      return _json(200, _authSuccess('acc_login', 'ol_rt_login', false));
    }
    if (path == '/auth/totp/verify') {
      return _json(200, _authSuccess('acc_totp', 'ol_rt_totp', true));
    }
    if (path == '/dashboard/today') {
      return _json(200, {
        'base_currency': 'CNY',
        'as_of': '2026-12-26T10:00:00Z',
        'net_worth': '125000.00',
        'total_assets': '130000.00',
        'cash_total': '30000.00',
        'invest_total': '100000.00',
        'liability_total': '5000.00',
        'estimated_fund_delta': '120.50',
        'today_pnl': '320.00',
        'today_expense': '88.00',
        'today_income': '0.00',
        'has_estimated': true,
        'latest_settled_date': '2026-12-25',
        'yesterday_settled_pnl': '210.00',
        'today_live_pnl': '110.00',
        'recent_points': [
          {
            'date': '2026-12-25',
            'net_worth': '124680.00',
            'cumulative_pnl': '5200.00',
            'daily_pnl': '210.00',
          },
          {
            'date': '2026-12-26',
            'net_worth': '125000.00',
            'cumulative_pnl': '5520.00',
            'daily_pnl': '320.00',
          },
        ],
        'allocation': [
          {'category': 'stock', 'label': '股票', 'amount': '60000.00', 'ratio': '0.46'},
          {'category': 'cash', 'label': '现金', 'amount': '30000.00', 'ratio': '0.23'},
        ],
        'top_movers': [],
        'month_pulse': {
          'month': '2026-12',
          'month_invest_pnl': '1200.00',
          'month_expense': '2800.00',
          'month_income': '15000.00',
          'month_net_cashflow': '12200.00',
          'month_budget_used': '2800.00',
          'month_budget_limit': '6000.00',
          'month_budget_ratio': '0.47',
        },
        'recent_transactions': [],
        'upcoming_recurring': [],
      });
    }
    if (path == '/dashboard/trends' || path == '/dashboard/investment-stats') {
      return _json(200, {
        'base_currency': 'CNY',
        'range': 'all',
        'points': [
          {
            'date': '2026-12-26',
            'net_worth': '125000.00',
            'cash_total': '30000.00',
            'invest_total': '100000.00',
            'liability_total': '5000.00',
            'daily_pnl': '320.00',
            'daily_expense': '88.00',
            'daily_income': '0.00',
            'stock_pnl': '200.00',
            'fund_pnl': '120.00',
            'crypto_pnl': '0.00',
            'cumulative_pnl': '5520.00',
          },
        ],
        'total_pnl_in_range': '320.00',
        'total_expense_in_range': '88.00',
        'analytics': {
          'cumulative_pnl': '320.00',
          'net_value_index': '1012.50',
          'trading_days': 1,
          'win_days': 1,
          'max_drawdown_pct': '0.00',
          'avg_daily_pnl': '320.00',
        },
        'holding_attribution': [],
      });
    }
    if (path == '/dashboard/expenses') {
      return _json(200, {
        'month': '2026-12',
        'base_currency': 'CNY',
        'total_expense': '2800.00',
        'total_income': '15000.00',
        'net_cashflow': '12200.00',
        'avg_daily_expense': '107.69',
        'max_expense_amount': '600.00',
        'by_category': [],
        'by_account': [],
        'daily_series': [],
        'top_expenses': [],
      });
    }
    if (path == '/accounts') {
      return _json(200, [
        {
          'id': 'acc_cmb',
          'name': '招行储蓄卡',
          'account_type': 'bank',
          'currency': 'CNY',
          'initial_balance': '30000.00',
          'current_balance': '30000.00',
          'is_archived': false,
          'sort_order': 0,
          'created_at': '2026-12-01T00:00:00Z',
        },
      ]);
    }
    if (path == '/accounts/summary') {
      return _json(200, {
        'base_currency': 'CNY',
        'total_cash_base': '30000.00',
        'total_invest_base': '100000.00',
        'total_liability_base': '5000.00',
        'net_worth_base': '125000.00',
        'total_today_pnl_base': '320.00',
        'items': [
          {
            'id': 'acc_cmb',
            'name': '招行储蓄卡',
            'account_type': 'bank',
            'group': 'cash',
            'currency': 'CNY',
            'initial_balance': '30000.00',
            'current_balance': '30000.00',
            'is_archived': false,
            'sort_order': 0,
            'fx_rate_to_base': '1.00',
            'cash_balance_base': '30000.00',
            'invest_market_value_base': '0.00',
            'total_asset_base': '30000.00',
            'today_pnl_base': '0.00',
            'unrealized_pnl_base': '0.00',
            'position_count': 0,
            'month_expense_base': '2800.00',
            'month_income_base': '15000.00',
            'month_tx_count': 5,
          },
        ],
      });
    }
    if (path.startsWith('/accounts/') && path.endsWith('/daily-history')) {
      return _json(200, {
        'account_id': 'acc_cmb',
        'account_name': '招行储蓄卡',
        'account_type': 'bank',
        'group': 'cash',
        'currency': 'CNY',
        'base_currency': 'CNY',
        'start_date': '2026-12-25',
        'end_date': '2026-12-26',
        'current_balance': '30000.00',
        'total_inflow': '0.00',
        'total_outflow': '88.00',
        'net_change': '-88.00',
        'points': [
          {
            'date': '2026-12-25',
            'inflow': '0.00',
            'outflow': '0.00',
            'net_change': '0.00',
            'closing_balance': '30088.00',
            'invest_market_value_base': '0.00',
            'total_asset_base': '30088.00',
            'total_asset_delta_base': '0.00',
            'tx_count': 0,
          },
          {
            'date': '2026-12-26',
            'inflow': '0.00',
            'outflow': '88.00',
            'net_change': '-88.00',
            'closing_balance': '30000.00',
            'invest_market_value_base': '0.00',
            'total_asset_base': '30000.00',
            'total_asset_delta_base': '-88.00',
            'tx_count': 1,
          },
        ],
      });
    }
    if (path == '/categories') return _json(200, []);
    if (path == '/transactions' && method == 'GET') {
      return _json(200, {
        'items': [],
        'total': 0,
        'page': 1,
        'page_size': 200,
        'base_currency': 'CNY',
        'filtered_expense_base': '0.00',
        'filtered_income_base': '0.00',
        'filtered_net_base': '0.00',
        'available_tags': [],
      });
    }
    if (path == '/transactions' && method == 'POST') {
      if (failTxPostOffline) {
        throw DioException.connectionTimeout(
          timeout: const Duration(seconds: 1),
          requestOptions: options,
        );
      }
      txPostCount++;
      final body = options.data is Map<String, dynamic>
          ? options.data as Map<String, dynamic>
          : <String, dynamic>{};
      return _json(201, {
        'id': 'tx_$txPostCount',
        'tx_type': body['tx_type'] ?? 'expense',
        'account_id': body['account_id'] ?? 'acc_cmb',
        'amount': body['amount'] ?? '12.00',
        'currency': body['currency'] ?? 'CNY',
        'occurred_at': body['occurred_at'] ?? '2026-12-26T10:00:00Z',
        'source': 'manual',
        'created_at': '2026-12-26T10:00:00Z',
      });
    }
    if (path == '/budgets' || path == '/recurring-rules' || path == '/exchanges/connections') {
      return _json(200, []);
    }
    if (path == '/positions') {
      return _json(200, {
        'summary': {
          'base_currency': 'CNY',
          'total_market_value': '100000.00',
          'total_cost_basis': '95000.00',
          'total_unrealized_pnl': '5000.00',
          'total_asset_pnl': '5000.00',
          'total_fx_pnl': '0.00',
          'total_today_pnl': '320.00',
          'total_realized_pnl': '0.00',
          'total_dividend': '0.00',
          'futures_equity_base': '0.00',
          'futures_unrealized_pnl_base': '0.00',
          'futures_today_pnl_base': '0.00',
          'futures_position_count': 0,
        },
        'items': [],
        'fetched_at': '2026-12-26T10:00:00Z',
      });
    }
    if (path == '/exchanges/futures') {
      return _json(200, {
        'base_currency': 'CNY',
        'total_equity_base': '0.00',
        'total_unrealized_pnl_base': '0.00',
        'total_today_pnl_base': '0.00',
        'positions': [],
      });
    }
    if (path == '/settings') {
      return _json(200, {
        'base_currency': 'CNY',
        'timezone': 'Asia/Shanghai',
        'market_refresh_mode': 'auto',
      });
    }
    if (path == '/admin/backups') return _json(200, []);
    return _json(200, {'message': 'ok'});
  }

  Map<String, dynamic> _authSuccess(String acc, String rt, bool totp) => {
        'access_token': acc,
        'refresh_token': rt,
        'expires_in': 900,
        'totp_required': false,
        'user': {
          'id': 'u-1',
          'email': 'owner@oneledger.app',
          'base_currency': 'CNY',
          'timezone': 'Asia/Shanghai',
          'totp_enabled': totp,
        },
      };

  @override
  void close({bool force = false}) {}
}

class _NoopOutboxSyncService implements OutboxSyncService {
  @override
  Future<OutboxFlushResult> flushPending() async =>
      const OutboxFlushResult(succeeded: 0, failed: 0);
}

Future<void> _pumpFrames(WidgetTester tester, {int count = 6, int ms = 100}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('Theme catalog has 16 OneLedger presets, migrates legacy IDs, and keeps financial colors decoupled', () {
    expect(OneLedgerThemeCatalog.presets.length, OneLedgerThemeCatalog.expectedPresetCount);
    expect(OneLedgerThemeCatalog.groups(isDark: false).length, 8);
    expect(OneLedgerThemeCatalog.groups(isDark: true).length, 8);
    expect(OneLedgerThemeCatalog.groups(isDark: false).first.isFlagship, isTrue);
    expect(OneLedgerThemeCatalog.migrateFamilyId('mascot'), OneLedgerThemeCatalog.flagshipFamilyId);
    expect(OneLedgerThemeCatalog.resolveForMode('mascot-light', isDark: false).id, 'oneledger-flagship-light');

    const settings = ThemeSettings(
      familyId: 'nordic-slate',
      customAccentArgb: 0xFF7C3AED,
      pnlScheme: PnlColorScheme.cn,
    );
    final resolved = settings.resolve(Brightness.light);
    expect(resolved.primary.toARGB32(), 0xFF7C3AED);
    expect(resolved.finance.pnlUp.toARGB32(), 0xFFDC2626);
    expect(resolved.finance.pnlDown.toARGB32(), 0xFF15803D);
    expect(settings.surfaceOpacityPercent, 25);
    expect(((settings.scrimAlpha / 255.0) * 100).round(), 25);
    expect(resolved.effectiveCardSurface().a, closeTo(0.25, 0.02));
    expect(resolved.supportsTranslucentGlass(glassAlpha: 0.58), isTrue);
  });

  testWidgets('App shell updates dynamic titles, supports QuickEntry online & offline Outbox, and opens Appearance page', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final adapter = _MockAppAdapter();
    final storage = InMemoryTokenStorage(
      accessToken: 'acc_1',
      refreshToken: 'ol_rt_1',
      userJson: const {
        'id': 'u-1',
        'email': 'owner@oneledger.app',
        'base_currency': 'CNY',
        'timezone': 'Asia/Shanghai',
        'totp_enabled': false,
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          appDatabaseProvider.overrideWithValue(db),
          pendingOutboxCountProvider.overrideWith((ref) => Stream.value(0)),
          biometricServiceProvider.overrideWithValue(FakeBiometricService(available: false)),
          outboxSyncServiceProvider.overrideWithValue(_NoopOutboxSyncService()),
          apiDioProvider.overrideWithValue(
            createApiDio(tokenStorage: storage, baseUrl: 'https://test.local/api/v1', httpClientAdapter: adapter),
          ),
        ],
        child: const OneLedgerApp(),
      ),
    );
    await _pumpFrames(tester);

    // 1. 总览 4 子页动态标题校验
    expect(find.text('首页'), findsWidgets);
    await tester.tap(find.text('总览').first);
    await _pumpFrames(tester);
    expect(find.text('资产总览'), findsOneWidget);

    await tester.tap(find.text('投资').first);
    await _pumpFrames(tester);
    expect(find.text('投资统计'), findsOneWidget);

    await tester.tap(find.text('收支').first);
    await _pumpFrames(tester);
    expect(find.text('收支统计'), findsOneWidget);

    // 2. 账本 → 消费账本 / 股票持仓 动态标题
    await tester.tap(find.text('账本').last, warnIfMissed: false);
    await _pumpFrames(tester);
    expect(find.text('消费账本'), findsOneWidget);

    await tester.tap(find.text('投资').first);
    await _pumpFrames(tester);
    expect(find.text('股票持仓'), findsOneWidget);

    // 3. 账户 / 设置 动态标题
    await tester.tap(find.text('账户').last, warnIfMissed: false);
    await _pumpFrames(tester);
    expect(find.text('账户资产'), findsOneWidget);

    await tester.tap(find.text('设置').last, warnIfMissed: false);
    await _pumpFrames(tester);
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('涨跌色语义'), findsNothing);
    expect(find.text('交易所同步（币安）'), findsOneWidget);
    expect(find.text('运维与备份'), findsOneWidget);

    // 4. QuickEntrySheet 在线保存 + 断网进入 Outbox
    await tester.tap(find.byKey(const ValueKey('dock_quick_entry_btn')));
    await _pumpFrames(tester, count: 8);
    await tester.ensureVisible(find.byKey(const ValueKey('keypad_key_1')));
    await _pumpFrames(tester, count: 2);
    await tester.tap(find.byKey(const ValueKey('keypad_key_1')));
    await tester.tap(find.byKey(const ValueKey('keypad_key_2')));
    await tester.ensureVisible(find.byKey(const ValueKey('keypad_save')));
    await _pumpFrames(tester, count: 2);
    await tester.tap(find.byKey(const ValueKey('keypad_save')));
    await _pumpFrames(tester, count: 8);
    expect(adapter.txPostCount, 1);

    adapter.failTxPostOffline = true;
    await tester.tap(find.byKey(const ValueKey('dock_quick_entry_btn')));
    await _pumpFrames(tester, count: 8);
    await tester.ensureVisible(find.byKey(const ValueKey('keypad_key_3')));
    await _pumpFrames(tester, count: 2);
    await tester.tap(find.byKey(const ValueKey('keypad_key_3')));
    await tester.tap(find.byKey(const ValueKey('keypad_key_5')));
    await tester.ensureVisible(find.byKey(const ValueKey('keypad_save')));
    await _pumpFrames(tester, count: 2);
    await tester.tap(find.byKey(const ValueKey('keypad_save')));
    await _pumpFrames(tester, count: 8);
    final outboxCount = await tester.runAsync(() => db.watchPendingOutboxCount().first);
    expect(outboxCount, 1);

    // 5. 外观与材质 3-Tab
    await tester.tap(find.text('外观与材质'));
    await _pumpFrames(tester);
    expect(find.byKey(const ValueKey('studio_live_preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_tab_palette')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_tab_backdrop')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_tab_material')), findsOneWidget);

    await tester.runAsync(db.close);
    await _pumpFrames(tester, count: 2);
  });

  testWidgets('Unauthenticated user logs in with 2FA TOTP without server URL field', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final storage = InMemoryTokenStorage();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          appDatabaseProvider.overrideWithValue(db),
          pendingOutboxCountProvider.overrideWith((ref) => Stream.value(0)),
          biometricServiceProvider.overrideWithValue(FakeBiometricService(available: false)),
          outboxSyncServiceProvider.overrideWithValue(_NoopOutboxSyncService()),
          apiDioProvider.overrideWithValue(
            createApiDio(
              tokenStorage: storage,
              baseUrl: 'https://test.local/api/v1',
              httpClientAdapter: _MockAppAdapter(requireTotp: true),
            ),
          ),
        ],
        child: const OneLedgerApp(),
      ),
    );
    await _pumpFrames(tester);

    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(find.textContaining('服务器地址'), findsNothing);
    await tester.enterText(find.byKey(const Key('login_email_field')), 'owner@oneledger.app');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'secret123');
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await _pumpFrames(tester);

    await tester.enterText(find.byKey(const Key('totp_code_field')), '123456');
    await tester.tap(find.byKey(const Key('totp_submit_button')));
    await _pumpFrames(tester);

    expect(find.text('首页'), findsWidgets);
    expect(await storage.readRefreshToken(), 'ol_rt_totp');
    await tester.runAsync(db.close);
    await _pumpFrames(tester, count: 2);
  });

  testWidgets('Saved session with biometrics enabled shows BiometricLockScreen and unlocks', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final storage = InMemoryTokenStorage(
      accessToken: 'acc_saved',
      refreshToken: 'ol_rt_saved',
      userJson: const {
        'id': 'u-1',
        'email': 'owner@oneledger.app',
        'base_currency': 'CNY',
        'timezone': 'Asia/Shanghai',
        'totp_enabled': false,
      },
    );
    final bio = FakeBiometricService(available: true, shouldSucceed: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          appDatabaseProvider.overrideWithValue(db),
          pendingOutboxCountProvider.overrideWith((ref) => Stream.value(0)),
          biometricServiceProvider.overrideWithValue(bio),
          biometricAutoPromptProvider.overrideWithValue(false),
          outboxSyncServiceProvider.overrideWithValue(_NoopOutboxSyncService()),
          apiDioProvider.overrideWithValue(
            createApiDio(tokenStorage: storage, baseUrl: 'https://test.local/api/v1', httpClientAdapter: _MockAppAdapter()),
          ),
        ],
        child: const OneLedgerApp(),
      ),
    );
    await _pumpFrames(tester);

    expect(find.text('OneLedger 已锁定'), findsOneWidget);
    await tester.tap(find.byKey(const Key('biometric_unlock_button')));
    await _pumpFrames(tester);

    expect(bio.authenticateCalls, 1);
    expect(find.text('首页'), findsWidgets);
    await tester.runAsync(db.close);
    await _pumpFrames(tester, count: 2);
  });
}
