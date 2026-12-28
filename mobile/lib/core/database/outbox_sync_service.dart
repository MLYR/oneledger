// 离线记账 Outbox 静默补发服务：崩溃状态恢复、顺序补发与幂等键透传。
import 'dart:convert';

import 'package:dio/dio.dart';

import '../logging/app_logger.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import 'app_database.dart';

/// 离线 Outbox 队列补发结果。
class OutboxFlushResult {
  const OutboxFlushResult({
    required this.succeeded,
    required this.failed,
  });

  final int succeeded;
  final int failed;
}

/// 离线记账 Outbox 静默补发服务（保留原始 `Idempotency-Key` 防止重复入账）。
class OutboxSyncService {
  OutboxSyncService({
    required AppDatabase database,
    required Dio dio,
  })  : _database = database,
        _dio = dio;

  final AppDatabase _database;
  final Dio _dio;
  bool _isFlushing = false;

  /// 单飞触发待发队列补发；进入前先调用 `recoverStuckSyncingOutbox` 复位进程强杀遗留项。
  Future<OutboxFlushResult> flushPending() async {
    if (_isFlushing) {
      return const OutboxFlushResult(succeeded: 0, failed: 0);
    }
    _isFlushing = true;
    var succeeded = 0;
    var failed = 0;

    try {
      // 防止上次进程在 HTTP 请求期间被杀导致记录永久卡死在 syncing 状态。
      await _database.recoverStuckSyncingOutbox();
      final pending = await _database.listPendingOutbox();
      for (final item in pending) {
        await _database.markOutboxSyncing(item.id);
        try {
          final body = jsonDecode(item.payloadJson);
          await _dio.request<dynamic>(
            item.endpoint,
            data: body,
            options: Options(
              method: item.method,
              headers: <String, dynamic>{
                ApiHeaders.idempotencyKey: item.idempotencyKey,
              },
            ),
          );
          await _database.markOutboxSynced(item.id);
          succeeded += 1;
        } on DioException catch (e) {
          final apiError = ApiException.fromDio(e);
          await _database.markOutboxFailed(item.id, apiError.message);
          AppLogger.instance.warning(
            '离线账单补发失败（${item.endpoint}）：${apiError.message}',
            category: 'client',
            loggerName: 'mobile.outbox',
            requestId: apiError.requestId,
            context: <String, dynamic>{
              'outbox_id': item.id,
              'status_code': apiError.statusCode,
              'is_network_error': apiError.isNetworkError,
            },
            autoEnqueueUpload: true,
          );
          failed += 1;
          // 遇到断网/超时立即中断本轮循环，保留后续记录顺序待联网后重发。
          if (apiError.isNetworkError) {
            break;
          }
        } catch (e, st) {
          await _database.markOutboxFailed(item.id, e.toString());
          AppLogger.instance.error(
            '离线账单补发异常（${item.endpoint}）：$e',
            category: 'client',
            loggerName: 'mobile.outbox',
            error: e,
            stackTrace: st,
          );
          failed += 1;
        }
      }
      if (succeeded > 0) {
        await _database.purgeSyncedOutbox();
      }
      if (succeeded > 0 || failed > 0) {
        AppLogger.instance.info(
          '离线 Outbox 补发完成：成功 $succeeded 笔，失败 $failed 笔',
          category: 'client',
          loggerName: 'mobile.outbox',
          context: <String, dynamic>{'succeeded': succeeded, 'failed': failed},
          autoEnqueueUpload: true,
        );
      }
    } finally {
      _isFlushing = false;
    }

    return OutboxFlushResult(succeeded: succeeded, failed: failed);
  }
}
