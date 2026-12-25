import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oneledger_mobile/core/database/app_database.dart';
import 'package:oneledger_mobile/core/database/outbox_sync_service.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('ApiCacheEntries stores, reads, and invalidates by category', () async {
    await db.putCache(
      cacheKey: 'dashboard:today',
      category: 'dashboard',
      payloadJson: jsonEncode({'net_worth': '123456.78'}),
    );
    await db.putCache(
      cacheKey: 'accounts:summary',
      category: 'accounts',
      payloadJson: jsonEncode({'count': 3}),
    );

    final dash = await db.getCache('dashboard:today');
    expect(dash, isNotNull);
    expect(jsonDecode(dash!.payloadJson)['net_worth'], '123456.78');

    await db.invalidateCacheCategory('dashboard');
    expect(await db.getCache('dashboard:today'), isNull);
    expect(await db.getCache('accounts:summary'), isNotNull);
  });

  test('OutboxSyncService replays pending entries with persisted Idempotency-Key', () async {
    await db.enqueueOutbox(
      idempotencyKey: 'outbox-uuid-001',
      endpoint: '/transactions',
      payloadJson: jsonEncode({'amount': '38.50', 'type': 'expense'}),
      summaryTitle: '餐饮 · ¥38.50',
    );

    expect(await db.watchPendingOutboxCount().first, 1);

    final adapter = _RecordingAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({'id': 'tx_1'}),
        201,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'acc', refreshToken: 'ref'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: adapter,
    );

    final syncService = OutboxSyncService(database: db, dio: dio);
    final result = await syncService.flushPending();

    expect(result.succeeded, 1);
    expect(result.failed, 0);
    expect(adapter.requests.length, 1);
    expect(adapter.requests.first.headers[ApiHeaders.idempotencyKey], 'outbox-uuid-001');
    expect(await db.watchPendingOutboxCount().first, 0);
  });

  test('OutboxSyncService recovers stuck syncing entries after simulated crash', () async {
    final rowId = await db.enqueueOutbox(
      idempotencyKey: 'outbox-crash-002',
      endpoint: '/transactions',
      payloadJson: jsonEncode({'amount': '19.90', 'type': 'expense'}),
      summaryTitle: '咖啡 · ¥19.90',
    );
    await db.markOutboxSyncing(rowId);
    // 同步途中数字不误闪归零
    expect(await db.watchPendingOutboxCount().first, 1);

    final adapter = _RecordingAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({'id': 'tx_recovered'}),
        201,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'acc', refreshToken: 'ref'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: adapter,
    );

    final syncService = OutboxSyncService(database: db, dio: dio);
    final result = await syncService.flushPending();

    expect(result.succeeded, 1);
    expect(result.failed, 0);
    expect(adapter.requests.single.headers[ApiHeaders.idempotencyKey], 'outbox-crash-002');
    expect(await db.watchPendingOutboxCount().first, 0);
  });
}
