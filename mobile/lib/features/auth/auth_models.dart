import 'package:flutter/foundation.dart';

/// 后端 `UserBrief` 模型。
@immutable
class UserBrief {
  const UserBrief({
    required this.id,
    required this.email,
    required this.baseCurrency,
    required this.timezone,
    required this.totpEnabled,
    this.totpIdleTimeoutMinutes = 30,
  });

  final String id;
  final String email;
  final String baseCurrency;
  final String timezone;
  final bool totpEnabled;
  final int totpIdleTimeoutMinutes;

  factory UserBrief.fromJson(Map<String, dynamic> json) {
    return UserBrief(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      baseCurrency: json['base_currency']?.toString() ?? 'CNY',
      timezone: json['timezone']?.toString() ?? 'Asia/Shanghai',
      totpEnabled: json['totp_enabled'] == true,
      totpIdleTimeoutMinutes:
          (json['totp_idle_timeout_minutes'] as num?)?.toInt() ?? 30,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'email': email,
        'base_currency': baseCurrency,
        'timezone': timezone,
        'totp_enabled': totpEnabled,
        'totp_idle_timeout_minutes': totpIdleTimeoutMinutes,
      };
}

/// 后端 `AuthTokenResponse` 模型。
@immutable
class AuthTokenResponse {
  const AuthTokenResponse({
    this.accessToken,
    this.refreshToken,
    this.expiresIn = 0,
    this.totpRequired = false,
    this.pendingToken,
    this.user,
  });

  final String? accessToken;
  final String? refreshToken;
  final int expiresIn;
  final bool totpRequired;
  final String? pendingToken;
  final UserBrief? user;

  factory AuthTokenResponse.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    return AuthTokenResponse(
      accessToken: json['access_token']?.toString(),
      refreshToken: json['refresh_token']?.toString(),
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 0,
      totpRequired: json['totp_required'] == true,
      pendingToken: json['pending_token']?.toString(),
      user: userRaw is Map<String, dynamic>
          ? UserBrief.fromJson(userRaw)
          : null,
    );
  }
}

/// 移动端全局鉴权状态机。
enum AuthStatus {
  loading,
  unauthenticated,
  needsSetup,
  totpPending,
  locked,
  authenticated,
}

@immutable
class AuthState {
  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.pendingToken,
    this.prefillEmail,
    this.biometricLockEnabled = true,
    this.biometricAvailable = false,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final AuthStatus status;
  final UserBrief? user;
  final String? pendingToken;
  final String? prefillEmail;
  final bool biometricLockEnabled;
  final bool biometricAvailable;
  final bool isSubmitting;
  final String? errorMessage;

  AuthState copyWith({
    AuthStatus? status,
    UserBrief? user,
    bool clearUser = false,
    String? pendingToken,
    bool clearPendingToken = false,
    String? prefillEmail,
    bool? biometricLockEnabled,
    bool? biometricAvailable,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      pendingToken:
          clearPendingToken ? null : (pendingToken ?? this.pendingToken),
      prefillEmail: prefillEmail ?? this.prefillEmail,
      biometricLockEnabled:
          biometricLockEnabled ?? this.biometricLockEnabled,
      biometricAvailable: biometricAvailable ?? this.biometricAvailable,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
