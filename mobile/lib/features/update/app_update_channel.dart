// 应用内更新平台抽象与 Android MethodChannel 实现（兼容非 Android/测试环境）。
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_update_models.dart';

/// 平台原生能力接口，便于在单元测试中替换为内存桩实现。
abstract class AppUpdatePlatform {
  bool get isAndroidSupported;

  Future<LocalAppVersion> getAppVersion();

  Future<bool> canRequestPackageInstalls();

  Future<bool> openInstallPermissionSettings();

  Future<ApkInstallOutcome> installApk({
    required String filePath,
    required String expectedSha256,
  });
}

/// 基于 `com.oneledger/app_update` 通道的 Android 原生实现。
class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  MethodChannelAppUpdatePlatform({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.oneledger/app_update';
  final MethodChannel _channel;

  @override
  bool get isAndroidSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<LocalAppVersion> getAppVersion() async {
    if (!isAndroidSupported) {
      return const LocalAppVersion(versionName: '0.0.0', versionCode: 0);
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      return LocalAppVersion(
        versionName: (raw?['versionName'] ?? '0.0.0').toString(),
        versionCode: (raw?['versionCode'] as num?)?.toInt() ?? 0,
      );
    } on MissingPluginException {
      return const LocalAppVersion(versionName: '0.0.0', versionCode: 0);
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!isAndroidSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    if (!isAndroidSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('openInstallPermissionSettings') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<ApkInstallOutcome> installApk({
    required String filePath,
    required String expectedSha256,
  }) async {
    if (!isAndroidSupported) return ApkInstallOutcome.unsupported;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'installApk',
        <String, dynamic>{
          'filePath': filePath,
          'expectedSha256': expectedSha256,
        },
      );
      final status = raw?['status']?.toString();
      if (status == 'permission_required') {
        return ApkInstallOutcome.permissionRequired;
      }
      if (status == 'launched') {
        return ApkInstallOutcome.launched;
      }
      return ApkInstallOutcome.unsupported;
    } on MissingPluginException {
      return ApkInstallOutcome.unsupported;
    }
  }
}
