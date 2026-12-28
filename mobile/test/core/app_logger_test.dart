// 移动端日志系统回归测试：验证敏感凭据脱敏、双文件轮转、离线待上报队列与 Request ID 解析。
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oneledger_mobile/core/logging/app_logger.dart';
import 'package:oneledger_mobile/core/network/api_exception.dart';
import 'package:oneledger_mobile/features/shared/optical_state_widgets.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('oneledger_logger_test_');
    AppLogger.instance.resetForTesting();
    await AppLogger.instance.initialize(
      logDir: tempDir,
      maxFileBytes: 1200,
    );
  });

  tearDown(() async {
    await AppLogger.instance.flush();
    AppLogger.instance.resetForTesting();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('redactLogText 与 redactLogMap 强制打码密码、JWT 与 API Key', () {
    final masked = redactLogText(
      'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.sig12345 '
      'password=myPass99 api_key=sk-abcdef1234567890',
    );
    expect(masked, isNot(contains('myPass99')));
    expect(masked, isNot(contains('sk-abcdef1234567890')));
    expect(masked, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));

    final map = redactLogMap(<String, dynamic>{
      'password': 'plain',
      'api_secret': 'binance_secret',
      'refresh_token': 'ref_tok',
      'path': '/accounts',
    });
    expect(map['password'], '***');
    expect(map['api_secret'], '***');
    expect(map['refresh_token'], '***');
    expect(map['path'], '/accounts');
  });

  test('AppLogger 双文件轮转、脱敏落盘、待上报队列与纯文本导出', () async {
    for (var i = 0; i < 12; i++) {
      AppLogger.instance.info(
        '正常诊断记录 #$i ${'x' * 140}',
        loggerName: 'mobile.test',
      );
    }
    AppLogger.instance.error(
      '崩溃现场 password=secret123',
      loggerName: 'mobile.crash',
      requestId: 'req-abc123',
      context: const <String, dynamic>{'api_key': 'sk-1234567890abcdef'},
      autoEnqueueUpload: true,
    );

    final recent = await AppLogger.instance.readRecentEntries(limit: 50);
    expect(recent, isNotEmpty);
    expect(recent.first.level, 'ERROR');
    expect(recent.first.requestId, 'req-abc123');
    expect(recent.first.message, isNot(contains('secret123')));
    expect(recent.first.context['api_key'], '***');

    // 验证已触发双文件轮转。
    final rotated = File('${tempDir.path}/logs/mobile_logs.jsonl.1');
    expect(rotated.existsSync(), isTrue);

    // 验证严重错误已写入离线待上报队列并可清空。
    final pending = await AppLogger.instance.readPendingUploads();
    expect(pending.length, 1);
    expect(pending.first.requestId, 'req-abc123');
    await AppLogger.instance.replacePendingUploads(const <LocalLogEntry>[]);
    expect(await AppLogger.instance.readPendingUploads(), isEmpty);

    final plain = await AppLogger.instance.exportAsPlainText(limit: 5);
    expect(plain, contains('#req-abc123'));
  });

  test('ApiException 优先解析后端标准 error.request_id 与响应头 X-Request-Id', () {
    final req = RequestOptions(path: '/accounts');
    final errWithBody = DioException(
      requestOptions: req,
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(
        requestOptions: req,
        statusCode: 500,
        headers: Headers.fromMap(<String, List<String>>{
          'x-request-id': <String>['hdr999999999'],
        }),
        data: <String, dynamic>{
          'error': <String, dynamic>{
            'code': 'INTERNAL_SERVER_ERROR',
            'message': '服务内部处理异常',
            'request_id': 'body12345678',
          },
        },
      ),
    );

    final parsed = ApiException.fromDio(errWithBody);
    expect(parsed.code, 'INTERNAL_SERVER_ERROR');
    expect(parsed.message, '服务内部处理异常');
    expect(parsed.requestId, 'body12345678');
    expect(formatFriendlyError(parsed), '服务内部处理异常（#body12345678）');
  });
}
