// 网络请求与 FastAPI 业务异常统一转换模型。
import 'package:dio/dio.dart';

/// 统一网络与业务异常封装（解析 FastAPI 标准 detail 结构）。
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.code,
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final String? code;
  final int? statusCode;
  final bool isNetworkError;

  /// 按 FastAPI `{detail: {message, code}}` → 字符串 `detail` → 顶层 `message` → Dio 异常类型顺序解析。
  factory ApiException.fromDio(DioException error) {
    final status = error.response?.statusCode;
    final data = error.response?.data;

    if (data is Map<String, dynamic>) {
      final detail = data['detail'];
      if (detail is Map<String, dynamic>) {
        final msg = detail['message']?.toString();
        final code = detail['code']?.toString();
        if (msg != null && msg.isNotEmpty) {
          return ApiException(
            message: msg,
            code: code,
            statusCode: status,
          );
        }
      } else if (detail is String && detail.isNotEmpty) {
        return ApiException(message: detail, statusCode: status);
      }
      final topMsg = data['message']?.toString();
      if (topMsg != null && topMsg.isNotEmpty) {
        return ApiException(message: topMsg, statusCode: status);
      }
    }

    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        ApiException(
          message: '请求超时，请检查网络连接',
          code: 'TIMEOUT',
          statusCode: status,
          isNetworkError: true,
        ),
      DioExceptionType.connectionError => ApiException(
          message: '无法连接服务器，请检查网络或后端状态',
          code: 'CONNECTION_ERROR',
          statusCode: status,
          isNetworkError: true,
        ),
      DioExceptionType.cancel => ApiException(
          message: '请求已取消',
          code: 'CANCELLED',
          statusCode: status,
        ),
      _ => ApiException(
          message: status != null ? '服务返回异常（HTTP $status）' : '网络请求失败，请稍后重试',
          code: 'HTTP_ERROR',
          statusCode: status,
          isNetworkError: status == null,
        ),
    };
  }

  @override
  String toString() => 'ApiException($code, HTTP $statusCode): $message';
}
