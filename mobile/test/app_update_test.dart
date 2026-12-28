// 应用内更新控制器、断点续传、自动重连与界面单元测试。
import 'dart:async';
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
import 'package:oneledger_mobile/features/update/app_update_downloader.dart';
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
  int fileSize = 128,
  String sha256 =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  String changelog = '1. 支持应用内更新\n2. 修复已知问题',
}) {
  return {
    'platform': 'android',
    'version_name': versionName,
    'version_code': versionCode,
    'file_name': 'oneledger-android-$versionName+$versionCode.apk',
    'file_size': fileSize,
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
    final fullBytes = utf8.encode('fake-apk-binary-bytes');
    final dio = makeDio((options) async {
      if (options.path == '/app/releases/latest') {
        return _jsonBody(
          200,
          _releaseJson(sha256: expectedSha, fileSize: fullBytes.length),
        );
      }
      downloadCalls += 1;
      return ResponseBody.fromBytes(
        fullBytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          Headers.contentLengthHeader: ['${fullBytes.length}'],
          'x-release-sha256': [expectedSha],
        },
      );
    });
    final ctrl = AppUpdateController(
      dio: dio,
      platform: platform,
      tempDirLoader: () async => tempDir,
      downloader: AppUpdateDownloader(dio: dio, retryDelays: const [Duration.zero]),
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

    expect(find.text('当前版本 v0.1.1'), findsOneWidget);
    expect(find.text('发现新版本 v0.2.0'), findsOneWidget);
    expect(find.textContaining('(2)'), findsNothing);
    expect(find.textContaining('(5)'), findsNothing);
    expect(find.textContaining('支持应用内更新'), findsOneWidget);
    expect(find.text('下载并安装'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('resumes partial .part file via HTTP Range 206 and If-Range', () async {
    final fullBytes = utf8.encode('0123456789ABCDEF-resumed-apk-payload');
    const splitAt = 16;
    final sha = 'c' * 64;
    final releaseMap = _releaseJson(sha256: sha, fileSize: fullBytes.length);
    final release = MobileReleaseInfo.fromJson(releaseMap);
    final paths = AppUpdateDownloader.resolvePaths(tempDir, release);
    await paths.updatesDir.create(recursive: true);
    await paths.partFile.writeAsBytes(fullBytes.sublist(0, splitAt));

    String? seenRange;
    String? seenIfRange;
    final dio = makeDio((options) async {
      if (options.path == '/app/releases/latest') {
        return _jsonBody(200, releaseMap);
      }
      seenRange = options.headers['Range']?.toString();
      seenIfRange = options.headers['If-Range']?.toString();
      final tail = fullBytes.sublist(splitAt);
      return ResponseBody.fromBytes(
        tail,
        206,
        headers: {
          Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          Headers.contentLengthHeader: ['${tail.length}'],
          'content-range': ['bytes $splitAt-${fullBytes.length - 1}/${fullBytes.length}'],
          'x-release-sha256': [sha],
        },
      );
    });
    final platform = _FakeUpdatePlatform(
      localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
    );
    final ctrl = AppUpdateController(
      dio: dio,
      platform: platform,
      tempDirLoader: () async => tempDir,
      downloader: AppUpdateDownloader(dio: dio, retryDelays: const [Duration.zero]),
    );

    // 重新进入页面检查更新应识别已有 .part 并进入 paused 状态。
    await ctrl.checkForUpdate();
    expect(ctrl.state.status, AppUpdateStatus.paused);
    expect(ctrl.state.receivedBytes, splitAt);
    expect(ctrl.state.hasPartialDownload, isTrue);

    await ctrl.downloadAndInstall();
    expect(seenRange, 'bytes=$splitAt-');
    expect(seenIfRange, '"$sha"');
    expect(ctrl.state.status, AppUpdateStatus.readyToInstall);
    expect(await File(platform.lastInstalledPath!).readAsBytes(), fullBytes);
  });

  test('overwrites cleanly when server falls back to 200 OK instead of 206', () async {
    final fullBytes = utf8.encode('fresh-full-apk-bytes-after-if-range-miss');
    final sha = 'd' * 64;
    final releaseMap = _releaseJson(sha256: sha, fileSize: fullBytes.length);
    final release = MobileReleaseInfo.fromJson(releaseMap);
    final paths = AppUpdateDownloader.resolvePaths(tempDir, release);
    await paths.updatesDir.create(recursive: true);
    await paths.partFile.writeAsBytes(utf8.encode('stale-old-prefix'));

    final dio = makeDio((options) async {
      if (options.path == '/app/releases/latest') {
        return _jsonBody(200, releaseMap);
      }
      return ResponseBody.fromBytes(
        fullBytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          Headers.contentLengthHeader: ['${fullBytes.length}'],
          'x-release-sha256': [sha],
        },
      );
    });
    final platform = _FakeUpdatePlatform(
      localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
    );
    final ctrl = AppUpdateController(
      dio: dio,
      platform: platform,
      tempDirLoader: () async => tempDir,
      downloader: AppUpdateDownloader(dio: dio, retryDelays: const [Duration.zero]),
    );

    await ctrl.checkForUpdate();
    await ctrl.downloadAndInstall();
    expect(ctrl.state.status, AppUpdateStatus.readyToInstall);
    expect(await File(platform.lastInstalledPath!).readAsBytes(), fullBytes);
  });

  test('refreshes release info when X-Release-Sha256 changes mid-download', () async {
    final oldSha = 'e' * 64;
    final newSha = 'f' * 64;
    var latestCalls = 0;
    final oldRelease = _releaseJson(versionCode: 5, versionName: '0.2.0', sha256: oldSha);
    final newRelease = _releaseJson(versionCode: 6, versionName: '0.2.1', sha256: newSha);
    final paths = AppUpdateDownloader.resolvePaths(
      tempDir,
      MobileReleaseInfo.fromJson(oldRelease),
    );
    await paths.updatesDir.create(recursive: true);
    await paths.partFile.writeAsBytes(utf8.encode('old-partial'));

    final dio = makeDio((options) async {
      if (options.path == '/app/releases/latest') {
        latestCalls += 1;
        return _jsonBody(200, latestCalls == 1 ? oldRelease : newRelease);
      }
      return ResponseBody.fromBytes(
        utf8.encode('new-apk-bytes'),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          'x-release-sha256': [newSha],
        },
      );
    });
    final ctrl = AppUpdateController(
      dio: dio,
      platform: _FakeUpdatePlatform(
        localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
      ),
      tempDirLoader: () async => tempDir,
      downloader: AppUpdateDownloader(dio: dio, retryDelays: const [Duration.zero]),
    );

    await ctrl.checkForUpdate();
    await ctrl.downloadAndInstall();
    expect(latestCalls, 2);
    expect(ctrl.state.status, AppUpdateStatus.available);
    expect(ctrl.state.remote?.versionName, '0.2.1');
    expect(ctrl.state.infoMessage, '服务端已发布新版本，已自动刷新版本信息');
    expect(paths.partFile.existsSync(), isFalse);
  });

  test('auto-reconnects after mid-stream drop and preserves bytes', () async {
    final fullBytes = utf8.encode('chunk-one-bytes|chunk-two-bytes-complete');
    const splitAt = 15;
    final sha = '1' * 64;
    final releaseMap = _releaseJson(sha256: sha, fileSize: fullBytes.length);
    var attempts = 0;

    final dio = makeDio((options) async {
      if (options.path == '/app/releases/latest') {
        return _jsonBody(200, releaseMap);
      }
      attempts += 1;
      if (attempts == 1) {
        final controller = StreamController<Uint8List>();
        Future.microtask(() {
          controller.add(Uint8List.fromList(fullBytes.sublist(0, splitAt)));
          controller.addError(const SocketException('network reset'));
          controller.close();
        });
        return ResponseBody(
          controller.stream,
          200,
          headers: {
            Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
            Headers.contentLengthHeader: ['${fullBytes.length}'],
            'x-release-sha256': [sha],
          },
        );
      }
      expect(options.headers['Range'], 'bytes=$splitAt-');
      final tail = fullBytes.sublist(splitAt);
      return ResponseBody.fromBytes(
        tail,
        206,
        headers: {
          Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          Headers.contentLengthHeader: ['${tail.length}'],
          'content-range': ['bytes $splitAt-${fullBytes.length - 1}/${fullBytes.length}'],
          'x-release-sha256': [sha],
        },
      );
    });
    final platform = _FakeUpdatePlatform(
      localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
    );
    final ctrl = AppUpdateController(
      dio: dio,
      platform: platform,
      tempDirLoader: () async => tempDir,
      downloader: AppUpdateDownloader(
        dio: dio,
        retryDelays: const [Duration.zero],
        progressEmitInterval: Duration.zero,
      ),
    );

    await ctrl.checkForUpdate();
    await ctrl.downloadAndInstall();
    expect(attempts, 2);
    expect(ctrl.state.status, AppUpdateStatus.readyToInstall);
    expect(await File(platform.lastInstalledPath!).readAsBytes(), fullBytes);
  });

  test('pause keeps .part file and restartDownload starts from zero', () async {
    final fullBytes = utf8.encode('pause-and-resume-full-payload-bytes');
    const firstPartLen = 12;
    final sha = '2' * 64;
    final releaseMap = _releaseJson(sha256: sha, fileSize: fullBytes.length);
    final release = MobileReleaseInfo.fromJson(releaseMap);
    final paths = AppUpdateDownloader.resolvePaths(tempDir, release);
    final sentRanges = <String?>[];
    late AppUpdateController ctrl;

    final dio = makeDio((options) async {
      if (options.path == '/app/releases/latest') {
        return _jsonBody(200, releaseMap);
      }
      final rangeHeader = options.headers['Range']?.toString();
      sentRanges.add(rangeHeader);
      if (sentRanges.length == 1) {
        final streamCtrl = StreamController<Uint8List>();
        Future.microtask(() async {
          streamCtrl.add(Uint8List.fromList(fullBytes.sublist(0, firstPartLen)));
          await Future<void>.delayed(const Duration(milliseconds: 20));
          ctrl.pauseDownload();
        });
        return ResponseBody(
          streamCtrl.stream,
          200,
          headers: {
            Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
            Headers.contentLengthHeader: ['${fullBytes.length}'],
            'x-release-sha256': [sha],
          },
        );
      }
      return ResponseBody.fromBytes(
        fullBytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
          Headers.contentLengthHeader: ['${fullBytes.length}'],
          'x-release-sha256': [sha],
        },
      );
    });
    final platform = _FakeUpdatePlatform(
      localVersion: const LocalAppVersion(versionName: '0.1.1', versionCode: 2),
    );
    ctrl = AppUpdateController(
      dio: dio,
      platform: platform,
      tempDirLoader: () async => tempDir,
      downloader: AppUpdateDownloader(
        dio: dio,
        retryDelays: const [Duration.zero],
        progressEmitInterval: Duration.zero,
      ),
    );

    await ctrl.checkForUpdate();
    await ctrl.downloadAndInstall();
    expect(ctrl.state.status, AppUpdateStatus.paused);
    expect(paths.partFile.existsSync(), isTrue);
    expect(await paths.partFile.length(), firstPartLen);

    await ctrl.restartDownload();
    expect(sentRanges.length, 2);
    expect(sentRanges[1], isNull);
    expect(ctrl.state.status, AppUpdateStatus.readyToInstall);
    expect(await File(platform.lastInstalledPath!).readAsBytes(), fullBytes);
  });

  testWidgets('AppUpdateScreen shows resume and restart actions for partial cache',
      (tester) async {
    final releaseMap = _releaseJson(fileSize: 100);
    final release = MobileReleaseInfo.fromJson(releaseMap);
    final paths = AppUpdateDownloader.resolvePaths(tempDir, release);
    paths.updatesDir.createSync(recursive: true);
    paths.partFile.writeAsBytesSync(List<int>.filled(40, 1));

    final dio = makeDio((_) async => _jsonBody(200, releaseMap));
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

    expect(find.text('已暂停'), findsOneWidget);
    expect(find.text('继续下载'), findsOneWidget);
    expect(find.text('重新下载'), findsOneWidget);
    expect(find.textContaining('已保留 40 B / 100 B'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
