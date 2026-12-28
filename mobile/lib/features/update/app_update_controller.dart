// 应用内更新状态控制器：版本检查、断点取消下载、SHA-256 校验与安装调起。
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/logging/app_logger.dart';
import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import '../shared/optical_state_widgets.dart';
import 'app_update_channel.dart';
import 'app_update_models.dart';

/// 原生更新桥接 Provider（测试中可覆写为 Fake 实现）。
final appUpdatePlatformProvider = Provider<AppUpdatePlatform>((ref) {
  return MethodChannelAppUpdatePlatform();
});

/// 更新包缓存目录获取函数 Provider（测试中可覆写为临时目录）。
final appUpdateTempDirProvider = Provider<Future<Directory> Function()>((ref) {
  return getTemporaryDirectory;
});

/// 全局应用更新控制器 Provider（不在构造函数内自动联网，避免影响无关测试）。
final appUpdateControllerProvider =
    StateNotifierProvider<AppUpdateController, AppUpdateState>((ref) {
  return AppUpdateController(
    dio: ref.watch(apiDioProvider),
    platform: ref.watch(appUpdatePlatformProvider),
    tempDirLoader: ref.watch(appUpdateTempDirProvider),
  );
});

/// 应用内更新业务控制器。
class AppUpdateController extends StateNotifier<AppUpdateState> {
  AppUpdateController({
    required Dio dio,
    required AppUpdatePlatform platform,
    required Future<Directory> Function() tempDirLoader,
  })  : _dio = dio,
        _platform = platform,
        _tempDirLoader = tempDirLoader,
        super(const AppUpdateState());

  final Dio _dio;
  final AppUpdatePlatform _platform;
  final Future<Directory> Function() _tempDirLoader;
  CancelToken? _cancelToken;

  /// 读取当前设备已安装的本地版本（幂等）。
  Future<LocalAppVersion> loadLocalVersion() async {
    if (state.local != null) return state.local!;
    final version = await _platform.getAppVersion();
    if (mounted) {
      state = state.copyWith(local: version);
    }
    return version;
  }

