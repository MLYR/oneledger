// 移动端 Dio 客户端封装：自动注入 `X-Client-Type`、`Idempotency-Key` 与单飞 401 令牌续期。
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../security/token_storage.dart';
import 'api_exception.dart';

/// 移动端请求头常量（与后端 `backend/app/api/v1/auth.py` 契约一致）。
class ApiHeaders {
  const ApiHeaders._();

  static const String clientType = 'X-Client-Type';
  static const String clientTypeMobile = 'mobile';
  static const String refreshToken = 'X-Refresh-Token';
  static const String idempotencyKey = 'Idempotency-Key';
  static const String authorization = 'Authorization';
}

/// 为写请求自动注入 `Idempotency-Key`（若调用方已传入如 Outbox 持久化 Key，则原样保留）。
class IdempotencyInterceptor extends Interceptor {
  IdempotencyInterceptor({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  static const Set<String> _mutatingMethods = {'POST', 'PUT', 'PATCH', 'DELETE'};

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final method = options.method.toUpperCase();
    final isAuthPath = options.path.startsWith('/auth/');
    final hasKey = options.headers.keys.any(
      (k) => k.toLowerCase() == ApiHeaders.idempotencyKey.toLowerCase(),
    );
    if (_mutatingMethods.contains(method) && !isAuthPath && !hasKey) {
      options.headers[ApiHeaders.idempotencyKey] = _uuid.v4();
    }
    handler.next(options);
  }
}

/// JWT 自动鉴权与单飞 401 刷新拦截器。
///
/// 并发多个 401 响应共享同一个 refresh [Completer]，刷新成功后轮换保存
/// `access_token` 与 `refresh_token`，再自动重放所有挂起请求；刷新失败时
/// 清空本地会话并触发 [onSessionExpired]。
class AuthRefreshInterceptor extends Interceptor {
  AuthRefreshInterceptor({
    required Dio mainDio,
    required Dio refreshDio,
    required TokenStorage tokenStorage,
    this.onSessionExpired,
  })  : _mainDio = mainDio,
        _refreshDio = refreshDio,
        _tokenStorage = tokenStorage;

  final Dio _mainDio;
  final Dio _refreshDio;
  final TokenStorage _tokenStorage;
  final FutureOr<void> Function()? onSessionExpired;

  Completer<String?>? _refreshCompleter;

  static const _kAuthRetried = '_authRetried';

