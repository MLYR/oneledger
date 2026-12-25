import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import 'auth_models.dart';

/// 认证接口仓库（100% 对齐 `backend/app/api/v1/auth.py` 移动端契约）。
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<bool> getInitializedStatus() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/auth/status');
      return response.data?['initialized'] == true;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AuthTokenResponse> setupAdmin({
    required String email,
    required String password,
    String baseCurrency = 'CNY',
    String timezone = 'Asia/Shanghai',
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/setup',
        data: <String, dynamic>{
          'email': email.trim(),
          'password': password,
          'base_currency': baseCurrency,
          'timezone': timezone,
        },
        options: Options(
          headers: <String, dynamic>{
            ApiHeaders.clientType: ApiHeaders.clientTypeMobile,
          },
        ),
      );
      return AuthTokenResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AuthTokenResponse> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: <String, dynamic>{
          'email': email.trim(),
          'password': password,
        },
        options: Options(
          headers: <String, dynamic>{
            ApiHeaders.clientType: ApiHeaders.clientTypeMobile,
          },
        ),
      );
      return AuthTokenResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AuthTokenResponse> verifyTotp({
    required String pendingToken,
    required String code,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/totp/verify',
        data: <String, dynamic>{
          'pending_token': pendingToken,
          'code': code.trim(),
        },
        options: Options(
          headers: <String, dynamic>{
            ApiHeaders.clientType: ApiHeaders.clientTypeMobile,
          },
        ),
      );
      return AuthTokenResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> logout({String? refreshToken}) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/logout',
        data: refreshToken != null && refreshToken.isNotEmpty
            ? <String, dynamic>{'refresh_token': refreshToken}
            : null,
      );
    } catch (_) {
      // 登出接口失败不阻塞本地会话清理。
    }
  }
}
