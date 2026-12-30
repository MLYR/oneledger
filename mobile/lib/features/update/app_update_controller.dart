// 应用内更新状态控制器：版本检查、断点续传/自动重连下载、SHA-256 校验与安装调起。
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/logging/app_logger.dart';
import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import '../shared/optical_state_widgets.dart';
import 'app_update_channel.dart';
import 'app_update_downloader.dart';
import 'app_update_models.dart';

/// 应用内更新状态控制器与 Riverpod Providers。
final appUpdatePlatformProvider = Provider<AppUpdatePlatform>((_) => MethodChannelAppUpdatePlatform());
final appUpdateTempDirProvider = Provider<Future<Directory> Function()>((_) => getTemporaryDirectory);
final appUpdateDownloaderProvider =
    Provider<AppUpdateDownloader>((ref) => AppUpdateDownloader(dio: ref.watch(apiDioProvider)));
final appUpdateControllerProvider =
    StateNotifierProvider<AppUpdateController, AppUpdateState>((ref) => AppUpdateController(
          dio: ref.watch(apiDioProvider),
          platform: ref.watch(appUpdatePlatformProvider),
          tempDirLoader: ref.watch(appUpdateTempDirProvider),
          downloader: ref.watch(appUpdateDownloaderProvider),
        ));

/// 应用内更新业务控制器。
class AppUpdateController extends StateNotifier<AppUpdateState> {
  AppUpdateController({
    required Dio dio,
    required AppUpdatePlatform platform,
    required Future<Directory> Function() tempDirLoader,
    AppUpdateDownloader? downloader,
  })  : _dio = dio,
        _platform = platform,
        _tempDirLoader = tempDirLoader,
        _downloader = downloader ?? AppUpdateDownloader(dio: dio),
        super(const AppUpdateState());

  final Dio _dio;
  final AppUpdatePlatform _platform;
  final Future<Directory> Function() _tempDirLoader;
  final AppUpdateDownloader _downloader;
  CancelToken? _cancelToken;

  /// 读取当前设备已安装的本地版本（幂等）。
  Future<LocalAppVersion> loadLocalVersion() async {
    if (state.local != null) return state.local!;
    final version = await _platform.getAppVersion();
    if (mounted) state = state.copyWith(local: version);
    return version;
  }

  /// 检查服务端 `/app/releases/latest` 是否有更高版本安装包并探测本地断点缓存。
  ///
  /// [silent] 为 `true` 时用于启动或切回前台自动检更：非 Android、本地版本无效、
  /// 已有下载/就绪态或遇到网络/404 异常时一律静默跳过，零弹窗干扰且不刷告警日志。
  Future<void> checkForUpdate({bool silent = false}) async {
    if (state.isBusy) return;
    if (silent) {
      if (!_platform.isAndroidSupported) return;
      if (state.status == AppUpdateStatus.readyToInstall ||
          state.status == AppUpdateStatus.paused ||
          state.status == AppUpdateStatus.permissionRequired) {
        return;
      }
    } else {
      state = state.copyWith(
        status: AppUpdateStatus.checking,
        clearInfoMessage: true,
        clearErrorMessage: true,
      );
    }
    try {
      final local = await loadLocalVersion();
      if (silent && local.versionCode <= 0) return;
      final resp = await _dio.get<Map<String, dynamic>>(
        '/app/releases/latest',
        queryParameters: const <String, dynamic>{'platform': 'android'},
      );
      final data = resp.data;
      if (data == null) {
        if (!silent) {
          state = state.copyWith(status: AppUpdateStatus.upToDate, local: local, infoMessage: '服务端暂未发布移动端更新包');
        }
        return;
      }
      final remote = MobileReleaseInfo.fromJson(data);
      if (remote.versionCode <= local.versionCode) {
        if (!silent || state.status != AppUpdateStatus.idle) {
          _applyRemoteReset(AppUpdateStatus.upToDate, local, remote, info: '当前已是最新版本');
        }
        return;
      }
      final tempDir = await _tempDirLoader();
      final cache = await _downloader.inspectCache(tempDir, remote);
      if (!mounted) return;
      if (cache.completedApkPath != null) {
        _applyRemoteReset(AppUpdateStatus.readyToInstall, local, remote,
            progress: 1, received: remote.fileSize, downloadedPath: cache.completedApkPath,
            info: '已检测到本地缓存安装包，可直接安装');
      } else if (cache.partialBytes > 0) {
        _applyRemoteReset(AppUpdateStatus.paused, local, remote,
            progress: _ratio(cache.partialBytes, remote.fileSize), received: cache.partialBytes,
            info: '检测到上次未完成下载（已保存 ${formatUpdateBytes(cache.partialBytes)}），可继续下载');
      } else {
        _applyRemoteReset(AppUpdateStatus.available, local, remote);
      }
    } on DioException catch (e) {
      if (silent) return;
      final apiErr = ApiException.fromDio(e);
      if (apiErr.statusCode == 404 || apiErr.code == 'RELEASE_NOT_FOUND') {
        state = state.copyWith(status: AppUpdateStatus.upToDate,
            infoMessage: '服务端暂未发布移动端更新包', clearErrorMessage: true);
        return;
      }
      _logWarn('检查应用更新失败：${apiErr.message}', requestId: apiErr.requestId);
      state = state.copyWith(status: AppUpdateStatus.error,
          errorMessage: formatFriendlyError(apiErr, fallback: '检查更新失败，请稍后重试'));
    } catch (e, st) {
      if (silent) return;
      _logError('检查应用更新异常：$e', e, st);
      state = state.copyWith(status: AppUpdateStatus.error,
          errorMessage: formatFriendlyError(e, fallback: '检查更新失败，请稍后重试'));
    }
  }

