// 应用内更新断点续传下载器：支持 HTTP Range、If-Range 版本校验、自动重连与限频测速。
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'app_update_cache.dart';
import 'app_update_models.dart';

export 'app_update_cache.dart';

class _TruncatedStreamException implements Exception {
  const _TruncatedStreamException(this.received, this.expected);

  final int received;
  final int expected;
}

/// APK 断点续传与弱网自动重连下载器。
class AppUpdateDownloader {
  AppUpdateDownloader({
    required Dio dio,
    this.chunkTimeout = const Duration(seconds: 20),
    this.maxRetries = 4,
    this.maxTotalReconnects = 12,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 6),
    ],
    this.progressEmitInterval = const Duration(milliseconds: 180),
  }) : _dio = dio;

  final Dio _dio;
  final Duration chunkTimeout;
  final int maxRetries;
  final int maxTotalReconnects;
  final List<Duration> retryDelays;
  final Duration progressEmitInterval;

  static final RegExp _contentRangeRe =
      RegExp(r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$', caseSensitive: false);

  /// 兼容静态入口：构造更新目录与版本隔离路径。
  static ({
    Directory updatesDir,
    String apkName,
    String partName,
    File apkFile,
    File partFile,
  }) resolvePaths(Directory tempDir, MobileReleaseInfo remote) =>
      AppUpdateCacheStore.resolvePaths(tempDir, remote);

  /// 探测本地是否已有同版本的完整 APK 或可续传 `.part` 分片。
  Future<LocalUpdateCache> inspectCache(
    Directory tempDir,
    MobileReleaseInfo remote,
  ) =>
      AppUpdateCacheStore.inspectCache(tempDir, remote);

  /// 流式下载 APK（支持 `Range`/`If-Range` 续传、分片卡死超时与自动退避重连）。
  Future<String> download({
    required MobileReleaseInfo remote,
    required Directory tempDir,
    required CancelToken cancelToken,
    bool forceRestart = false,
    void Function(DownloadProgressSnapshot snapshot)? onProgress,
  }) async {
    final paths = AppUpdateCacheStore.resolvePaths(tempDir, remote);
    if (!paths.updatesDir.existsSync()) {
      await paths.updatesDir.create(recursive: true);
    }
    await AppUpdateCacheStore.pruneStaleFiles(
      paths.updatesDir,
      keepApkName: paths.apkName,
      keepPartName: paths.partName,
    );

    if (forceRestart) {
      await AppUpdateCacheStore.safeDelete(paths.apkFile);
      await AppUpdateCacheStore.safeDelete(paths.partFile);
    } else if (paths.apkFile.existsSync()) {
      final existingLen = await paths.apkFile.length();
      if (remote.fileSize > 0 && existingLen == remote.fileSize) {
        onProgress?.call(
          DownloadProgressSnapshot(
            receivedBytes: existingLen,
            totalBytes: remote.fileSize,
            bytesPerSecond: 0,
          ),
        );
        return paths.apkFile.path;
      }
    }

    var consecutiveRetries = 0;
    var totalReconnects = 0;
    var resetCount = 0;
    var knownTotal = remote.fileSize;
    var latestReceived = paths.partFile.existsSync() ? await paths.partFile.length() : 0;

    while (true) {
      if (cancelToken.isCancelled) {
        throw DownloadPausedException(receivedBytes: latestReceived, totalBytes: knownTotal);
      }

      var offset = paths.partFile.existsSync() ? await paths.partFile.length() : 0;
      if (remote.fileSize > 0 && offset > remote.fileSize) {
        await AppUpdateCacheStore.safeDelete(paths.partFile);
        offset = 0;
      }
      if (remote.fileSize > 0 && offset == remote.fileSize) break;
      latestReceived = offset;

      final attemptToken = CancelToken();
      var attemptFinished = false;
      cancelToken.whenCancel.then((_) {
        if (!attemptFinished && !attemptToken.isCancelled) {
          attemptToken.cancel('user_paused');
        }
      });

      final headers = <String, dynamic>{
        'Accept': 'application/vnd.android.package-archive, */*',
        if (offset > 0) 'Range': 'bytes=$offset-',
        if (offset > 0 && remote.sha256.isNotEmpty) 'If-Range': '"${remote.sha256}"',
      };

      try {
        final response = await _dio.get<ResponseBody>(
          remote.downloadPath,
          queryParameters: <String, dynamic>{'platform': remote.platform},
          cancelToken: attemptToken,
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: chunkTimeout,
            headers: headers,
            // 长耗时文件下载跳过诊断慢请求拦截器，避免误报弱网告警。
            extra: const <String, dynamic>{'skipDiagnosticLog': true},
            // 仅放行 200/206/416，其余 401/403/5xx 正常进入 Dio 鉴权续期与异常处理。
            validateStatus: (code) =>
                code != null && (code == 200 || code == 206 || code == 416),
          ),
        );

        final statusCode = response.statusCode ?? 200;
        final responseBody = response.data;
        if (statusCode == 416) {
          if (remote.fileSize > 0 && offset >= remote.fileSize) break;
          if (resetCount < 1) {
            resetCount += 1;
            await AppUpdateCacheStore.safeDelete(paths.partFile);
            latestReceived = 0;
            continue;
          }
          throw StateError('安装包续传区间失效，请重新下载');
        }

        // 若响应携带版本摘要且与当前清单不一致，立即中止并触发外层刷新最新版本。
        final headerSha = response.headers.value('x-release-sha256')?.trim().toLowerCase();
        if (headerSha != null &&
            headerSha.isNotEmpty &&
            remote.sha256.isNotEmpty &&
            headerSha != remote.sha256) {
          await _discardStream(responseBody);
          await AppUpdateCacheStore.safeDelete(paths.partFile);
          throw const ReleaseChangedException();
        }
        if (responseBody == null) throw const _TruncatedStreamException(0, 1);

        final setup = _prepareWriteTarget(statusCode, response, offset, knownTotal);
        if (setup == null) {
          await _discardStream(responseBody);
          if (resetCount < 1) {
            resetCount += 1;
            await AppUpdateCacheStore.safeDelete(paths.partFile);
            latestReceived = 0;
            continue;
          }
          throw StateError('服务端返回的续传区间不匹配，请重新下载');
        }
        knownTotal = setup.knownTotal;
        latestReceived = setup.startReceived;

        final received = await _pumpStreamToFile(
          partFile: paths.partFile,
          writeMode: setup.mode,
          startReceived: setup.startReceived,
          knownTotal: knownTotal,
          body: responseBody,
          cancelToken: cancelToken,
          onFirstChunk: () => consecutiveRetries = 0,
          onProgress: onProgress,
        );
        latestReceived = received;
        if (knownTotal > 0 && received < knownTotal) {
          throw _TruncatedStreamException(received, knownTotal);
        }
        break;
      } on DownloadPausedException {
        rethrow;
      } on ReleaseChangedException {
        rethrow;
      } catch (err) {
        if (cancelToken.isCancelled) {
          throw DownloadPausedException(receivedBytes: latestReceived, totalBytes: knownTotal);
        }
        final canRetry = _isRetryableError(err) &&
            consecutiveRetries < maxRetries &&
            totalReconnects < maxTotalReconnects;
        if (!canRetry) rethrow;
        consecutiveRetries += 1;
        totalReconnects += 1;
        onProgress?.call(
          DownloadProgressSnapshot(
            receivedBytes: latestReceived,
            totalBytes: knownTotal,
            bytesPerSecond: 0,
            retryAttempt: consecutiveRetries,
            maxRetries: maxRetries,
          ),
        );
        final aborted = await _waitInterruptible(_retryDelayFor(consecutiveRetries), cancelToken);
        if (aborted) {
          throw DownloadPausedException(receivedBytes: latestReceived, totalBytes: knownTotal);
        }
      } finally {
        attemptFinished = true;
      }
    }

    if (paths.apkFile.existsSync()) await paths.apkFile.delete();
    await paths.partFile.rename(paths.apkFile.path);
    final finalSize = await paths.apkFile.length();
    onProgress?.call(
      DownloadProgressSnapshot(
        receivedBytes: finalSize,
        totalBytes: finalSize > 0 ? finalSize : knownTotal,
        bytesPerSecond: 0,
      ),
    );
    return paths.apkFile.path;
  }

  ({FileMode mode, int startReceived, int knownTotal})? _prepareWriteTarget(
    int statusCode,
    Response<ResponseBody> response,
    int offset,
    int currentTotal,
  ) {
    if (statusCode == 206) {
      final contentRange = response.headers.value('content-range')?.trim() ?? '';
      final match = _contentRangeRe.firstMatch(contentRange);
      final rangeStart = match != null ? int.tryParse(match.group(1)!) : null;
      if (rangeStart == null || rangeStart != offset) return null;
      final rangeTotalStr = match?.group(3);
      final parsedTotal = rangeTotalStr != null && rangeTotalStr != '*'
          ? int.tryParse(rangeTotalStr)
          : null;
      return (
        mode: FileMode.append,
        startReceived: offset,
        knownTotal: (parsedTotal != null && parsedTotal > 0) ? parsedTotal : currentTotal,
      );
    }
    // 200 OK：服务端忽略 Range 或 If-Range 失效，从 0 覆写避免双倍拼接。
    final contentLen = int.tryParse(response.headers.value(Headers.contentLengthHeader) ?? '');
    return (
      mode: FileMode.write,
      startReceived: 0,
      knownTotal: (contentLen != null && contentLen > 0) ? contentLen : currentTotal,
    );
  }

  Future<int> _pumpStreamToFile({
    required File partFile,
    required FileMode writeMode,
    required int startReceived,
    required int knownTotal,
    required ResponseBody body,
    required CancelToken cancelToken,
    required void Function() onFirstChunk,
    void Function(DownloadProgressSnapshot snapshot)? onProgress,
  }) async {
    final raf = await partFile.open(mode: writeMode);
    final iterator = StreamIterator<Uint8List>(body.stream);
    final speedWatch = Stopwatch()..start();
    final emitWatch = Stopwatch()..start();
    var currentReceived = startReceived;
    var windowBytes = 0;
    var smoothedSpeed = 0;
    var receivedAny = false;

    try {
      onProgress?.call(
        DownloadProgressSnapshot(
          receivedBytes: currentReceived,
          totalBytes: knownTotal,
          bytesPerSecond: 0,
        ),
      );
      while (true) {
        final hasNext = await iterator.moveNext().timeout(chunkTimeout);
        if (!hasNext) break;
        if (cancelToken.isCancelled) {
          throw DownloadPausedException(receivedBytes: currentReceived, totalBytes: knownTotal);
        }
        final chunk = iterator.current;
        if (chunk.isEmpty) continue;
        await raf.writeFrom(chunk);
        currentReceived += chunk.length;
        windowBytes += chunk.length;
        if (!receivedAny) {
          receivedAny = true;
          onFirstChunk();
        }
        final elapsedMs = speedWatch.elapsedMilliseconds;
        if (elapsedMs >= 500) {
          final instant = (windowBytes * 1000 / elapsedMs).round();
          smoothedSpeed = smoothedSpeed <= 0
              ? instant
              : (smoothedSpeed * 0.65 + instant * 0.35).round();
          windowBytes = 0;
          speedWatch.reset();
        }
        if (emitWatch.elapsed >= progressEmitInterval) {
          emitWatch.reset();
          onProgress?.call(
            DownloadProgressSnapshot(
              receivedBytes: currentReceived,
              totalBytes: knownTotal,
              bytesPerSecond: smoothedSpeed,
            ),
          );
        }
      }
      return currentReceived;
    } finally {
      await iterator.cancel().catchError((_) {});
      await raf.flush();
      await raf.close();
    }
  }

  Duration _retryDelayFor(int attempt) {
    if (retryDelays.isEmpty) return Duration.zero;
    final idx = (attempt - 1).clamp(0, retryDelays.length - 1);
    return retryDelays[idx];
  }

  bool _isRetryableError(Object err) {
    if (err is TimeoutException ||
        err is _TruncatedStreamException ||
        err is SocketException ||
        err is HttpException ||
        err is TlsException) {
      return true;
    }
    if (err is DioException) {
      final status = err.response?.statusCode;
      if (status != null) {
        return status == 408 || status == 429 || status == 502 || status == 503 || status == 504;
      }
      return err.type == DioExceptionType.connectionTimeout ||
          err.type == DioExceptionType.receiveTimeout ||
          err.type == DioExceptionType.sendTimeout ||
          err.type == DioExceptionType.connectionError ||
          err.type == DioExceptionType.unknown;
    }
    return false;
  }

  Future<bool> _waitInterruptible(Duration delay, CancelToken cancelToken) async {
    if (cancelToken.isCancelled) return true;
    if (delay <= Duration.zero) return cancelToken.isCancelled;
    final completer = Completer<bool>();
    final timer = Timer(delay, () {
      if (!completer.isCompleted) completer.complete(false);
    });
    cancelToken.whenCancel.then((_) {
      timer.cancel();
      if (!completer.isCompleted) completer.complete(true);
    });
    return completer.future;
  }

  Future<void> _discardStream(ResponseBody? body) async {
    if (body == null) return;
    try {
      final sub = body.stream.listen((_) {});
      await sub.cancel();
    } catch (_) {
      // 忽略释放废弃响应流时的错误。
    }
  }
}
