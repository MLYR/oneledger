// 系统生物识别认证服务封装（支持指纹/面容与测试桩注入）。
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// 生物识别解锁结果。
class BiometricAuthResult {
  const BiometricAuthResult({
    required this.authenticated,
    this.message,
  });

  final bool authenticated;
  final String? message;
}

/// 本地指纹/面容认证抽象（支持测试注入）。
abstract class BiometricService {
  Future<bool> isAvailable();
  Future<BiometricAuthResult> authenticate({
    String reason = '请验证指纹或面容以解锁 OneLedger',
  });
}

/// 基于 `local_auth` 的系统生物识别服务。
class LocalAuthBiometricService implements BiometricService {
  LocalAuthBiometricService({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> isAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<BiometricAuthResult> authenticate({
    String reason = '请验证指纹或面容以解锁 OneLedger',
  }) async {
    try {
      // 允许回退系统锁屏密码/PIN（biometricOnly: false），切后台时保留系统认证弹窗。
      final ok = await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      return BiometricAuthResult(
        authenticated: ok,
        message: ok ? null : '验证未通过，请重试或切换密码登录',
      );
    } on PlatformException catch (e) {
      return BiometricAuthResult(
        authenticated: false,
        message: e.message ?? '系统生物识别不可用，请切换密码登录',
      );
    } catch (_) {
      return const BiometricAuthResult(
        authenticated: false,
        message: '生物识别验证失败，请重试',
      );
    }
  }
}

/// 测试用生物识别桩实现。
class FakeBiometricService implements BiometricService {
  FakeBiometricService({
    this.available = true,
    this.shouldSucceed = true,
    this.failureMessage = '指纹验证已取消',
  });

  bool available;
  bool shouldSucceed;
  String failureMessage;
  int authenticateCalls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<BiometricAuthResult> authenticate({
    String reason = '请验证指纹或面容以解锁 OneLedger',
  }) async {
    authenticateCalls += 1;
    if (shouldSucceed) {
      return const BiometricAuthResult(authenticated: true);
    }
    return BiometricAuthResult(
      authenticated: false,
      message: failureMessage,
    );
  }
}
