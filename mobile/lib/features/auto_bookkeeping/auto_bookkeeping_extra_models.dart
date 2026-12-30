import 'package:flutter/foundation.dart';

/// 原生自动记账全局开关配置（与 Kotlin `AutoConfigState` 契约一致）。
@immutable
class AutoConfigState {
  const AutoConfigState({
    this.masterEnabled = true,
    this.recognizeBillDetail = true,
    this.floatingBallEnabled = false,
    this.defaultAccountId,
    this.autoDismissSec = 15,
  });

  final bool masterEnabled;
  final bool recognizeBillDetail;
  final bool floatingBallEnabled;
  final String? defaultAccountId;
  final int autoDismissSec;

  AutoConfigState copyWith({
    bool? masterEnabled,
    bool? recognizeBillDetail,
    bool? floatingBallEnabled,
    String? defaultAccountId,
    bool clearDefaultAccountId = false,
    int? autoDismissSec,
  }) =>
      AutoConfigState(
        masterEnabled: masterEnabled ?? this.masterEnabled,
        recognizeBillDetail: recognizeBillDetail ?? this.recognizeBillDetail,
        floatingBallEnabled: floatingBallEnabled ?? this.floatingBallEnabled,
        defaultAccountId: clearDefaultAccountId
            ? null
            : (defaultAccountId ?? this.defaultAccountId),
        autoDismissSec: autoDismissSec ?? this.autoDismissSec,
      );

  factory AutoConfigState.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const AutoConfigState();
    final rawAcc = map['defaultAccountId']?.toString().trim();
    final rawSec = map['autoDismissSec'];
    return AutoConfigState(
      masterEnabled: map['masterEnabled'] != false,
      recognizeBillDetail: map['recognizeBillDetail'] != false,
      floatingBallEnabled: map['floatingBallEnabled'] == true,
      defaultAccountId: (rawAcc == null || rawAcc.isEmpty) ? null : rawAcc,
      autoDismissSec: rawSec is int ? rawSec.clamp(8, 60) : 15,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'masterEnabled': masterEnabled,
        'recognizeBillDetail': recognizeBillDetail,
        'floatingBallEnabled': floatingBallEnabled,
        'defaultAccountId': defaultAccountId,
        'autoDismissSec': autoDismissSec,
      };
}

/// 原生端脱敏诊断日志记录（用于真机定位命中、跳过与跨通道去重原因）。
@immutable
class AutoDiagnosticEntry {
  const AutoDiagnosticEntry({
    required this.timestamp,
    required this.channel,
    required this.sourceApp,
    required this.outcome,
    required this.reason,
    required this.detail,
  });

  final DateTime timestamp;
  final String channel;
  final String sourceApp;
  final String outcome;
  final String reason;
  final String detail;

  String get outcomeLabel => switch (outcome) {
        'matched' => '命中',
        'matched_dup' => '疑似重复',
        'dedup' => '已去重',
        'unmatched' => '未匹配',
        'error' => '异常',
        _ => '已跳过',
      };

  String get channelLabel => switch (channel) {
        'accessibility' => '无障碍',
        'notification' => '通知栏',
        'ocr' => '截屏 OCR',
        'simulation' => '模拟',
        _ => channel,
      };

  factory AutoDiagnosticEntry.fromMap(Map<Object?, Object?> map) {
    final tsRaw = map['timestampMs'];
    final tsMs = tsRaw is int ? tsRaw : DateTime.now().millisecondsSinceEpoch;
    return AutoDiagnosticEntry(
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
      channel: map['channel']?.toString() ?? '',
      sourceApp: map['sourceApp']?.toString() ?? '',
      outcome: map['outcome']?.toString() ?? 'skipped',
      reason: map['reason']?.toString() ?? '',
      detail: map['detail']?.toString() ?? '',
    );
  }
}

/// 本地相册离线 OCR 识别返回结果。
@immutable
class AutoOcrRecognizeResult {
  const AutoOcrRecognizeResult({
    required this.ok,
    this.reason,
    this.message,
    this.draftMap,
  });

  final bool ok;
  final String? reason;
  final String? message;
  final Map<Object?, Object?>? draftMap;
}
