// 移动端诊断日志模型与敏感凭据脱敏引擎（强制打码密码、API Key、JWT 与 Token）。
import 'dart:convert';

/// 单条移动端本地诊断日志结构。
class LocalLogEntry {
  const LocalLogEntry({
    required this.occurredAt,
    required this.level,
    required this.category,
    required this.loggerName,
    required this.message,
    this.requestId,
    this.context = const <String, dynamic>{},
    this.traceback,
  });

  final DateTime occurredAt;
  final String level;
  final String category;
  final String loggerName;
  final String message;
  final String? requestId;
  final Map<String, dynamic> context;
  final String? traceback;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'level': level,
        'source': 'mobile',
        'category': category,
        'logger_name': loggerName,
        'request_id': requestId,
        'message': message,
        'context': context,
        'traceback': traceback,
      };

  factory LocalLogEntry.fromJson(Map<String, dynamic> json) {
    final rawTime = json['occurred_at']?.toString();
    final parsedTime =
        rawTime != null ? DateTime.tryParse(rawTime)?.toUtc() : null;
    final rawCtx = json['context'];
    return LocalLogEntry(
      occurredAt: parsedTime ?? DateTime.now().toUtc(),
      level: (json['level']?.toString() ?? 'INFO').toUpperCase(),
      category: json['category']?.toString() ?? 'client',
      loggerName: json['logger_name']?.toString() ?? 'mobile',
      requestId: json['request_id']?.toString(),
      message: json['message']?.toString() ?? '',
      context: rawCtx is Map<String, dynamic>
          ? rawCtx
          : const <String, dynamic>{},
      traceback: json['traceback']?.toString(),
    );
  }

  /// 生成适合粘贴分享的单条可读日志文本。
  String formatPlainLine() {
    final local = occurredAt.toLocal();
    final ts =
        '${local.year}-${_two(local.month)}-${_two(local.day)} '
        '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}';
    final rid = (requestId != null && requestId!.isNotEmpty)
        ? ' [#$requestId]'
        : '';
    final buf = StringBuffer('$ts [$level] [$category]$rid $loggerName: $message');
    if (context.isNotEmpty) {
      buf.write('\n  ctx: ${jsonEncode(context)}');
    }
    if (traceback != null && traceback!.trim().isNotEmpty) {
      buf.write('\n  trace:\n$traceback');
    }
    return buf.toString();
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
}

const List<String> _kSensitiveTokens = <String>[
  'password',
  'passwd',
  'passphrase',
  'api_key',
  'apikey',
  'api_secret',
  'apisecret',
  'totp_secret',
  'shortcut_token',
  'encryption_key',
  'jwt_secret',
  'refresh_token',
  'access_token',
  'authorization',
  'x-refresh-token',
  'cookie',
  'private_key',
];

final RegExp _kBearerRe = RegExp(
  r'(Bearer\s+)[A-Za-z0-9\-._~+/]+=*',
  caseSensitive: false,
);
final RegExp _kJwtRe = RegExp(
  r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b',
);
final RegExp _kOpenAiKeyRe = RegExp(r'\bsk-[A-Za-z0-9_-]{12,}\b');
final RegExp _kKvSecretRe = RegExp(
  r'''(['"]?(?:password|passwd|passphrase|api_key|api_secret|totp_secret|'''
  r'''shortcut_token|refresh_token|access_token|authorization|'''
  r'''x-refresh-token|cookie)['"]?\s*[:=]\s*['"]?)([^'",\s}\]]+)''',
  caseSensitive: false,
);

/// 对日志正文或堆栈执行强制敏感凭据打码。
String redactLogText(String raw) {
  if (raw.isEmpty) return '';
  var out = raw.replaceAllMapped(_kBearerRe, (m) => '${m[1]}***');
  out = out.replaceAll(_kJwtRe, '[REDACTED_JWT]');
  out = out.replaceAll(_kOpenAiKeyRe, 'sk-***');
  out = out.replaceAllMapped(_kKvSecretRe, (m) => '${m[1]}***');
  return out;
}

/// 递归脱敏结构化上下文 Map，避免明文密码、API Key 或 Token 落盘或上报。
Map<String, dynamic> redactLogMap(Map<String, dynamic> input, {int depth = 0}) {
  if (depth > 5) return const <String, dynamic>{'_truncated': true};
  final result = <String, dynamic>{};
  for (final entry in input.entries.take(50)) {
    final key = entry.key;
    final lowered = key.toLowerCase();
    final sensitive = _kSensitiveTokens.any(lowered.contains);
    if (sensitive) {
      result[key] = '***';
      continue;
    }
    final value = entry.value;
    if (value == null || value is num || value is bool) {
      result[key] = value;
    } else if (value is String) {
      final masked = redactLogText(value);
      result[key] =
          masked.length > 1000 ? '${masked.substring(0, 1000)}...' : masked;
    } else if (value is Map<String, dynamic>) {
      result[key] = redactLogMap(value, depth: depth + 1);
    } else if (value is List) {
      result[key] = value
          .take(20)
          .map((e) => e is String ? redactLogText(e) : e.toString())
          .toList(growable: false);
    } else {
      result[key] = redactLogText(value.toString());
    }
  }
  return result;
}
