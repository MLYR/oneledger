import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import '../../ui/theme/theme_controller.dart';
import 'auth_models.dart';
import 'auth_repository.dart';

const _kBiometricLockEnabledKey = 'oneledger.security.biometric_lock_enabled';

/// 认证仓库 Provider。
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiDioProvider));
});

/// 用于 go_router 监听认证状态变化的 Listenable。
final authRouterRefreshProvider = Provider<ValueNotifier<int>>((ref) {
  final notifier = ValueNotifier<int>(0);
  ref.listen<AuthState>(authControllerProvider, (prev, next) {
    if (prev?.status != next.status) {
      notifier.value += 1;
    }
  });
  ref.onDispose(notifier.dispose);
  return notifier;
});

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  bool _bootstrapped = false;

  @override
  AuthState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final biometricEnabled = prefs?.getBool(_kBiometricLockEnabledKey) ?? true;

    Future.microtask(() {
      ref.read(sessionExpiredHandlerProvider.notifier).state =
          handleSessionExpired;
      if (!_bootstrapped) {
        _bootstrapped = true;
        unawaited(bootstrap());
      }
    });

    return AuthState(
      status: AuthStatus.loading,
      biometricLockEnabled: biometricEnabled,
    );
  }

  /// 冷启动检查本地加密会话、生物识别能力与后端初始化状态。
  Future<void> bootstrap() async {
    final tokenStorage = ref.read(tokenStorageProvider);
    final biometricService = ref.read(biometricServiceProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    final biometricEnabled = prefs?.getBool(_kBiometricLockEnabledKey) ?? true;
    final biometricAvailable = await biometricService.isAvailable();

    // 本地已有 refreshToken 时直接放行至锁屏或主页，离线冷启动不依赖远端校验。
    final session = await tokenStorage.readSession();
    if (session != null && session.hasRefreshToken) {
      final user = session.userJson != null
          ? UserBrief.fromJson(session.userJson!)
          : null;
      final shouldLock = biometricEnabled && biometricAvailable;
      state = state.copyWith(
        status: shouldLock ? AuthStatus.locked : AuthStatus.authenticated,
        user: user,
        prefillEmail: user?.email,
        biometricLockEnabled: biometricEnabled,
        biometricAvailable: biometricAvailable,
        clearError: true,
      );
      if (!shouldLock) {
        unawaited(ref.read(outboxSyncServiceProvider).flushPending());
      }
      return;
    }

    bool initialized = true;
    try {
      initialized = await ref.read(authRepositoryProvider).getInitializedStatus();
    } catch (_) {
      // 断网或后端未启动时默认展示登录表单，不阻塞进入登录页。
      initialized = true;
    }

    state = state.copyWith(
      status: initialized ? AuthStatus.unauthenticated : AuthStatus.needsSetup,
      biometricLockEnabled: biometricEnabled,
      biometricAvailable: biometricAvailable,
      clearUser: true,
      clearPendingToken: true,
      clearError: true,
    );
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final result = await ref.read(authRepositoryProvider).login(
            email: email,
            password: password,
          );
      if (result.totpRequired &&
          result.pendingToken != null &&
          result.pendingToken!.isNotEmpty) {
        state = state.copyWith(
          status: AuthStatus.totpPending,
          pendingToken: result.pendingToken,
          prefillEmail: email.trim(),
          isSubmitting: false,
          clearError: true,
        );
        return true;
      }

      await _persistAuthenticatedSession(result);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: '登录失败，请稍后重试',
      );
      return false;
    }
  }

  Future<bool> setupAdmin({
    required String email,
    required String password,
    String baseCurrency = 'CNY',
    String timezone = 'Asia/Shanghai',
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final result = await ref.read(authRepositoryProvider).setupAdmin(
            email: email,
            password: password,
            baseCurrency: baseCurrency,
            timezone: timezone,
          );
      await _persistAuthenticatedSession(result);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: '初始化失败，请稍后重试',
      );
      return false;
    }
  }

  Future<bool> verifyTotp(String code) async {
    final pendingToken = state.pendingToken;
    if (pendingToken == null || pendingToken.isEmpty) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: '二次验证会话已失效，请重新登录',
      );
      return false;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final result = await ref.read(authRepositoryProvider).verifyTotp(
            pendingToken: pendingToken,
            code: code,
          );
      await _persistAuthenticatedSession(result);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: '动态验证码校验失败',
      );
      return false;
    }
  }

  void backToPasswordLogin() {
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      clearPendingToken: true,
      clearError: true,
      isSubmitting: false,
    );
  }

  Future<bool> unlockWithBiometrics() async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    final result = await ref.read(biometricServiceProvider).authenticate();
    if (result.authenticated) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        isSubmitting: false,
        clearError: true,
      );
      unawaited(ref.read(outboxSyncServiceProvider).flushPending());
      return true;
    }
    state = state.copyWith(
      isSubmitting: false,
      errorMessage: result.message ?? '指纹或面容验证未通过',
    );
    return false;
  }

  Future<void> switchToPasswordLogin() async {
    // 切回密码登录或主动退出时保留 prefillEmail，方便用户免重输邮箱再次登录。
    final email = state.user?.email ?? state.prefillEmail;
    await ref.read(tokenStorageProvider).clearSession();
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      prefillEmail: email,
      clearUser: true,
      clearPendingToken: true,
      clearError: true,
      isSubmitting: false,
    );
  }

  /// 从后台返回时触发本地指纹锁。
  void lockIfEnabled() {
    if (state.status == AuthStatus.authenticated &&
        state.biometricLockEnabled &&
        state.biometricAvailable) {
      state = state.copyWith(
        status: AuthStatus.locked,
        clearError: true,
      );
    }
  }

  Future<void> setBiometricLockEnabled(bool enabled) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(_kBiometricLockEnabledKey, enabled);
    state = state.copyWith(biometricLockEnabled: enabled);
  }

  Future<void> logout() async {
    final tokenStorage = ref.read(tokenStorageProvider);
    final refreshToken = await tokenStorage.readRefreshToken();
    final email = state.user?.email ?? state.prefillEmail;

    // 仅在退出时清理本地会话与读缓存，保留邮箱回填；离线 Outbox 队列不受影响。
    await ref.read(authRepositoryProvider).logout(refreshToken: refreshToken);
    await tokenStorage.clearSession();
    await ref.read(appDatabaseProvider).clearAllCache();

    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      prefillEmail: email,
      clearUser: true,
      clearPendingToken: true,
      clearError: true,
      isSubmitting: false,
    );
  }

  void handleSessionExpired() {
    if (state.status == AuthStatus.unauthenticated ||
        state.status == AuthStatus.needsSetup) {
      return;
    }
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      clearUser: true,
      clearPendingToken: true,
      isSubmitting: false,
      errorMessage: '登录会话已过期，请重新登录',
    );
  }

  Future<void> _persistAuthenticatedSession(AuthTokenResponse result) async {
    final access = result.accessToken ?? '';
    final refresh = result.refreshToken ?? '';
    if (access.isEmpty || refresh.isEmpty) {
      throw const ApiException(
        message: '后端未返回移动端刷新令牌，请确认服务端已更新',
        code: 'MISSING_MOBILE_TOKENS',
      );
    }
    await ref.read(tokenStorageProvider).saveSession(
          accessToken: access,
          refreshToken: refresh,
          userJson: result.user?.toJson(),
        );
    state = state.copyWith(
      status: AuthStatus.authenticated,
      user: result.user,
      prefillEmail: result.user?.email ?? state.prefillEmail,
      clearPendingToken: true,
      isSubmitting: false,
      clearError: true,
    );
    unawaited(ref.read(outboxSyncServiceProvider).flushPending());
  }
}
