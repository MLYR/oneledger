// 会话令牌加密存储封装（基于 Keystore / Keychain，含测试内存实现）。
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 加密会话令牌快照。
class StoredSession {
  const StoredSession({
    required this.accessToken,
    required this.refreshToken,
    this.userJson,
  });

  final String accessToken;
  final String refreshToken;
  final Map<String, dynamic>? userJson;

  bool get hasRefreshToken => refreshToken.isNotEmpty;
}

/// 令牌安全存储抽象（方便单元测试注入内存实现）。
abstract class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<Map<String, dynamic>?> readUserJson();
  Future<StoredSession?> readSession();

  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    Map<String, dynamic>? userJson,
  });

  Future<void> clearSession();
}

/// 基于系统 Keystore / Keychain 的加密令牌存储实现。
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// 键名统一以 `oneledger.auth.` 命名空间隔离，避免与其他插件冲突。
  static const _kAccessToken = 'oneledger.auth.access_token';
  static const _kRefreshToken = 'oneledger.auth.refresh_token';
  static const _kUserJson = 'oneledger.auth.user_json';

  @override
  Future<String?> readAccessToken() => _storage.read(key: _kAccessToken);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _kRefreshToken);

  @override
  Future<Map<String, dynamic>?> readUserJson() async {
    final raw = await _storage.read(key: _kUserJson);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<StoredSession?> readSession() async {
    final access = await readAccessToken();
    final refresh = await readRefreshToken();
    if ((access == null || access.isEmpty) &&
        (refresh == null || refresh.isEmpty)) {
      return null;
    }
    final user = await readUserJson();
    return StoredSession(
      accessToken: access ?? '',
      refreshToken: refresh ?? '',
      userJson: user,
    );
  }

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    Map<String, dynamic>? userJson,
  }) async {
    await _storage.write(key: _kAccessToken, value: accessToken);
    await _storage.write(key: _kRefreshToken, value: refreshToken);
    if (userJson != null) {
      await _storage.write(key: _kUserJson, value: jsonEncode(userJson));
    }
  }

  @override
  Future<void> clearSession() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kUserJson);
  }
}

/// 内存令牌存储（用于单元与组件测试）。
class InMemoryTokenStorage implements TokenStorage {
  InMemoryTokenStorage({
    this.accessToken,
    this.refreshToken,
    this.userJson,
  });

  String? accessToken;
  String? refreshToken;
  Map<String, dynamic>? userJson;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<Map<String, dynamic>?> readUserJson() async => userJson;

  @override
  Future<StoredSession?> readSession() async {
    if ((accessToken == null || accessToken!.isEmpty) &&
        (refreshToken == null || refreshToken!.isEmpty)) {
      return null;
    }
    return StoredSession(
      accessToken: accessToken ?? '',
      refreshToken: refreshToken ?? '',
      userJson: userJson,
    );
  }

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    Map<String, dynamic>? userJson,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
    if (userJson != null) {
      this.userJson = Map<String, dynamic>.from(userJson);
    }
  }

  @override
  Future<void> clearSession() async {
    accessToken = null;
    refreshToken = null;
    userJson = null;
  }
}