  /// 判断是否为无需携带 Bearer Token 或不应触发 401 续期的公开鉴权接口。
  static bool _isPublicAuthEndpoint(String path) {
    return path == '/auth/status' ||
        path == '/auth/setup' ||
        path == '/auth/login' ||
        path == '/auth/totp/verify' ||
        path == '/auth/refresh';
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers[ApiHeaders.clientType] = ApiHeaders.clientTypeMobile;
    if (!_isPublicAuthEndpoint(options.path)) {
      final token = await _tokenStorage.readAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers[ApiHeaders.authorization] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final requestOptions = err.requestOptions;
    final alreadyRetried = requestOptions.extra[_kAuthRetried] == true;

    // 仅对非公开鉴权接口且未重试过的 401 响应尝试单飞续期，防止死循环。
    if (statusCode != 401 ||
        alreadyRetried ||
        _isPublicAuthEndpoint(requestOptions.path)) {
      handler.next(err);
      return;
    }

    final newAccessToken = await _refreshAccessTokenSingleFlight();
    if (newAccessToken == null || newAccessToken.isEmpty) {
      handler.next(err);
      return;
    }

    try {
      requestOptions.headers[ApiHeaders.authorization] =
          'Bearer $newAccessToken';
      requestOptions.extra[_kAuthRetried] = true;
      final retriedResponse = await _mainDio.fetch<dynamic>(requestOptions);
      handler.resolve(retriedResponse);
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  /// 使用独立的 `_refreshDio` 执行单飞续期，避免拦截器递归触发。
  Future<String?> _refreshAccessTokenSingleFlight() async {
    final existing = _refreshCompleter;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final storedRefresh = await _tokenStorage.readRefreshToken();
      if (storedRefresh == null || storedRefresh.isEmpty) {
        await _handleExpired();
        completer.complete(null);
        return null;
      }

      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{'refresh_token': storedRefresh},
        options: Options(
          headers: <String, dynamic>{
            ApiHeaders.clientType: ApiHeaders.clientTypeMobile,
          },
        ),
      );

      final data = response.data;
      final newAccess = data?['access_token']?.toString();
      final newRefresh = data?['refresh_token']?.toString();
      final userJson = data?['user'] is Map<String, dynamic>
          ? data!['user'] as Map<String, dynamic>
          : null;

      if (newAccess == null ||
          newAccess.isEmpty ||
          newRefresh == null ||
          newRefresh.isEmpty) {
        await _handleExpired();
        completer.complete(null);
        return null;
      }

      await _tokenStorage.saveSession(
        accessToken: newAccess,
        refreshToken: newRefresh,
        userJson: userJson,
      );
      completer.complete(newAccess);
      return newAccess;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      // 仅在服务端明确拒绝刷新令牌时才清理本地会话；断网/超时/5xx 保留离线只读态。
      if (status == 401 || status == 403) {
        await _handleExpired();
      }
      completer.complete(null);
      return null;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }

  /// 清理本地令牌并通知上层路由跳转登录页。
  Future<void> _handleExpired() async {
    await _tokenStorage.clearSession();
    if (onSessionExpired != null) {
      await onSessionExpired!();
    }
  }
}

/// 轻量网络诊断拦截器：记录慢请求与失败请求（绝不记录请求体明文、Token 或密钥）。
class DiagnosticLogInterceptor extends Interceptor {
  static const String _kStartTsKey = '_diagStartMs';
  static const int _slowThresholdMs = 1500;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_kStartTsKey] = DateTime.now().millisecondsSinceEpoch;
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final opts = response.requestOptions;
    if (opts.extra['skipDiagnosticLog'] != true &&
        !opts.path.contains('/admin/logs/client')) {
      final startMs = opts.extra[_kStartTsKey] as int?;
      final elapsed = startMs != null
          ? DateTime.now().millisecondsSinceEpoch - startMs
          : 0;
      final rid = response.headers.value('x-request-id');
      final ctx = <String, dynamic>{
        'method': opts.method,
        'path': opts.path,
        'status_code': response.statusCode,
        'duration_ms': elapsed,
        if (opts.queryParameters.isNotEmpty) 'query_params': opts.queryParameters,
        if (opts.data is Map<String, dynamic>) 'request_body': opts.data,
        if (response.data is Map<String, dynamic> &&
            !opts.path.contains('/admin/logs'))
          'response_body': response.data,
      };
      if (elapsed >= _slowThresholdMs) {
        AppLogger.instance.warning(
          '慢请求 ${opts.method} ${opts.path} -> ${response.statusCode} (${elapsed}ms)',
          category: 'http',
          loggerName: 'mobile.dio',
          requestId: rid,
          context: ctx,
        );
      } else {
        AppLogger.instance.info(
          '${opts.method} ${opts.path} -> ${response.statusCode} (${elapsed}ms)',
          category: 'http',
          loggerName: 'mobile.dio',
          requestId: rid,
          context: ctx,
        );
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final opts = err.requestOptions;
    if (opts.extra['skipDiagnosticLog'] != true &&
        !opts.path.contains('/admin/logs/client')) {
      final startMs = opts.extra[_kStartTsKey] as int?;
      final elapsed = startMs != null
          ? DateTime.now().millisecondsSinceEpoch - startMs
          : 0;
      final apiErr = ApiException.fromDio(err);
      final status = apiErr.statusCode;
      final ctx = <String, dynamic>{
        'method': opts.method,
        'path': opts.path,
        'status_code': status,
        'code': apiErr.code,
        'duration_ms': elapsed,
        'dio_type': err.type.name,
      };
      if (status != null && status >= 500) {
        AppLogger.instance.error(
          '接口异常 ${opts.method} ${opts.path} (HTTP $status): ${apiErr.message}',
          category: 'http',
          loggerName: 'mobile.dio',
          requestId: apiErr.requestId,
          context: ctx,
          autoEnqueueUpload: true,
        );
      } else if (err.type != DioExceptionType.cancel) {
        AppLogger.instance.warning(
          '请求失败 ${opts.method} ${opts.path} (${status ?? err.type.name}): ${apiErr.message}',
          category: 'http',
          loggerName: 'mobile.dio',
          requestId: apiErr.requestId,
          context: ctx,
        );
      }
    }
    handler.next(err);
  }
}

/// 创建配置好鉴权单飞刷新、幂等键与诊断日志拦截的 [Dio] 实例。
Dio createApiDio({
  required TokenStorage tokenStorage,
  String? baseUrl,
  HttpClientAdapter? httpClientAdapter,
  FutureOr<void> Function()? onSessionExpired,
}) {
  final options = BaseOptions(
    baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
    connectTimeout: AppConfig.connectTimeout,
    receiveTimeout: AppConfig.receiveTimeout,
    headers: <String, dynamic>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      ApiHeaders.clientType: ApiHeaders.clientTypeMobile,
    },
  );

  final mainDio = Dio(options);
  final refreshDio = Dio(options);

  if (httpClientAdapter != null) {
    mainDio.httpClientAdapter = httpClientAdapter;
    refreshDio.httpClientAdapter = httpClientAdapter;
  }

  mainDio.interceptors.addAll([
    IdempotencyInterceptor(),
    DiagnosticLogInterceptor(),
    AuthRefreshInterceptor(
      mainDio: mainDio,
      refreshDio: refreshDio,
      tokenStorage: tokenStorage,
      onSessionExpired: onSessionExpired,
    ),
  ]);

  return mainDio;
}
