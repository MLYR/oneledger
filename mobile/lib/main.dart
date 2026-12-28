// OneLedger 移动端入口：启用全局崩溃捕获、本地轮转日志、沉浸式边到边显示与偏好注入。
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/logging/app_logger.dart';
import 'ui/theme/theme_controller.dart';

Future<void> main() async {
  await runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await AppLogger.instance.initialize();

      // 捕获 Flutter 框架渲染/构建异常，保留默认打印并落盘+加入离线待上报队列。
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
        AppLogger.instance.error(
          details.exceptionAsString(),
          category: 'client',
          loggerName: 'mobile.flutter_error',
          context: <String, dynamic>{
            'library': details.library ?? '',
            'context': details.context?.toDescription() ?? '',
          },
          error: details.exception,
          stackTrace: details.stack,
          autoEnqueueUpload: true,
        );
      };

      // 捕获未进入 Zone 的异步平台级未处理异常。
      PlatformDispatcher.instance.onError = (Object err, StackTrace stack) {
        AppLogger.instance.error(
          '未捕获平台异常：$err',
          category: 'client',
          loggerName: 'mobile.platform_error',
          error: err,
          stackTrace: stack,
          autoEnqueueUpload: true,
        );
        return false;
      };

      // 启用 edgeToEdge 全屏延伸并保持状态栏/导航栏透明，交由光学背景层承接。
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
      );
      // 启动前同步预热 SharedPreferences，确保首帧主题与隐私模式无闪烁。
      final prefs = await SharedPreferences.getInstance();

      runApp(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const OneLedgerApp(),
        ),
      );
    },
    (Object error, StackTrace stack) {
      AppLogger.instance.error(
        '未捕获 Zone 异常：$error',
        category: 'client',
        loggerName: 'mobile.zone_error',
        error: error,
        stackTrace: stack,
        autoEnqueueUpload: true,
      );
    },
  );
}