  /// 检查服务端 `/app/releases/latest` 是否有更高版本安装包。
  Future<void> checkForUpdate() async {
    if (state.isBusy) return;
    state = state.copyWith(
      status: AppUpdateStatus.checking,
      clearInfoMessage: true,
      clearErrorMessage: true,
    );
    try {
      final local = await loadLocalVersion();
      final resp = await _dio.get<Map<String, dynamic>>(
        '/app/releases/latest',
        queryParameters: const <String, dynamic>{'platform': 'android'},
      );
      final data = resp.data;
      if (data == null) {
        state = state.copyWith(
          status: AppUpdateStatus.upToDate,
          local: local,
          infoMessage: '服务端暂未发布移动端更新包',
        );
        return;
      }
      final remote = MobileReleaseInfo.fromJson(data);
      final hasNew = remote.versionCode > local.versionCode;
      state = state.copyWith(
        status: hasNew ? AppUpdateStatus.available : AppUpdateStatus.upToDate,
        local: local,
        remote: remote,
        progress: 0,
        receivedBytes: 0,
        totalBytes: remote.fileSize,
        clearDownloadedPath: true,
        infoMessage: hasNew ? null : '当前已是最新版本',
        clearErrorMessage: true,
      );
    } on DioException catch (e) {
      final apiErr = ApiException.fromDio(e);
      if (apiErr.statusCode == 404 || apiErr.code == 'RELEASE_NOT_FOUND') {
        state = state.copyWith(
          status: AppUpdateStatus.upToDate,
          infoMessage: '服务端暂未发布移动端更新包',
          clearErrorMessage: true,
        );
        return;
      }
      AppLogger.instance.warning(
        '检查应用更新失败：${apiErr.message}',
        category: 'client',
        loggerName: 'mobile.app_update',
        requestId: apiErr.requestId,
        autoEnqueueUpload: true,
      );
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: formatFriendlyError(apiErr, fallback: '检查更新失败，请稍后重试'),
      );
    } catch (e, st) {
      AppLogger.instance.error(
        '检查应用更新异常：$e',
        category: 'client',
        loggerName: 'mobile.app_update',
        error: e,
        stackTrace: st,
      );
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: formatFriendlyError(e, fallback: '检查更新失败，请稍后重试'),
      );
    }
  }

  /// 下载最新 APK 至应用缓存 `updates/` 目录，并自动校验 SHA-256 后调起安装。
  Future<void> downloadAndInstall() async {
    final remote = state.remote;
    if (remote == null || state.isBusy) return;
    if (!_platform.isAndroidSupported) {
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: '当前平台暂不支持应用内 APK 安装',
      );
      return;
    }

    File? partFile;
    try {
      final tempDir = await _tempDirLoader();
      final updatesDir = Directory(p.join(tempDir.path, 'updates'));
      if (!updatesDir.existsSync()) {
        await updatesDir.create(recursive: true);
      }
      await _cleanOldFiles(updatesDir);

      final safeName = p.basename(remote.fileName);
      final targetPath = p.join(updatesDir.path, safeName);
      final partPath = '$targetPath.part';
      partFile = File(partPath);
      final cancelToken = CancelToken();
      _cancelToken = cancelToken;

      state = state.copyWith(
        status: AppUpdateStatus.downloading,
        progress: 0,
        receivedBytes: 0,
        totalBytes: remote.fileSize,
        clearDownloadedPath: true,
        clearInfoMessage: true,
        clearErrorMessage: true,
      );

      await _dio.download(
        remote.downloadPath,
        partPath,
        queryParameters: <String, dynamic>{'platform': remote.platform},
        cancelToken: cancelToken,
        // APK 体积约 70MB，覆盖默认 15s 读取超时以防弱网下载中断。
        options: Options(receiveTimeout: const Duration(minutes: 5)),
        onReceiveProgress: (received, total) {
          if (!mounted) return;
          final effectiveTotal = total > 0 ? total : remote.fileSize;
          final ratio = effectiveTotal > 0
              ? (received / effectiveTotal).clamp(0.0, 1.0)
              : 0.0;
          state = state.copyWith(
            receivedBytes: received,
            totalBytes: effectiveTotal,
            progress: ratio,
          );
        },
      );

      final targetFile = File(targetPath);
      if (targetFile.existsSync()) {
        await targetFile.delete();
      }
      await partFile.rename(targetPath);
      _cancelToken = null;

      state = state.copyWith(
        status: AppUpdateStatus.verifying,
        progress: 1,
        downloadedPath: targetPath,
      );
      await installDownloadedApk();
    } on DioException catch (e) {
      _cancelToken = null;
      await _safeDelete(partFile);
      if (CancelToken.isCancel(e)) {
        state = state.copyWith(
          status: AppUpdateStatus.available,
          progress: 0,
          receivedBytes: 0,
          infoMessage: '已取消下载',
          clearErrorMessage: true,
        );
        return;
      }
      final apiErr = ApiException.fromDio(e);
      AppLogger.instance.warning(
        '安装包下载失败：${apiErr.message}',
        category: 'client',
        loggerName: 'mobile.app_update',
        requestId: apiErr.requestId,
        autoEnqueueUpload: true,
      );
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: formatFriendlyError(apiErr, fallback: '安装包下载失败，请稍后重试'),
      );
    } catch (e, st) {
      _cancelToken = null;
      await _safeDelete(partFile);
      AppLogger.instance.error(
        '安装包下载异常：$e',
        category: 'client',
        loggerName: 'mobile.app_update',
        error: e,
        stackTrace: st,
      );
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: formatFriendlyError(e, fallback: '安装包下载失败，请稍后重试'),
      );
    }
  }

  /// 取消当前正在进行的 APK 下载。
  void cancelDownload() {
    _cancelToken?.cancel('user_cancelled');
  }

  /// 使用已下载的安装包触发原生 SHA-256 校验与系统安装器。
  Future<void> installDownloadedApk() async {
    final remote = state.remote;
    final path = state.downloadedPath;
    if (remote == null || path == null || path.isEmpty) return;

    state = state.copyWith(
      status: AppUpdateStatus.verifying,
      clearInfoMessage: true,
      clearErrorMessage: true,
    );
    try {
      final outcome = await _platform.installApk(
        filePath: path,
        expectedSha256: remote.sha256,
      );
      if (!mounted) return;
      switch (outcome) {
        case ApkInstallOutcome.launched:
          state = state.copyWith(
            status: AppUpdateStatus.readyToInstall,
            infoMessage: '已调起系统安装器，请在系统弹窗中确认更新',
          );
        case ApkInstallOutcome.permissionRequired:
          state = state.copyWith(
            status: AppUpdateStatus.permissionRequired,
            infoMessage: '请先开启「安装未知应用」权限，返回后点击立即安装',
          );
        case ApkInstallOutcome.unsupported:
          state = state.copyWith(
            status: AppUpdateStatus.error,
            errorMessage: '当前设备暂不支持调起系统安装器',
          );
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'SHA256_MISMATCH') {
        await _safeDelete(File(path));
        state = state.copyWith(
          status: AppUpdateStatus.error,
          clearDownloadedPath: true,
          errorMessage: '安装包 SHA-256 校验失败，请重新下载',
        );
        return;
      }
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : '调起系统安装器失败，请稍后重试',
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: '调起系统安装器失败，请稍后重试',
      );
    }
  }

  /// 打开 Android「安装未知应用」系统授权设置页。
  Future<void> openInstallPermissionSettings() async {
    await _platform.openInstallPermissionSettings();
  }

  Future<void> _cleanOldFiles(Directory dir) async {
    if (!dir.existsSync()) return;
    await for (final entity in dir.list()) {
      if (entity is File &&
          (entity.path.endsWith('.apk') || entity.path.endsWith('.part'))) {
        await _safeDelete(entity);
      }
    }
  }

  Future<void> _safeDelete(File? file) async {
    if (file == null) return;
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // 忽略清理临时文件失败，避免覆盖主异常状态。
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel('disposed');
    super.dispose();
  }
}
