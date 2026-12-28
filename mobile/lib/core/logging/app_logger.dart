// 移动端本地诊断日志器：双文件轮转（上限 2MB）与严重错误离线待上报队列。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'log_redaction.dart';

export 'log_redaction.dart';

/// 移动端全局本地日志器：双文件轮转（1MB × 2 = 2MB 上限）+ 离线待上报队列。
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  static const String _activeFileName = 'mobile_logs.jsonl';
  static const String _rotatedFileName = 'mobile_logs.jsonl.1';
  static const String _pendingFileName = 'pending_log_uploads.jsonl';
  static const int _maxMemoryEntries = 300;
  static const int _maxPendingEntries = 100;

  Directory? _logDir;
  int _maxFileBytes = 1024 * 1024; // 单文件 1MB，双文件共 <= 2MB
  final List<LocalLogEntry> _memoryRing = <LocalLogEntry>[];
  Future<void> _writeChain = Future<void>.value();
  void Function()? _onPendingEnqueued;

  bool get isInitialized => _logDir != null;

  /// 注册待上报队列入队回调（供 [ClientLogReporter] 在联网时自动静默补发）。
  void setOnPendingEnqueued(void Function()? callback) {
    _onPendingEnqueued = callback;
  }

  /// 初始化日志目录并预热最近内存日志；单测可传入临时目录与更小轮转字节上限。
  Future<void> initialize({
    Directory? logDir,
    int maxFileBytes = 1024 * 1024,
  }) async {
    _maxFileBytes = maxFileBytes < 1024 ? 1024 : maxFileBytes;
    try {
      final base = logDir ?? await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(base.path, 'logs'));
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      _logDir = dir;
      final loaded = await readRecentEntries(limit: _maxMemoryEntries);
      _memoryRing
        ..clear()
        ..addAll(loaded.reversed);
    } catch (e) {
      debugPrint('[OneLedger] AppLogger init fallback to memory only: $e');
    }
  }

  /// 仅用于测试环境重置状态。
  void resetForTesting() {
    _logDir = null;
    _memoryRing.clear();
    _onPendingEnqueued = null;
  }

  void info(
    String message, {
    String category = 'client',
    String loggerName = 'mobile',
    String? requestId,
    Map<String, dynamic> context = const <String, dynamic>{},
    bool autoEnqueueUpload = false,
  }) =>
      log(
        level: 'INFO',
        category: category,
        loggerName: loggerName,
        message: message,
        requestId: requestId,
        context: context,
        autoEnqueueUpload: autoEnqueueUpload,
      );

  void warning(
    String message, {
    String category = 'client',
    String loggerName = 'mobile',
    String? requestId,
    Map<String, dynamic> context = const <String, dynamic>{},
    String? traceback,
    bool autoEnqueueUpload = false,
  }) =>
      log(
        level: 'WARNING',
        category: category,
        loggerName: loggerName,
        message: message,
        requestId: requestId,
        context: context,
        traceback: traceback,
        autoEnqueueUpload: autoEnqueueUpload,
      );

  void error(
    String message, {
    String category = 'client',
    String loggerName = 'mobile',
    String? requestId,
    Map<String, dynamic> context = const <String, dynamic>{},
    Object? error,
    StackTrace? stackTrace,
    bool autoEnqueueUpload = true,
  }) {
    final tb = stackTrace?.toString() ?? error?.toString();
    log(
      level: 'ERROR',
      category: category,
      loggerName: loggerName,
      message: message,
      requestId: requestId,
      context: context,
      traceback: tb,
      autoEnqueueUpload: autoEnqueueUpload,
    );
  }

  /// 写入一条脱敏诊断日志至内存环与双文件轮转磁盘，并按需加入离线待上报队列。
  void log({
    required String level,
    required String category,
    required String loggerName,
    required String message,
    String? requestId,
    Map<String, dynamic> context = const <String, dynamic>{},
    String? traceback,
    bool autoEnqueueUpload = false,
  }) {
    final normLevel = level.trim().toUpperCase();
    final cleanMsg = redactLogText(message);
    final truncatedMsg =
        cleanMsg.length > 3000 ? '${cleanMsg.substring(0, 3000)}...' : cleanMsg;
    String? cleanTb;
    if (traceback != null && traceback.trim().isNotEmpty) {
      final maskedTb = redactLogText(traceback);
      cleanTb = maskedTb.length > 12000
          ? '${maskedTb.substring(0, 12000)}...[truncated]'
          : maskedTb;
    }

    final entry = LocalLogEntry(
      occurredAt: DateTime.now().toUtc(),
      level: normLevel,
      category: category,
      loggerName: loggerName,
      requestId: requestId,
      message: truncatedMsg,
      context: context.isEmpty ? const <String, dynamic>{} : redactLogMap(context),
      traceback: cleanTb,
    );

    _memoryRing.add(entry);
    if (_memoryRing.length > _maxMemoryEntries) {
      _memoryRing.removeRange(0, _memoryRing.length - _maxMemoryEntries);
    }

    final dir = _logDir;
    if (dir == null) return;
    final line = '${jsonEncode(entry.toJson())}\n';
    final shouldQueue = autoEnqueueUpload;

    _writeChain = _writeChain.then((_) async {
      await _appendWithRotation(dir, line);
      if (shouldQueue) {
        await _appendPendingUpload(dir, line);
        _onPendingEnqueued?.call();
      }
    }).catchError((Object _) {
      // 落盘失败时静默吞掉，绝不反过来触发异常风暴。
    });
  }

  /// 等待全部挂起的异步文件写入落盘（供测试与一键导出前调用）。
  Future<void> flush() => _writeChain;

  Future<void> _appendWithRotation(Directory dir, String line) async {
    final activeFile = File(p.join(dir.path, _activeFileName));
    if (activeFile.existsSync()) {
      final size = await activeFile.length();
      if (size + line.length > _maxFileBytes) {
        final rotatedFile = File(p.join(dir.path, _rotatedFileName));
        if (rotatedFile.existsSync()) {
          await rotatedFile.delete();
        }
        await activeFile.rename(rotatedFile.path);
      }
    }
    await activeFile.writeAsString(line, mode: FileMode.append, flush: true);
  }

  Future<void> _appendPendingUpload(Directory dir, String line) async {
    final pendingFile = File(p.join(dir.path, _pendingFileName));
    final lines = <String>[];
    if (pendingFile.existsSync()) {
      lines.addAll(
        (await pendingFile.readAsLines()).where((l) => l.trim().isNotEmpty),
      );
    }
    lines.add(line.trim());
    if (lines.length > _maxPendingEntries) {
      lines.removeRange(0, lines.length - _maxPendingEntries);
    }
    await pendingFile.writeAsString('${lines.join('\n')}\n', flush: true);
  }

  /// 读取本机最近日志（按时间倒序返回）。
  Future<List<LocalLogEntry>> readRecentEntries({int limit = 200}) async {
    await flush();
    final dir = _logDir;
    if (dir == null) {
      return _memoryRing.reversed.take(limit).toList(growable: false);
    }
    final all = <LocalLogEntry>[];
    for (final name in <String>[_rotatedFileName, _activeFileName]) {
      final f = File(p.join(dir.path, name));
      if (!f.existsSync()) continue;
      final lines = await f.readAsLines();
      for (final raw in lines) {
        final trimmed = raw.trim();
        if (trimmed.isEmpty) continue;
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, dynamic>) {
            all.add(LocalLogEntry.fromJson(decoded));
          }
        } catch (_) {
          // 跳过被意外截断的残行。
        }
      }
    }
    return all.reversed.take(limit).toList(growable: false);
  }

  /// 读取待静默补传的严重错误队列。
  Future<List<LocalLogEntry>> readPendingUploads() async {
    await flush();
    final dir = _logDir;
    if (dir == null) return const <LocalLogEntry>[];
    final f = File(p.join(dir.path, _pendingFileName));
    if (!f.existsSync()) return const <LocalLogEntry>[];
    final items = <LocalLogEntry>[];
    for (final raw in await f.readAsLines()) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          items.add(LocalLogEntry.fromJson(decoded));
        }
      } catch (_) {}
    }
    return items;
  }

  /// 覆写或清空待静默补传队列（补发成功后调用）。
  Future<void> replacePendingUploads(List<LocalLogEntry> remaining) async {
    await flush();
    final dir = _logDir;
    if (dir == null) return;
    final f = File(p.join(dir.path, _pendingFileName));
    if (remaining.isEmpty) {
      if (f.existsSync()) await f.delete();
      return;
    }
    final content =
        '${remaining.map((e) => jsonEncode(e.toJson())).join('\n')}\n';
    await f.writeAsString(content, flush: true);
  }

  /// 将最近日志导出为脱敏纯文本，便于剪贴板复制排查。
  Future<String> exportAsPlainText({int limit = 200}) async {
    final entries = await readRecentEntries(limit: limit);
    if (entries.isEmpty) return '暂无本机诊断日志。';
    return entries.map((e) => e.formatPlainLine()).join('\n\n');
  }

  /// 清空本机轮转日志文件与内存缓冲（保留待上报错误队列直至发送完成）。
  Future<void> clearLocalLogs() async {
    await flush();
    _memoryRing.clear();
    final dir = _logDir;
    if (dir == null) return;
    for (final name in <String>[_activeFileName, _rotatedFileName]) {
      final f = File(p.join(dir.path, name));
      if (f.existsSync()) await f.delete();
    }
  }
}
