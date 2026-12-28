// 移动端诊断日志上报器：5 秒防抖自动轻量同步 + 离线队列补传 + 一键上传本机诊断包。
import 'dart:async';

import 'package:dio/dio.dart';

import '../network/api_exception.dart';
import '../security/token_storage.dart';
import 'app_logger.dart';

/// 移动端诊断日志上报服务。
class ClientLogReporter {
  ClientLogReporter({
    required Dio dio,
    required TokenStorage tokenStorage,
    AppLogger? logger,
  })  : _dio = dio,
        _tokenStorage = tokenStorage,
        _logger = logger ?? AppLogger.instance;

  final Dio _dio;
  final TokenStorage _tokenStorage;
  final AppLogger _logger;
  bool _flushing = false;
  Timer? _debounceTimer;

  /// 防抖触发静默上报（合并短时间内连续产生的切页/自动记账等轻量事件，避免频繁发包）。
  void scheduleAutoSync({bool immediate = false}) {
    if (immediate) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      unawaited(flushPendingUploads());
      return;
    }
    _debounceTimer ??= Timer(const Duration(seconds: 5), () {
      _debounceTimer = null;
      unawaited(flushPendingUploads());
    });
  }

  void dispose() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }

  /// 单飞静默补发离线堆积的移动端日志；INFO 仅写服务端 `mobile.jsonl`，ERROR+ 同步入库 DB。
  Future<int> flushPendingUploads() async {
    if (_flushing) return 0;
    _flushing = true;
    try {
      final token = await _tokenStorage.readAccessToken();
      if (token == null || token.isEmpty) return 0;

      final pending = await _logger.readPendingUploads();
      if (pending.isEmpty) return 0;

      final batch = pending.take(50).toList(growable: false);
      final payloadItems = batch
          .map(
            (e) => <String, dynamic>{
              ...e.toJson(),
              'persist_db': e.level == 'ERROR' || e.level == 'CRITICAL',
            },
          )
          .toList(growable: false);
      final resp = await _dio.post<Map<String, dynamic>>(
        '/admin/logs/client',
        data: <String, dynamic>{'items': payloadItems},
        options: Options(extra: const <String, dynamic>{'skipDiagnosticLog': true}),
      );
      final accepted = (resp.data?['accepted'] as num?)?.toInt() ?? batch.length;
      final remaining = pending.skip(batch.length).toList(growable: false);
      await _logger.replacePendingUploads(remaining);
      return accepted;
    } catch (_) {
      // 上报自身失败绝不触发二次日志或向用户抛异常，留待下次联网重试。
      return 0;
    } finally {
      _flushing = false;
    }
  }

  /// 手动一键上传本机最近诊断日志（最多 200 条）至服务端 `mobile.jsonl`。
  Future<int> uploadRecentDiagnostics({int limit = 200}) async {
    final entries = await _logger.readRecentEntries(limit: limit);
    if (entries.isEmpty) return 0;
    try {
      final payloadItems = entries
          .map(
            (e) => <String, dynamic>{
              ...e.toJson(),
              'persist_db': e.level == 'ERROR' || e.level == 'CRITICAL',
            },
          )
          .toList(growable: false);
      final resp = await _dio.post<Map<String, dynamic>>(
        '/admin/logs/client',
        data: <String, dynamic>{'items': payloadItems},
        options: Options(extra: const <String, dynamic>{'skipDiagnosticLog': true}),
      );
      return (resp.data?['accepted'] as num?)?.toInt() ?? entries.length;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
