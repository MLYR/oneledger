// 应用内更新缓存路径、状态快照与下载异常模型（与下载器主循环解耦）。
import 'dart:io';

import 'package:path/path.dart' as p;

import 'app_update_models.dart';

/// 本地更新缓存探测结果（完整 APK 或未完成 `.part` 分片）。
class LocalUpdateCache {
  const LocalUpdateCache({
    this.completedApkPath,
    this.partialBytes = 0,
  });

  final String? completedApkPath;
  final int partialBytes;
}

/// 节流后的下载进度与速率快照。
class DownloadProgressSnapshot {
  const DownloadProgressSnapshot({
    required this.receivedBytes,
    required this.totalBytes,
    required this.bytesPerSecond,
    this.retryAttempt = 0,
    this.maxRetries = 0,
  });

  final int receivedBytes;
  final int totalBytes;
  final int bytesPerSecond;
  final int retryAttempt;
  final int maxRetries;
}

/// 用户主动暂停或离开页面中断下载（已落盘 `.part` 保留待续传）。
class DownloadPausedException implements Exception {
  const DownloadPausedException({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;
  final int totalBytes;
}

/// 服务端在下载期间切换为更高版本安装包，需中止并刷新版本清单。
class ReleaseChangedException implements Exception {
  const ReleaseChangedException();
}

/// 更新缓存目录与版本隔离分片文件名工具。
class AppUpdateCacheStore {
  const AppUpdateCacheStore._();

  /// 构造更新目录、最终 APK 与绑定摘要前缀的分片文件名（防跨版本串包）。
  static ({
    Directory updatesDir,
    String apkName,
    String partName,
    File apkFile,
    File partFile,
  }) resolvePaths(Directory tempDir, MobileReleaseInfo remote) {
    final updatesDir = Directory(p.join(tempDir.path, 'updates'));
    final apkName = p.basename(remote.fileName);
    final partName = '$apkName.${remote.shortSha256}.part';
    final apkFile = File(p.join(updatesDir.path, apkName));
    final partFile = File(p.join(updatesDir.path, partName));
    return (
      updatesDir: updatesDir,
      apkName: apkName,
      partName: partName,
      apkFile: apkFile,
      partFile: partFile,
    );
  }

  /// 探测本地是否已有同版本的完整 APK 或可续传 `.part` 分片。
  static Future<LocalUpdateCache> inspectCache(
    Directory tempDir,
    MobileReleaseInfo remote,
  ) async {
    final paths = resolvePaths(tempDir, remote);
    if (!paths.updatesDir.existsSync()) {
      return const LocalUpdateCache();
    }
    if (paths.apkFile.existsSync()) {
      final apkLen = paths.apkFile.lengthSync();
      if (remote.fileSize > 0 && apkLen == remote.fileSize) {
        return LocalUpdateCache(completedApkPath: paths.apkFile.path);
      }
    }
    if (paths.partFile.existsSync()) {
      final partLen = paths.partFile.lengthSync();
      if (partLen > 0 && (remote.fileSize <= 0 || partLen <= remote.fileSize)) {
        return LocalUpdateCache(partialBytes: partLen);
      }
      // 异常超长分片直接清理，避免续传时不断触发 416。
      await safeDelete(paths.partFile);
    }
    return const LocalUpdateCache();
  }

  /// 仅清理其他历史版本残留的 `.apk` / `.part`，保护当前版本续传进度。
  static Future<void> pruneStaleFiles(
    Directory updatesDir, {
    required String keepApkName,
    required String keepPartName,
  }) async {
    if (!updatesDir.existsSync()) return;
    await for (final entity in updatesDir.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name == keepApkName || name == keepPartName) continue;
      if (name.endsWith('.apk') || name.endsWith('.part')) {
        await safeDelete(entity);
      }
    }
  }

  /// 安全删除临时文件，忽略 I/O 错误避免覆盖主异常状态。
  static Future<void> safeDelete(File? file) async {
    if (file == null) return;
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // 忽略清理失败。
    }
  }
}
