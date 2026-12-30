import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import 'auto_bookkeeping_models.dart';

/// Android 自动记账原生通道桥接封装（非 Android 或测试环境优雅降级）。
class AutoBookkeepingBridge {
  AutoBookkeepingBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    bool? isAndroidOverride,
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.oneledger/auto_bookkeeping'),
        _eventChannel = eventChannel ??
            const EventChannel('com.oneledger/auto_bookkeeping/events'),
        _isAndroidOverride = isAndroidOverride;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final bool? _isAndroidOverride;

  bool get isSupported =>
      _isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  Stream<Map<Object?, Object?>> get rawEvents {
    if (!isSupported) return const Stream<Map<Object?, Object?>>.empty();
    return _eventChannel
        .receiveBroadcastStream()
        .where((item) => item is Map<Object?, Object?>)
        .cast<Map<Object?, Object?>>();
  }

  Future<AutoPermissionsState> getPermissions() async {
    if (!isSupported) return const AutoPermissionsState.unsupported();
    try {
      final result =
          await _methodChannel.invokeMapMethod<Object?, Object?>('getPermissions');
      return AutoPermissionsState.fromMap(result);
    } on PlatformException {
      return const AutoPermissionsState.initial();
    } on MissingPluginException {
      return const AutoPermissionsState.unsupported();
    }
  }

  Future<void> openAccessibilitySettings() => _invokeVoid('openAccessibilitySettings');
  Future<void> openNotificationListenerSettings() => _invokeVoid('openNotificationListenerSettings');
  Future<void> openOverlaySettings() => _invokeVoid('openOverlaySettings');
  Future<void> openBatteryOptimizationSettings() => _invokeVoid('openBatteryOptimizationSettings');
  Future<void> openNotificationSettings() => _invokeVoid('openNotificationSettings');
  Future<void> triggerScreenCaptureOcr() => _invokeVoid('triggerScreenCaptureOcr');
  Future<void> hideQuickConfirmOverlay() => _invokeVoid('hideQuickConfirmOverlay');
  Future<void> clearPendingEvents() => _invokeVoid('clearPendingEvents');
  Future<void> clearDiagnostics() => _invokeVoid('clearDiagnostics');

  /// 将账户/分类/规则/商户学习映射/近期流水摘要原子同步至原生端。
  Future<void> syncSnapshot(Map<String, dynamic> snapshot) async {
    if (!isSupported) return;
    try {
      await _methodChannel.invokeMethod<void>('syncSnapshot', snapshot);
    } on PlatformException {
      // 忽略原生暂未就绪时的快照同步异常，下次恢复前台自动重试。
    } on MissingPluginException {
      // 非 Android 或测试环境无原生实现时静默降级。
    }
  }

  /// 实时同步软件内亮暗模式、主题配色与隐私模式至原生确认面板。
  Future<void> syncOverlayTheme(Map<String, dynamic> themePayload) async {
    if (!isSupported) return;
    try {
      await _methodChannel.invokeMethod<void>('syncOverlayTheme', themePayload);
    } on PlatformException {
      // 忽略原生暂未就绪时的主题同步异常，下次恢复前台会随快照补同步。
    } on MissingPluginException {
      // 非 Android 或测试环境无原生实现时静默降级。
    }
  }

  Future<AutoConfigState> getAutoConfig() async {
    if (!isSupported) return const AutoConfigState();
    try {
      final map = await _methodChannel.invokeMapMethod<Object?, Object?>('getAutoConfig');
      return AutoConfigState.fromMap(map);
    } on PlatformException {
      return const AutoConfigState();
    } on MissingPluginException {
      return const AutoConfigState();
    }
  }

  Future<AutoConfigState> setAutoConfig(AutoConfigState config) async {
    if (!isSupported) return config;
    try {
      final map = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'setAutoConfig',
        config.toMap(),
      );
      return AutoConfigState.fromMap(map);
    } on PlatformException {
      return config;
    } on MissingPluginException {
      return config;
    }
  }

  /// 取出并清空 App 被杀期间原生侧暂存的已确认待入账队列。
  Future<List<Map<Object?, Object?>>> drainConfirmedQueue() =>
      _invokeMapList('drainConfirmedQueue');

  Future<List<Map<Object?, Object?>>> getCaptureHistory() =>
      _invokeMapList('getCaptureHistory');

  Future<List<AutoDiagnosticEntry>> getDiagnostics() async {
    final rows = await _invokeMapList('getDiagnostics');
    return rows.map(AutoDiagnosticEntry.fromMap).toList(growable: false);
  }

  Future<Map<Object?, Object?>?> consumePendingEditDraft() async {
    if (!isSupported) return null;
    try {
      return await _methodChannel.invokeMapMethod<Object?, Object?>('consumePendingEditDraft');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<AutoOcrRecognizeResult> recognizeImageFile(String path) async {
    if (!isSupported) {
      return const AutoOcrRecognizeResult(ok: false, reason: 'unsupported', message: '仅支持 Android 设备离线识图');
    }
    try {
      final res = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'recognizeImageFile',
        <String, dynamic>{'path': path},
      );
      if (res == null) {
        return const AutoOcrRecognizeResult(ok: false, reason: 'empty', message: '识图未返回结果');
      }
      final draft = res['draft'];
      return AutoOcrRecognizeResult(
        ok: res['ok'] == true,
        reason: res['reason']?.toString(),
        message: res['message']?.toString(),
        draftMap: draft is Map<Object?, Object?> ? draft : null,
      );
    } on PlatformException catch (e) {
      return AutoOcrRecognizeResult(ok: false, reason: e.code, message: e.message ?? '识图异常');
    } on MissingPluginException {
      return const AutoOcrRecognizeResult(ok: false, reason: 'missing_plugin', message: '原生 OCR 模块未注册');
    }
  }

  /// 兼容模拟测试的轻量悬浮条展示。
  Future<bool> showQuickConfirmOverlay(AutoParsedDraft draft) async {
    if (!isSupported) return false;
    try {
      final shown = await _methodChannel.invokeMethod<bool>(
        'showQuickConfirmOverlay',
        <String, dynamic>{
          'eventId': draft.eventId,
          'title': draft.sourceApp,
          'merchant': draft.merchant ?? '',
          'amountText': draft.displayAmount,
          'txType': draft.txType.wireName,
          'note': draft.note,
        },
      );
      return shown == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<List<Map<Object?, Object?>>> getPendingEvents() =>
      _invokeMapList('getPendingEvents');

  Future<List<Map<Object?, Object?>>> _invokeMapList(String method) async {
    if (!isSupported) return const <Map<Object?, Object?>>[];
    try {
      final list = await _methodChannel.invokeListMethod<Object?>(method);
      if (list == null) return const <Map<Object?, Object?>>[];
      return list.whereType<Map<Object?, Object?>>().toList(growable: false);
    } on PlatformException {
      return const <Map<Object?, Object?>>[];
    } on MissingPluginException {
      return const <Map<Object?, Object?>>[];
    }
  }

  Future<void> _invokeVoid(String method) async {
    if (!isSupported) return;
    try {
      await _methodChannel.invokeMethod<void>(method);
    } on PlatformException {
      // 忽略部分定制 ROM 缺少对应设置页的异常。
    } on MissingPluginException {
      // 非 Android 或测试环境无原生实现时静默降级。
    }
  }
}
