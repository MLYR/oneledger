// 应用内更新控制器与界面单元测试。
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';
import 'package:oneledger_mobile/features/update/app_update_channel.dart';
import 'package:oneledger_mobile/features/update/app_update_controller.dart';
import 'package:oneledger_mobile/features/update/app_update_models.dart';
import 'package:oneledger_mobile/features/update/app_update_screen.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

typedef _StubResponder = Future<ResponseBody> Function(RequestOptions options);

class _StubHttpClientAdapter implements HttpClientAdapter {
  _StubHttpClientAdapter(this.responder);

  final _StubResponder responder;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      responder(options);

  @override
  void close({bool force = false}) {}
}

class _FakeUpdatePlatform implements AppUpdatePlatform {
  _FakeUpdatePlatform({
    required this.localVersion,
    this.installOutcome = ApkInstallOutcome.launched,
  });

  final LocalAppVersion localVersion;
  ApkInstallOutcome installOutcome;
  PlatformException? throwOnInstall;
  String? lastInstalledPath;
  String? lastExpectedSha;
  int installCalls = 0;

  @override
  bool get isAndroidSupported => true;

  @override
  Future<LocalAppVersion> getAppVersion() async => localVersion;

  @override
  Future<bool> canRequestPackageInstalls() async =>
      installOutcome != ApkInstallOutcome.permissionRequired;

  @override
  Future<bool> openInstallPermissionSettings() async => true;

  @override
  Future<ApkInstallOutcome> installApk({
    required String filePath,
    required String expectedSha256,
  }) async {
    installCalls += 1;
    lastInstalledPath = filePath;
    lastExpectedSha = expectedSha256;
    if (throwOnInstall != null) throw throwOnInstall!;
    return installOutcome;
  }
}

ResponseBody _jsonBody(int status, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Map<String, dynamic> _releaseJson({
  int versionCode = 5,
  String versionName = '0.2.0',
  String sha256 =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  String changelog = '1. 支持应用内更新\n2. 修复已知问题',
}) {
  return {
    'platform': 'android',
    'version_name': versionName,
    'version_code': versionCode,
    'file_name': 'oneledger-android-$versionName+$versionCode.apk',
    'file_size': 128,
    'sha256': sha256,
    'changelog': changelog,
    'force_update': false,
    'published_at': '2026-12-27T16:00:00Z',
    'download_path': '/app/releases/download',
  };
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('oneledger_update_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Dio makeDio(_StubResponder responder) {
    return createApiDio(
      tokenStorage: InMemoryTokenStorage(accessToken: 'tok', refreshToken: 'rt'),
      baseUrl: 'https://test.local/api/v1',
      httpClientAdapter: _StubHttpClientAdapter(responder),
    );
  }

  test('detects available update and up-to-date versions correctly', () async {
    var remoteCode = 5;
    final ctrl = AppUpdateController(
      dio: makeDio((_) async => _jsonBody(200, _releaseJson(versionCode: remoteCode))),
      platform: _FakeUpdatePlatform(
        localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
      ),
      tempDirLoader: () async => tempDir,
    );

    await ctrl.checkForUpdate();
    expect(ctrl.state.status, AppUpdateStatus.available);
    expect(ctrl.state.hasUpdate, isTrue);

    remoteCode = 2;
    await ctrl.checkForUpdate();
    expect(ctrl.state.status, AppUpdateStatus.upToDate);
    expect(ctrl.state.hasUpdate, isFalse);
  });

  test('treats 404 RELEASE_NOT_FOUND as graceful upToDate', () async {
    final ctrl = AppUpdateController(
      dio: makeDio(
        (_) async => _jsonBody(404, {
          'detail': {'code': 'RELEASE_NOT_FOUND', 'message': '暂未发布'},
        }),
      ),
      platform: _FakeUpdatePlatform(
        localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
      ),
      tempDirLoader: () async => tempDir,
    );

    await ctrl.checkForUpdate();
    expect(ctrl.state.status, AppUpdateStatus.upToDate);
    expect(ctrl.state.infoMessage, '服务端暂未发布移动端更新包');
  });

  test('downloads APK, handles install permission retry, and catches SHA mismatch',
      () async {
    final expectedSha = 'b' * 64;
    final platform = _FakeUpdatePlatform(
      localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
      installOutcome: ApkInstallOutcome.permissionRequired,
    );
    var downloadCalls = 0;
    final ctrl = AppUpdateController(
      dio: makeDio((options) async {
        if (options.path == '/app/releases/latest') {
          return _jsonBody(200, _releaseJson(sha256: expectedSha));
        }
        downloadCalls += 1;
        return ResponseBody.fromBytes(
          utf8.encode('fake-apk-binary-bytes'),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          },
        );
      }),
      platform: platform,
      tempDirLoader: () async => tempDir,
    );

    await ctrl.checkForUpdate();
    await ctrl.downloadAndInstall();
    expect(downloadCalls, 1);
    expect(ctrl.state.status, AppUpdateStatus.permissionRequired);
    expect(ctrl.state.downloadedPath, isNotNull);
    expect(platform.lastExpectedSha, expectedSha);

    // 授权后直接重试安装，不重复下载。
    platform.installOutcome = ApkInstallOutcome.launched;
    await ctrl.installDownloadedApk();
    expect(downloadCalls, 1);
    expect(ctrl.state.status, AppUpdateStatus.readyToInstall);

    // SHA-256 校验失败时删除损坏文件并进入错误态。
    platform.throwOnInstall = PlatformException(
      code: 'SHA256_MISMATCH',
      message: '校验失败',
    );
    await ctrl.installDownloadedApk();
    expect(ctrl.state.status, AppUpdateStatus.error);
    expect(ctrl.state.downloadedPath, isNull);
    expect(File(platform.lastInstalledPath!).existsSync(), isFalse);
  });

  testWidgets('AppUpdateScreen renders available release cleanly', (tester) async {
    final dio = makeDio((_) async => _jsonBody(200, _releaseJson()));
    final themeData = OpticalThemeData.lightDefault();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiDioProvider.overrideWithValue(dio),
          appUpdatePlatformProvider.overrideWithValue(
            _FakeUpdatePlatform(
              localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
            ),
          ),
          appUpdateTempDirProvider.overrideWithValue(() async => tempDir),
        ],
        child: MaterialApp(
          theme: themeData.toMaterialTheme(),
          home: OpticalTheme(
            data: themeData,
            child: const AppUpdateScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('发现新版本 v0.2.0 (5)'), findsOneWidget);
    expect(find.textContaining('支持应用内更新'), findsOneWidget);
    expect(find.text('下载并安装'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
