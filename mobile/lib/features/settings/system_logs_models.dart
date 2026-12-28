// 服务端系统日志与诊断摘要数据模型（对齐 `/api/v1/admin/logs*` 契约）。

/// 单条服务端系统日志条目。
class SystemLogItemData {
  const SystemLogItemData({
    required this.id,
    required this.createdAt,
    required this.level,
    required this.source,
    required this.category,
    required this.loggerName,
    required this.message,
    this.requestId,
    this.context = const <String, dynamic>{},
    this.traceback,
  });

  final String id;
  final DateTime createdAt;
  final String level;
  final String source;
  final String category;
  final String loggerName;
  final String? requestId;
  final String message;
  final Map<String, dynamic> context;
  final String? traceback;

  factory SystemLogItemData.fromJson(Map<String, dynamic> json) {
    final rawCtx = json['context'];
    return SystemLogItemData(
      id: json['id']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      level: (json['level']?.toString() ?? 'INFO').toUpperCase(),
      source: json['source']?.toString() ?? 'backend',
      category: json['category']?.toString() ?? 'exception',
      loggerName: json['logger_name']?.toString() ?? '',
      requestId: json['request_id']?.toString(),
      message: json['message']?.toString() ?? '',
      context: rawCtx is Map<String, dynamic>
          ? rawCtx
          : const <String, dynamic>{},
      traceback: json['traceback']?.toString(),
    );
  }
}

/// 服务端系统日志分页响应。
class SystemLogPageData {
  const SystemLogPageData({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<SystemLogItemData> items;
  final int total;
  final int page;
  final int pageSize;

  factory SystemLogPageData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const <dynamic>[];
    return SystemLogPageData(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(SystemLogItemData.fromJson)
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['page_size'] as num?)?.toInt() ?? 30,
    );
  }
}

/// 最近定时任务执行状态摘要项。
class RecentJobStatusData {
  const RecentJobStatusData({
    required this.jobId,
    required this.status,
    required this.level,
    required this.message,
    required this.ranAt,
    this.durationMs,
  });

  final String jobId;
  final String status;
  final String level;
  final double? durationMs;
  final String message;
  final DateTime ranAt;

  factory RecentJobStatusData.fromJson(Map<String, dynamic> json) {
    return RecentJobStatusData(
      jobId: json['job_id']?.toString() ?? 'unknown',
      status: json['status']?.toString() ?? 'success',
      level: (json['level']?.toString() ?? 'INFO').toUpperCase(),
      durationMs: (json['duration_ms'] as num?)?.toDouble(),
      message: json['message']?.toString() ?? '',
      ranAt: DateTime.tryParse(json['ran_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// 服务端日志健康摘要（用于设置页红点与诊断页状态卡）。
class SystemLogsSummaryData {
  const SystemLogsSummaryData({
    required this.unreadErrors24h,
    required this.errors24h,
    required this.warnings24h,
    required this.baseLevel,
    required this.effectiveLevel,
    required this.debugEnabled,
    required this.debugRemainingSeconds,
    required this.recentJobs,
    this.acknowledgedAt,
    this.debugExpiresAt,
  });

  final int unreadErrors24h;
  final int errors24h;
  final int warnings24h;
  final DateTime? acknowledgedAt;
  final String baseLevel;
  final String effectiveLevel;
  final bool debugEnabled;
  final DateTime? debugExpiresAt;
  final int debugRemainingSeconds;
  final List<RecentJobStatusData> recentJobs;

  factory SystemLogsSummaryData.fromJson(Map<String, dynamic> json) {
    final jobsRaw = json['recent_jobs'] as List<dynamic>? ?? const <dynamic>[];
    return SystemLogsSummaryData(
      unreadErrors24h: (json['unread_errors_24h'] as num?)?.toInt() ?? 0,
      errors24h: (json['errors_24h'] as num?)?.toInt() ?? 0,
      warnings24h: (json['warnings_24h'] as num?)?.toInt() ?? 0,
      acknowledgedAt: json['acknowledged_at'] != null
          ? DateTime.tryParse(json['acknowledged_at'].toString())
          : null,
      baseLevel: json['base_level']?.toString() ?? 'INFO',
      effectiveLevel: json['effective_level']?.toString() ?? 'INFO',
      debugEnabled: json['debug_enabled'] == true,
      debugExpiresAt: json['debug_expires_at'] != null
          ? DateTime.tryParse(json['debug_expires_at'].toString())
          : null,
      debugRemainingSeconds:
          (json['debug_remaining_seconds'] as num?)?.toInt() ?? 0,
      recentJobs: jobsRaw
          .whereType<Map<String, dynamic>>()
          .map(RecentJobStatusData.fromJson)
          .toList(growable: false),
    );
  }
}