  /// 下载最新 APK（支持断点续传与弱网自动重连），完成后校验 SHA-256 并调起安装。
  Future<void> downloadAndInstall({bool forceRestart = false}) async {
    final remote = state.remote;
    if (remote == null || state.isBusy) return;
    if (!_platform.isAndroidSupported) {
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: '当前平台暂不支持应用内 APK 安装',
      );
      return;
    }

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    final startReceived = forceRestart ? 0 : state.receivedBytes;
    final startTotal = state.totalBytes > 0 ? state.totalBytes : remote.fileSize;
    state = state.copyWith(
      status: AppUpdateStatus.downloading,
      progress: forceRestart ? 0.0 : _ratio(startReceived, startTotal),
      receivedBytes: startReceived,
      totalBytes: startTotal,
      bytesPerSecond: 0,
      retryAttempt: 0,
      maxRetries: 0,
      clearDownloadedPath: true,
      clearInfoMessage: true,
      clearErrorMessage: true,
    );

    try {
      final tempDir = await _tempDirLoader();
      final targetPath = await _downloader.download(
        remote: remote,
        tempDir: tempDir,
        cancelToken: cancelToken,
        forceRestart: forceRestart,
        onProgress: (snapshot) {
          if (!mounted) return;
          final total = snapshot.totalBytes > 0 ? snapshot.totalBytes : remote.fileSize;
          state = state.copyWith(
            receivedBytes: snapshot.receivedBytes,
            totalBytes: total,
            progress: _ratio(snapshot.receivedBytes, total),
            bytesPerSecond: snapshot.bytesPerSecond,
            retryAttempt: snapshot.retryAttempt,
            maxRetries: snapshot.maxRetries,
          );
        },
      );
      _cancelToken = null;
      if (!mounted) return;
      state = state.copyWith(
        status: AppUpdateStatus.verifying,
        progress: 1,
        bytesPerSecond: 0,
        retryAttempt: 0,
        maxRetries: 0,
        downloadedPath: targetPath,
      );
      await installDownloadedApk();
    } on DownloadPausedException catch (e) {
      _cancelToken = null;
      if (!mounted) return;
      final total = e.totalBytes > 0 ? e.totalBytes : remote.fileSize;
      state = state.copyWith(
        status: AppUpdateStatus.paused,
        progress: _ratio(e.receivedBytes, total),
        receivedBytes: e.receivedBytes,
        totalBytes: total,
        bytesPerSecond: 0,
        retryAttempt: 0,
        maxRetries: 0,
        infoMessage: e.receivedBytes > 0
            ? '已暂停下载（已保留 ${formatUpdateBytes(e.receivedBytes)}），可随时继续'
            : '已暂停下载',
        clearErrorMessage: true,
      );
    } on ReleaseChangedException {
      _cancelToken = null;
      if (!mounted) return;
      await _refreshReleaseAfterChange();
    } on DioException catch (e) {
      _cancelToken = null;
      if (!mounted) return;
      final apiErr = ApiException.fromDio(e);
      _logWarn('安装包下载失败：${apiErr.message}', requestId: apiErr.requestId);
      await _enterErrorWithPartial(
          remote, formatFriendlyError(apiErr, fallback: '安装包下载失败，请稍后重试'));
    } catch (e, st) {
      _cancelToken = null;
      if (!mounted) return;
      _logError('安装包下载异常：$e', e, st);
      await _enterErrorWithPartial(
          remote, formatFriendlyError(e, fallback: '安装包下载失败，请稍后重试'));
    }
  }

  /// 暂停当前正在进行的下载（保留 `.part` 分片以便随时断点续传）。
  void pauseDownload() => _cancelToken?.cancel('user_paused');

  /// 兼容旧调用名：等同于暂停下载并保留已下载进度。
  void cancelDownload() => pauseDownload();

  /// 清理当前版本分片并从 0 字节重新下载。
  Future<void> restartDownload() => downloadAndInstall(forceRestart: true);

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
        await AppUpdateCacheStore.safeDelete(File(path));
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
  Future<void> openInstallPermissionSettings() => _platform.openInstallPermissionSettings();

  Future<void> _refreshReleaseAfterChange() async {
    state = state.copyWith(
      status: AppUpdateStatus.idle,
      progress: 0,
      receivedBytes: 0,
      bytesPerSecond: 0,
      retryAttempt: 0,
      maxRetries: 0,
      clearDownloadedPath: true,
      clearErrorMessage: true,
    );
    await checkForUpdate();
    if (!mounted) return;
    if (state.status == AppUpdateStatus.available) {
      state = state.copyWith(
        infoMessage: '服务端已发布新版本，已自动刷新版本信息',
        clearErrorMessage: true,
      );
    }
  }

  Future<void> _enterErrorWithPartial(MobileReleaseInfo remote, String baseMsg) async {
    var partial = state.receivedBytes;
    try {
      final tempDir = await _tempDirLoader();
      partial = (await _downloader.inspectCache(tempDir, remote)).partialBytes;
    } catch (_) {
      // 忽略读取磁盘进度失败。
    }
    if (!mounted) return;
    state = state.copyWith(
      status: AppUpdateStatus.error,
      progress: partial > 0 ? _ratio(partial, remote.fileSize) : 0.0,
      receivedBytes: partial,
      totalBytes: remote.fileSize,
      bytesPerSecond: 0,
      retryAttempt: 0,
      maxRetries: 0,
      errorMessage: partial > 0
          ? '$baseMsg（已保留 ${formatUpdateBytes(partial)}，点击继续下载即可续传）'
          : baseMsg,
    );
  }

  void _applyRemoteReset(
    AppUpdateStatus status,
    LocalAppVersion local,
    MobileReleaseInfo remote, {
    double progress = 0,
    int received = 0,
    String? downloadedPath,
    String? info,
  }) {
    state = state.copyWith(
      status: status,
      local: local,
      remote: remote,
      progress: progress,
      receivedBytes: received,
      totalBytes: remote.fileSize,
      bytesPerSecond: 0,
      retryAttempt: 0,
      maxRetries: 0,
      downloadedPath: downloadedPath,
      clearDownloadedPath: downloadedPath == null,
      infoMessage: info,
      clearInfoMessage: info == null,
      clearErrorMessage: true,
    );
  }

  void _logWarn(String msg, {String? requestId}) => AppLogger.instance.warning(
      msg, category: 'client', loggerName: 'mobile.app_update',
      requestId: requestId, autoEnqueueUpload: true);

  void _logError(String msg, Object err, StackTrace st) => AppLogger.instance.error(
      msg, category: 'client', loggerName: 'mobile.app_update', error: err, stackTrace: st);

  double _ratio(int received, int total) =>
      total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;

  @override
  void dispose() {
    _cancelToken?.cancel('disposed');
    super.dispose();
  }
}
