import 'package:flutter/foundation.dart';

export 'exchange_ops_models.dart';

/// 常用主币种选项。
const List<String> kSupportedBaseCurrencies = <String>[
  'CNY',
  'USD',
  'HKD',
  'EUR',
  'GBP',
  'JPY',
];

/// 常用主时区选项。
const List<({String id, String label})> kCommonTimezones =
    <({String id, String label})>[
  (id: 'Asia/Shanghai', label: '北京时间 (Asia/Shanghai)'),
  (id: 'Asia/Hong_Kong', label: '香港时间 (Asia/Hong_Kong)'),
  (id: 'Asia/Tokyo', label: '东京时间 (Asia/Tokyo)'),
  (id: 'Asia/Singapore', label: '新加坡时间 (Asia/Singapore)'),
  (id: 'America/New_York', label: '美东时间 (America/New_York)'),
  (id: 'America/Los_Angeles', label: '美西时间 (America/Los_Angeles)'),
  (id: 'Europe/London', label: '伦敦时间 (Europe/London)'),
  (id: 'UTC', label: '协调世界时 (UTC)'),
];

/// 2FA 空闲锁屏时长选项。
const List<({int minutes, String label})> kTotpIdleTimeoutOptions =
    <({int minutes, String label})>[
  (minutes: 0, label: '每次登录均验证'),
  (minutes: 15, label: '15 分钟'),
  (minutes: 30, label: '30 分钟（默认）'),
  (minutes: 60, label: '60 分钟'),
  (minutes: 240, label: '4 小时'),
  (minutes: 1440, label: '24 小时'),
];

String formatDateYmd(DateTime value) {
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String formatLocalDateTime(DateTime? value) {
  if (value == null) return '从未';
  final local = value.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

/// 后端 `UiPreferences` 模型。
@immutable
class UiPrefsData {
  const UiPrefsData({
    this.theme = 'linear',
    this.colorMode = 'dark',
    this.pnlColorScheme = 'cn',
    this.marketRefreshMode = 'auto',
  });

  final String theme;
  final String colorMode;
  final String pnlColorScheme;
  final String marketRefreshMode;

  bool get isManualOnly => marketRefreshMode == 'manual_only';

  factory UiPrefsData.fromJson(Map<String, dynamic> json) {
    return UiPrefsData(
      theme: json['theme']?.toString() ?? 'linear',
      colorMode: json['color_mode']?.toString() ?? 'dark',
      pnlColorScheme: json['pnl_color_scheme']?.toString() ?? 'cn',
      marketRefreshMode: json['market_refresh_mode']?.toString() ?? 'auto',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'theme': theme,
        'color_mode': colorMode,
        'pnl_color_scheme': pnlColorScheme,
        'market_refresh_mode': marketRefreshMode,
      };

  UiPrefsData copyWith({
    String? theme,
    String? colorMode,
    String? pnlColorScheme,
    String? marketRefreshMode,
  }) {
    return UiPrefsData(
      theme: theme ?? this.theme,
      colorMode: colorMode ?? this.colorMode,
      pnlColorScheme: pnlColorScheme ?? this.pnlColorScheme,
      marketRefreshMode: marketRefreshMode ?? this.marketRefreshMode,
    );
  }
}

/// 后端 `SettingsResponse` 模型。
@immutable
class UserSettingsData {
  const UserSettingsData({
    required this.email,
    required this.baseCurrency,
    required this.timezone,
    required this.totpEnabled,
    this.totpIdleTimeoutMinutes = 30,
    this.hasShortcutToken = false,
    this.uiPreferences = const UiPrefsData(),
    this.aiBaseUrl = '',
    this.aiTextModel = '',
    this.aiVisionModel = '',
    this.aiApiKeyMasked,
    this.hasAiApiKey = false,
  });

  final String email;
  final String baseCurrency;
  final String timezone;
  final bool totpEnabled;
  final int totpIdleTimeoutMinutes;
  final bool hasShortcutToken;
  final UiPrefsData uiPreferences;
  final String aiBaseUrl;
  final String aiTextModel;
  final String aiVisionModel;
  final String? aiApiKeyMasked;
  final bool hasAiApiKey;

  factory UserSettingsData.fromJson(Map<String, dynamic> json) {
    final prefsRaw = json['ui_preferences'];
    final aiRaw = json['ai_config'];
    final ai = aiRaw is Map<String, dynamic> ? aiRaw : const <String, dynamic>{};
    return UserSettingsData(
      email: json['email']?.toString() ?? '',
      baseCurrency: json['base_currency']?.toString() ?? 'CNY',
      timezone: json['timezone']?.toString() ?? 'Asia/Shanghai',
      totpEnabled: json['totp_enabled'] == true,
      totpIdleTimeoutMinutes:
          (json['totp_idle_timeout_minutes'] as num?)?.toInt() ?? 30,
      hasShortcutToken: json['has_shortcut_token'] == true,
      uiPreferences: prefsRaw is Map<String, dynamic>
          ? UiPrefsData.fromJson(prefsRaw)
          : const UiPrefsData(),
      aiBaseUrl: ai['base_url']?.toString() ?? '',
      aiTextModel: ai['text_model']?.toString() ?? '',
      aiVisionModel: ai['vision_model']?.toString() ?? '',
      aiApiKeyMasked: ai['api_key_masked']?.toString(),
      hasAiApiKey: ai['has_api_key'] == true,
    );
  }
}

/// 后端 `TotpSetupResponse` 模型（`toString` 隐藏敏感密钥）。
@immutable
class TotpSetupData {
  const TotpSetupData({
    required this.secret,
    required this.otpauthUri,
  });

  final String secret;
  final String otpauthUri;

  factory TotpSetupData.fromJson(Map<String, dynamic> json) {
    return TotpSetupData(
      secret: json['secret']?.toString() ?? '',
      otpauthUri: json['otpauth_uri']?.toString() ?? '',
    );
  }

  @override
  String toString() => 'TotpSetupData(secret: ***, otpauthUri: ***)';
}
