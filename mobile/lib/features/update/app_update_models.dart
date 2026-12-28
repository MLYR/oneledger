// 应用内自更新数据模型：本地版本、远端发版元信息与状态快照。

/// 当前设备上已安装的应用版本信息。
class LocalAppVersion {
  const LocalAppVersion({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;

  /// 便于界面展示的干净版本标签（如 `v0.1.6`；底层仍以 [versionCode] 比大小）。
  String get displayLabel => 'v$versionName';
}

/// 服务端 `/api/v1/app/releases/latest` 返回的发版清单。
class MobileReleaseInfo {
  const MobileReleaseInfo({
    required this.platform,
    required this.versionName,
    required this.versionCode,
    required this.fileName,
    required this.fileSize,
    required this.sha256,
    required this.changelog,
    required this.forceUpdate,
    required this.publishedAt,
    required this.downloadPath,
  });

  final String platform;
  final String versionName;
  final int versionCode;
  final String fileName;
  final int fileSize;
  final String sha256;
  final String changelog;
  final bool forceUpdate;
  final DateTime publishedAt;
  final String downloadPath;

  /// 将后端 JSON 反序列化为强类型发版信息。
  factory MobileReleaseInfo.fromJson(Map<String, dynamic> json) {
    return MobileReleaseInfo(
      platform: (json['platform'] ?? 'android').toString(),
      versionName: (json['version_name'] ?? '').toString(),
      versionCode: (json['version_code'] as num?)?.toInt() ?? 0,
      fileName: (json['file_name'] ?? '').toString(),
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      sha256: (json['sha256'] ?? '').toString().toLowerCase(),
      changelog: (json['changelog'] ?? '').toString(),
      forceUpdate: json['force_update'] == true,
      publishedAt: DateTime.tryParse((json['published_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      downloadPath: (json['download_path'] ?? '/app/releases/download').toString(),
    );
  }

  /// 便于界面展示的干净版本标签（如 `v0.1.6`；底层仍以 [versionCode] 判定更新）。
  String get displayLabel => 'v$versionName';

  /// 格式化安装包体积为可读字符串（MB / KB）。
  String get formattedSize => formatUpdateBytes(fileSize);

  /// 截取前 12 位 SHA-256 摘要用于界面核验展示。
  String get shortSha256 => sha256.length >= 12 ? sha256.substring(0, 12) : sha256;
}

/// 将字节数格式化为可读体积文案。
String formatUpdateBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}

/// 将下载速率格式化为可读字符串（MB/s / KB/s）。
String formatUpdateSpeed(int bytesPerSecond) {
  if (bytesPerSecond <= 0) return '';
  return '${formatUpdateBytes(bytesPerSecond)}/s';
}

/// 应用内更新状态机枚举。
enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  paused,
  verifying,
  permissionRequired,
  readyToInstall,
  error,
}

/// 原生拉起安装器结果枚举。
enum ApkInstallOutcome {
  launched,
  permissionRequired,
  unsupported,
}

/// 应用内更新不可变状态。
class AppUpdateState {
  const AppUpdateState({
    this.status = AppUpdateStatus.idle,
    this.local,
    this.remote,
    this.progress = 0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.bytesPerSecond = 0,
    this.retryAttempt = 0,
    this.maxRetries = 0,
    this.downloadedPath,
    this.infoMessage,
    this.errorMessage,
  });

  final AppUpdateStatus status;
  final LocalAppVersion? local;
  final MobileReleaseInfo? remote;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final int bytesPerSecond;
  final int retryAttempt;
  final int maxRetries;
  final String? downloadedPath;
  final String? infoMessage;
  final String? errorMessage;

  /// 当远端构建号严格大于本地构建号时判定存在新版本。
  bool get hasUpdate =>
      remote != null && local != null && remote!.versionCode > local!.versionCode;

  /// 是否处于弱网断流后的自动重连阶段。
  bool get isReconnecting =>
      status == AppUpdateStatus.downloading && retryAttempt > 0;

  /// 是否存在本地未完成分片，可用于断点续传。
  bool get hasPartialDownload =>
      receivedBytes > 0 && (downloadedPath == null || downloadedPath!.isEmpty);

  /// 格式化后的实时下载速率文案。
  String get formattedSpeed => formatUpdateSpeed(bytesPerSecond);

  /// 是否处于不可中断的检查/下载/校验阶段。
  bool get isBusy =>
      status == AppUpdateStatus.checking ||
      status == AppUpdateStatus.downloading ||
      status == AppUpdateStatus.verifying;

  AppUpdateState copyWith({
    AppUpdateStatus? status,
    LocalAppVersion? local,
    MobileReleaseInfo? remote,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    int? bytesPerSecond,
    int? retryAttempt,
    int? maxRetries,
    String? downloadedPath,
    bool clearDownloadedPath = false,
    String? infoMessage,
    bool clearInfoMessage = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return AppUpdateState(
      status: status ?? this.status,
      local: local ?? this.local,
      remote: remote ?? this.remote,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
      retryAttempt: retryAttempt ?? this.retryAttempt,
      maxRetries: maxRetries ?? this.maxRetries,
      downloadedPath:
          clearDownloadedPath ? null : (downloadedPath ?? this.downloadedPath),
      infoMessage: clearInfoMessage ? null : (infoMessage ?? this.infoMessage),
      errorMessage: clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
