import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import 'auto_bookkeeping_models.dart';

/// 悬浮窗按钮回传动作。
class AutoOverlayAction {
  const AutoOverlayAction({
    required this.eventId,
    required this.action,
  });

  final String eventId;

  /// `confirm` 或 `ignore`。
  final String action;

  bool get isConfirm => action == 'confirm';
}

/// Android 自动记账原生通道桥接封装（非 Android 平台优雅降级）。
/// 与 Kotlin 侧约定 MethodChannel/EventChannel 通道名严格一致。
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
    if (!isSupported) {
      return const Stream<Map<Object?, Object?>>.empty();
    }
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

  Future<void> openAccessibilitySettings() =>
      _invokeVoid('openAccessibilitySettings');

  Future<void> openNotificationListenerSettings() =>
      _invokeVoid('openNotificationListenerSettings');

  Future<void> openOverlaySettings() => _invokeVoid('openOverlaySettings');

  /// 展示 1 秒确认悬浮条；无悬浮窗权限或不支持时返回 `false`，不抛异常。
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

  Future<void> hideQuickConfirmOverlay() =>
      _invokeVoid('hideQuickConfirmOverlay');

  /// 读取原生侧在 Flutter 未启动期间暂存的待处理事件队列（冷启动补发用）。
  Future<List<Map<Object?, Object?>>> getPendingEvents() async {
    if (!isSupported) return const <Map<Object?, Object?>>[];
    try {
      final list = await _methodChannel
          .invokeListMethod<Object?>('getPendingEvents');
      if (list == null) return const <Map<Object?, Object?>>[];
      return list.whereType<Map<Object?, Object?>>().toList();
    } on PlatformException {
      return const <Map<Object?, Object?>>[];
    } on MissingPluginException {
      return const <Map<Object?, Object?>>[];
    }
  }

  Future<void> clearPendingEvents() => _invokeVoid('clearPendingEvents');

  Future<void> _invokeVoid(String method) async {
    if (!isSupported) return;
    try {
      await _methodChannel.invokeMethod<void>(method);
    } on PlatformException {
      // 忽略部分定制 ROM 缺少对应设置页面的异常。
    } on MissingPluginException {
      // 非 Android 或测试环境无原生实现时静默降级。
    }
  }
}
