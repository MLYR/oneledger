import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/core/database/app_database.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_bridge.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_controller.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_models.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_screen.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/ledger/ledger_providers.dart';
import 'package:oneledger_mobile/features/ledger/ledger_repository.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

class _FakeLedgerRepository extends LedgerRepository {
  _FakeLedgerRepository(AppDatabase db) : super(dio: Dio(), database: db);

  final List<({String idempotencyKey, String accountId, String? categoryId, Decimal amount, String? note})> created = [];

  @override
  Future<List<AccountOption>> fetchAccounts({bool includeArchived = false}) async => <AccountOption>[
        AccountOption(
          id: 'acc_wx',
          name: '微信零钱',
          accountType: 'wechat',
          currency: 'CNY',
          initialBalance: Decimal.parse('1000.00'),
          currentBalance: Decimal.parse('1000.00'),
          createdAt: DateTime(2026, 1, 1),
        ),
      ];

  @override
  Future<List<CategoryNode>> fetchCategories({String? flowType}) async => const <CategoryNode>[
        CategoryNode(id: 'cat_food', name: '餐饮美食', flowType: 'expense'),
      ];

  @override
  Future<LedgerTransactionPage> fetchTransactions({
    DateTime? start, DateTime? end, String? accountId, String? categoryId,
    String? txType, String? tag, String? q, int page = 1, int pageSize = 200,
  }) async =>
      LedgerTransactionPage(
        items: const <LedgerTransaction>[],
        total: 0,
        page: 1,
        pageSize: 200,
        filteredExpenseBase: Decimal.zero,
        filteredIncomeBase: Decimal.zero,
        filteredNetBase: Decimal.zero,
      );

  @override
  Future<LedgerWriteResult> createTransaction({
    required String txType, required String accountId, String? toAccountId,
    String? categoryId, required Decimal amount, String? currency,
    required DateTime occurredAt, String? note, List<String> tags = const <String>[],
    String source = 'manual', String? summaryTitle, String? idempotencyKey,
    bool allowOfflineQueue = true,
  }) async {
    created.add((
      idempotencyKey: idempotencyKey ?? '',
      accountId: accountId,
      categoryId: categoryId,
      amount: amount,
      note: note,
    ));
    return const LedgerWriteResult(message: '记账成功');
  }
}

class _FakeBridge extends AutoBookkeepingBridge {
  _FakeBridge()
      : super(
          methodChannel: const MethodChannel('test/auto_bookkeeping'),
          eventChannel: const EventChannel('test/auto_bookkeeping/events'),
          isAndroidOverride: false,
        );

  List<Map<Object?, Object?>> queued = <Map<Object?, Object?>>[];
  List<AutoDiagnosticEntry> diags = <AutoDiagnosticEntry>[];
  Map<String, dynamic>? lastSnapshot;

  @override
  bool get isSupported => true;

  @override
  Stream<Map<Object?, Object?>> get rawEvents => const Stream<Map<Object?, Object?>>.empty();

  @override
  Future<AutoPermissionsState> getPermissions() async => const AutoPermissionsState(
        supported: true,
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
        overlayEnabled: true,
        notificationsEnabled: true,
        batteryOptimizedIgnored: true,
      );

  @override
  Future<void> syncSnapshot(Map<String, dynamic> snapshot) async {
    lastSnapshot = snapshot;
  }

  @override
  Future<List<Map<Object?, Object?>>> drainConfirmedQueue() async {
    final copy = List<Map<Object?, Object?>>.from(queued);
    queued.clear();
    return copy;
  }

  @override
  Future<List<AutoDiagnosticEntry>> getDiagnostics() async => diags;

  @override
  Future<void> clearDiagnostics() async {
    diags = <AutoDiagnosticEntry>[];
  }
}

void main() {
  test('drains native confirmed queue preserving idempotencyKey and syncs snapshot', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _FakeLedgerRepository(db);
    final bridge = _FakeBridge()
      ..queued.add(<String, dynamic>{
        'eventId': 'evt_q_1',
        'idempotencyKey': 'native-uuid-1234',
        'ruleId': 'preset_wechat_pay',
        'ruleName': '微信支付全通道识别',
        'txType': 'expense',
        'amount': '42.50',
        'merchant': '喜茶',
        'note': '微信支付 · 喜茶',
        'sourceApp': 'wechat',
        'sourceAppLabel': '微信支付',
        'channel': 'accessibility',
        'action': 'confirm_overlay',
        'accountId': 'acc_wx',
        'categoryId': 'cat_food',
        'categoryName': '餐饮美食',
        'occurredAtMs': DateTime(2026, 12, 29, 10, 0).millisecondsSinceEpoch,
        'source': 'auto_wechat',
      })
      ..diags = <AutoDiagnosticEntry>[
        AutoDiagnosticEntry(
          timestamp: DateTime(2026, 12, 29, 10, 0),
          channel: 'accessibility',
          sourceApp: 'wechat',
          outcome: 'matched',
          reason: '微信支付全通道识别',
          detail: '¥42.50 → 微信零钱 / 餐饮美食',
        ),
      ];

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ledgerRepositoryProvider.overrideWithValue(repo),
        autoBookkeepingBridgeProvider.overrideWithValue(bridge),
      ],
    );
    addTearDown(container.dispose);

    container.read(autoBookkeepingControllerProvider);
    // 轮询等待异步初始化与队列补发完成，避免全量并行测试负载下固定 120ms 抖动。
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (DateTime.now().isBefore(deadline)) {
      if (bridge.lastSnapshot != null &&
          repo.created.isNotEmpty &&
          container.read(autoBookkeepingControllerProvider).diagnostics.isNotEmpty) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    expect(bridge.lastSnapshot, isNotNull);
    final syncedAccounts = bridge.lastSnapshot!['accounts'] as List;
    expect(syncedAccounts.length, 1);
    expect((syncedAccounts.first as Map)['currentBalance'], '1000');
    expect(bridge.lastSnapshot!['overlayTheme'], isA<Map>());
    expect(repo.created.length, 1);
    expect(repo.created.first.idempotencyKey, 'native-uuid-1234');
    expect(repo.created.first.amount, Decimal.parse('42.50'));
    expect(repo.created.first.accountId, 'acc_wx');
    expect(container.read(autoBookkeepingControllerProvider).diagnostics.length, 1);
  });

  testWidgets('renders AutoBookkeepingScreen with control and diagnostics cards', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _FakeLedgerRepository(db);
    final bridge = _FakeBridge();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ledgerRepositoryProvider.overrideWithValue(repo),
          autoBookkeepingBridgeProvider.overrideWithValue(bridge),
        ],
        child: OpticalTheme(
          data: OpticalThemeData.darkDefault(),
          child: const MaterialApp(
            home: AutoBookkeepingScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('自动记账中心'), findsOneWidget);
    expect(find.text('全局控制与截屏 OCR'), findsOneWidget);
    expect(find.text('忽略电池优化'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('实时抓包诊断日志'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('实时抓包诊断日志'), findsOneWidget);
  });
}
