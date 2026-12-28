// 核心基础设施 Riverpod Provider 汇集（存储、生物识别、Drift 库、Dio 与 Outbox）。
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/outbox_sync_service.dart';
import '../logging/app_logger.dart';
import '../logging/client_log_reporter.dart';
import '../network/api_client.dart';
import '../security/biometric_service.dart';
import '../security/token_storage.dart';

/// 令牌安全存储 Provider（测试中可 override 为 [InMemoryTokenStorage]）。
final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
});

/// 生物识别认证 Provider（测试中可 override 为 [FakeBiometricService]）。
final biometricServiceProvider = Provider<BiometricService>((ref) {
  return LocalAuthBiometricService();
});

/// Drift 本地数据库 Provider（测试中可 override 为 `AppDatabase.forTesting(NativeDatabase.memory())`）。
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// 会话过期回调句柄，由 [AuthController] 注册，避免 Provider 循环依赖。
final sessionExpiredHandlerProvider =
    StateProvider<void Function()?>((ref) => null);

/// 全局配置好的 Dio 客户端（自动带 X-Client-Type: mobile、Idempotency-Key、单飞 401 刷新）。
final apiDioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  return createApiDio(
    tokenStorage: tokenStorage,
    onSessionExpired: () {
      ref.read(sessionExpiredHandlerProvider)?.call();
    },
  );
});

/// 离线记账 Outbox 静默补发服务 Provider。
final outboxSyncServiceProvider = Provider<OutboxSyncService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final dio = ref.watch(apiDioProvider);
  return OutboxSyncService(database: db, dio: dio);
});

/// 实时监听待同步离线账单数量。
final pendingOutboxCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPendingOutboxCount();
});

/// 移动端诊断日志自动补传与手动诊断包上传服务 Provider。
final clientLogReporterProvider = Provider<ClientLogReporter>((ref) {
  final reporter = ClientLogReporter(
    dio: ref.watch(apiDioProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    logger: AppLogger.instance,
  );
  AppLogger.instance.setOnPendingEnqueued(() {
    reporter.scheduleAutoSync();
  });
  ref.onDispose(() {
    AppLogger.instance.setOnPendingEnqueued(null);
    reporter.dispose();
  });
  return reporter;
});
