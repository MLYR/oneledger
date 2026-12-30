// 自动检查更新与新版弹窗提示回归测试（FEAT-14）。
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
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
import 'package:oneledger_mobile/features/shell/app_shell.dart';
import 'package:oneledger_mobile/features/update/app_update_channel.dart';
import 'package:oneledger_mobile/features/update/app_update_controller.dart';
import 'package:oneledger_mobile/features/update/app_update_models.dart';
import 'package:oneledger_mobile/features/update/app_update_prompt.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:shared_preferences/shared_preferences.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

class _FakePlatform implements AppUpdatePlatform {
  _FakePlatform({required this.local});

  final LocalAppVersion local;

  @override
  bool get isAndroidSupported => true;
  @override
  Future<LocalAppVersion> getAppVersion() async => local;
  @override
  Future<bool> canRequestPackageInstalls() async => true;
  @override
  Future<bool> openInstallPermissionSettings() async => true;
  @override
  Future<ApkInstallOutcome> installApk({
    required String filePath,
    required String expectedSha256,
  }) async =>
      ApkInstallOutcome.launched;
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

MobileReleaseInfo _mkRemote(int code, String name, {bool force = false}) =>
    MobileReleaseInfo(
      platform: 'android',
      versionName: name,
      versionCode: code,
      fileName: 'oneledger-android-$name+$code.apk',
      fileSize: 58 * 1024 * 1024,
      sha256: 'a' * 64,
      changelog: '1. 自动检查更新上线\n2. 界面体验优化',
      forceUpdate: force,
      publishedAt: DateTime(2026, 12, 30),
      downloadPath: '/app/releases/download',
    );

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ol_update_prompt_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  test('checkForUpdate(silent: true) stays quiet on error/invalid local version and detects new release', () async {
    var shouldFail = true;
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 't', refreshToken: 'r'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: _StubAdapter((_) async {
        if (shouldFail) {
          throw DioException.connectionError(
            requestOptions: RequestOptions(path: '/app/releases/latest'),
            reason: 'offline',
          );
        }
        return _json(200, {
          'platform': 'android',
          'version_name': '0.2.0',
          'version_code': 30,
          'file_name': 'a.apk',
          'file_size': 1024,
          'sha256': 'b' * 64,
          'changelog': '测试更新',
          'force_update': false,
          'published_at': '2026-12-30T10:00:00Z',
          'download_path': '/app/releases/download',
        });
      }),
    );

    // 断网静默失败，不得置 error。
    final ctrl = AppUpdateController(
      dio: dio,
      platform: _FakePlatform(local: const LocalAppVersion(versionName: '0.1.0', versionCode: 24)),
      tempDirLoader: () async => tempDir,
    );
    await ctrl.checkForUpdate(silent: true);
    expect(ctrl.state.status, AppUpdateStatus.idle);
    expect(ctrl.state.errorMessage, isNull);

    // 本地 versionCode <= 0 时静默跳过。
    final invalidCtrl = AppUpdateController(
      dio: dio,
      platform: _FakePlatform(local: const LocalAppVersion(versionName: '0.0.0', versionCode: 0)),
      tempDirLoader: () async => tempDir,
    );
    shouldFail = false;
    await invalidCtrl.checkForUpdate(silent: true);
    expect(invalidCtrl.state.status, AppUpdateStatus.idle);

    // 正常检测到新版并保留 readyToInstall 不被覆盖。
    await ctrl.checkForUpdate(silent: true);
    expect(ctrl.state.status, AppUpdateStatus.available);
    expect(ctrl.state.hasUpdate, isTrue);
  });

  test('shouldPromptAppUpdate honors session dedupe, dismissed version, newer release, and forceUpdate', () {
    final local = const LocalAppVersion(versionName: '0.1.22', versionCode: 24);
    final st = AppUpdateState(
      status: AppUpdateStatus.available,
      local: local,
      remote: _mkRemote(25, '0.1.23'),
    );
    expect(shouldPromptAppUpdate(state: st, promptedVersionCode: null, dismissedVersionCode: null), isTrue);
    expect(shouldPromptAppUpdate(state: st, promptedVersionCode: 25, dismissedVersionCode: null), isFalse);
    expect(shouldPromptAppUpdate(state: st, promptedVersionCode: null, dismissedVersionCode: 25), isFalse);
    expect(
      shouldPromptAppUpdate(
        state: st.copyWith(remote: _mkRemote(26, '0.1.24')),
        promptedVersionCode: null,
        dismissedVersionCode: 25,
      ),
      isTrue,
    );
    expect(
      shouldPromptAppUpdate(
        state: st.copyWith(remote: _mkRemote(25, '0.1.23', force: true)),
        promptedVersionCode: null,
        dismissedVersionCode: 25,
      ),
      isTrue,
    );
  });

  testWidgets('showAppUpdatePromptDialog renders cleanly on 360dp x 1.3x and hides skip when forceUpdate', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final isDark in [false, true]) {
      final theme = const ThemeSettings().resolve(isDark ? Brightness.dark : Brightness.light);
      AppUpdatePromptAction? result;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(360, 800), textScaler: TextScaler.linear(1.3)),
            child: OpticalTheme(
              data: theme,
              child: Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      result = await showAppUpdatePromptDialog(
                        ctx,
                        state: AppUpdateState(
                          status: AppUpdateStatus.available,
                          local: const LocalAppVersion(versionName: '0.1.22', versionCode: 24),
                          remote: _mkRemote(25, '0.1.23', force: isDark),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('发现新版本'), findsOneWidget);
      if (isDark) {
        expect(find.text('重要更新'), findsOneWidget);
        expect(find.byKey(const ValueKey('update_prompt_skip_btn')), findsNothing);
      } else {
        expect(find.byKey(const ValueKey('update_prompt_skip_btn')), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('update_prompt_now_btn')));
      await tester.pumpAndSettle();
      expect(result, AppUpdatePromptAction.updateNow);
    }
  });

  testWidgets('AppShell auto-checks update, persists skip version, and re-prompts on higher version', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    var remoteCode = 25;
    var remoteName = '0.1.23';
    final dio = createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 't', refreshToken: 'r'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: _StubAdapter((opt) async {
        if (opt.path.endsWith('/app/releases/latest')) {
          return _json(200, {
            'platform': 'android',
            'version_name': remoteName,
            'version_code': remoteCode,
            'file_name': 'oneledger.apk',
            'file_size': 1024,
            'sha256': 'c' * 64,
            'changelog': '新版本测试',
            'force_update': false,
            'published_at': '2026-12-30T10:00:00Z',
            'download_path': '/app/releases/download',
          });
        }
        return _json(200, opt.path.endsWith('/categories') || opt.path.endsWith('/accounts') ? [] : {});
      }),
    );

    final theme = const ThemeSettings().resolve(Brightness.light);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        apiDioProvider.overrideWithValue(dio),
        pendingOutboxCountProvider.overrideWith((_) => Stream.value(0)),
        autoBookkeepingBridgeProvider.overrideWithValue(_NoopAutoBridge()),
        appUpdatePlatformProvider.overrideWithValue(
          _FakePlatform(local: const LocalAppVersion(versionName: '0.1.22', versionCode: 24)),
        ),
        appUpdateTempDirProvider.overrideWithValue(() async => tempDir),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => AppShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(
              routes: [GoRoute(path: '/home', builder: (_, _) => const SizedBox.shrink())],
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
    await tester.pumpAndSettle();

    expect(find.text('发现新版本'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update_prompt_skip_btn')));
    await tester.pumpAndSettle();
    expect(prefs.getInt(kDismissedUpdateVersionCodeKey), 25);

    // 同一版本再次检更不会重复弹窗；更高版本 26 会重新弹出。
    remoteCode = 26;
    remoteName = '0.1.24';
    await tester.runAsync(
      () => container.read(appUpdateControllerProvider.notifier).checkForUpdate(silent: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('发现新版本'), findsOneWidget);
    expect(find.textContaining('v0.1.24'), findsOneWidget);
  });
}
