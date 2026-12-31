import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';

typedef _StubResponder = Future<ResponseBody> Function(RequestOptions options);

class _StubHttpClientAdapter implements HttpClientAdapter {
  _StubHttpClientAdapter(this.responder);

  final _StubResponder responder;
  final List<RequestOptions> recordedRequests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    recordedRequests.add(options);
    return responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int statusCode, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('ApiClient interceptors', () {
    test('injects X-Client-Type: mobile and Idempotency-Key for mutating requests', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'acc_1',
        refreshToken: 'ref_1',
      );
      final adapter = _StubHttpClientAdapter((options) async {
        return _jsonResponse(200, {'ok': true});
      });
      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      await dio.get<Map<String, dynamic>>('/accounts');
      await dio.post<Map<String, dynamic>>('/transactions', data: {'amount': '12.50'});
      await dio.post<Map<String, dynamic>>(
        '/transactions',
        data: {'amount': '20.00'},
        options: Options(headers: {ApiHeaders.idempotencyKey: 'fixed-outbox-key'}),
      );

      expect(adapter.recordedRequests.length, 3);
      final getReq = adapter.recordedRequests[0];
      expect(getReq.headers[ApiHeaders.clientType], 'mobile');
      expect(getReq.headers[ApiHeaders.authorization], 'Bearer acc_1');
      expect(getReq.headers.containsKey(ApiHeaders.idempotencyKey), isFalse);

      final postReq = adapter.recordedRequests[1];
      expect(postReq.headers[ApiHeaders.idempotencyKey], isA<String>());
      expect((postReq.headers[ApiHeaders.idempotencyKey] as String).length, greaterThanOrEqualTo(32));

      final outboxPostReq = adapter.recordedRequests[2];
      expect(outboxPostReq.headers[ApiHeaders.idempotencyKey], 'fixed-outbox-key');
    });

    test('performs single-flight 401 refresh and replays concurrent requests', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'expired_acc',
        refreshToken: 'ol_rt_old',
      );
      var refreshCalls = 0;

      final adapter = _StubHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          refreshCalls += 1;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(options.data, {'refresh_token': 'ol_rt_old'});
          return _jsonResponse(200, {
            'access_token': 'fresh_acc',
            'refresh_token': 'ol_rt_new',
            'expires_in': 900,
            'totp_required': false,
          });
        }
        if (options.headers[ApiHeaders.authorization] == 'Bearer expired_acc') {
          return _jsonResponse(401, {
            'detail': {'code': 'TOKEN_EXPIRED', 'message': '过期'},
          });
        }
        return _jsonResponse(200, {'path': options.path, 'ok': true});
      });

      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      final results = await Future.wait([
        dio.get<Map<String, dynamic>>('/dashboard/today'),
        dio.get<Map<String, dynamic>>('/accounts/summary'),
      ]);

      expect(refreshCalls, 1);
      expect(results[0].data?['ok'], isTrue);
      expect(results[1].data?['ok'], isTrue);
      expect(await storage.readAccessToken(), 'fresh_acc');
      expect(await storage.readRefreshToken(), 'ol_rt_new');
    });

    test('clears session and invokes onSessionExpired when refresh returns 401', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'expired_acc',
        refreshToken: 'ol_rt_revoked',
      );
      var expiredTriggered = false;

      final adapter = _StubHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          return _jsonResponse(401, {
            'detail': {'code': 'INVALID_REFRESH_TOKEN', 'message': '无效'},
          });
        }
        return _jsonResponse(401, {
          'detail': {'code': 'UNAUTHORIZED', 'message': '未授权'},
        });
      });

      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
        onSessionExpired: () => expiredTriggered = true,
      );

      await expectLater(
        () => dio.get<Map<String, dynamic>>('/accounts'),
        throwsA(isA<DioException>()),
      );

      expect(expiredTriggered, isTrue);
      expect(await storage.readSession(), isNull);
    });

    test('preserves session when refresh fails due to network error', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'expired_acc',
        refreshToken: 'ol_rt_keep',
      );
      var expiredTriggered = false;

      final adapter = _StubHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'offline',
          );
        }
        return _jsonResponse(401, {
          'detail': {'code': 'TOKEN_EXPIRED', 'message': '过期'},
        });
      });

      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
        onSessionExpired: () => expiredTriggered = true,
      );

      await expectLater(
        () => dio.get<Map<String, dynamic>>('/accounts'),
        throwsA(isA<DioException>()),
      );

      expect(expiredTriggered, isFalse);
      expect(await storage.readRefreshToken(), 'ol_rt_keep');
    });

    test('preserves session when refresh returns HTTP 503', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'expired_acc',
        refreshToken: 'ol_rt_keep_503',
      );
      var expiredTriggered = false;

      final adapter = _StubHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          return _jsonResponse(503, {
            'detail': {'code': 'UNAVAILABLE', 'message': '服务维护中'},
          });
        }
        return _jsonResponse(401, {
          'detail': {'code': 'TOKEN_EXPIRED', 'message': '过期'},
        });
      });

      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
        onSessionExpired: () => expiredTriggered = true,
      );

      await expectLater(
        () => dio.get<Map<String, dynamic>>('/accounts'),
        throwsA(isA<DioException>()),
      );

      expect(expiredTriggered, isFalse);
      expect(await storage.readRefreshToken(), 'ol_rt_keep_503');
    });

    test('pre-refreshes expiring JWT before dispatching concurrent requests with zero 401s', () async {
      String makeJwt(int expSec) {
        final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
        final body = base64Url.encode(utf8.encode(jsonEncode({'exp': expSec})));
        return '$header.$body.sig';
      }

      final expiredJwt = makeJwt((DateTime.now().millisecondsSinceEpoch ~/ 1000) - 10);
      final freshJwt = makeJwt((DateTime.now().millisecondsSinceEpoch ~/ 1000) + 900);
      final storage = InMemoryTokenStorage(
        accessToken: expiredJwt,
        refreshToken: 'ol_rt_old',
      );
      var refreshCalls = 0;
      var unauthorizedSeen = 0;

      final adapter = _StubHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          refreshCalls += 1;
          await Future<void>.delayed(const Duration(milliseconds: 25));
          return _jsonResponse(200, {
            'access_token': freshJwt,
            'refresh_token': 'ol_rt_new',
            'expires_in': 900,
            'totp_required': false,
          });
        }
        if (options.headers[ApiHeaders.authorization] != 'Bearer $freshJwt') {
          unauthorizedSeen += 1;
          return _jsonResponse(401, {'detail': {'code': 'TOKEN_EXPIRED', 'message': '过期'}});
        }
        return _jsonResponse(200, {'path': options.path, 'ok': true});
      });

      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      expect(isJwtExpiringSoon(expiredJwt), isTrue);
      expect(isJwtExpiringSoon(freshJwt), isFalse);
      expect(isJwtExpiringSoon('acc_1'), isFalse);

      final res = await Future.wait([
        dio.get<Map<String, dynamic>>('/dashboard/today'),
        dio.get<Map<String, dynamic>>('/accounts'),
      ]);
      expect(refreshCalls, 1);
      expect(unauthorizedSeen, 0);
      expect(res[0].data?['ok'], isTrue);
      expect(res[1].data?['ok'], isTrue);
    });

    test('reuses already rotated access token on late 401 without calling refresh again', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'stale_tok',
        refreshToken: 'ol_rt_old',
      );
      var refreshCalls = 0;

      final adapter = _StubHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          refreshCalls += 1;
          return _jsonResponse(200, {
            'access_token': 'rotated_tok',
            'refresh_token': 'ol_rt_new',
            'expires_in': 900,
            'totp_required': false,
          });
        }
        if (options.headers[ApiHeaders.authorization] == 'Bearer stale_tok') {
          // 模拟并发慢请求返回 401 前，令牌已被先到请求轮换为 rotated_tok。
          await storage.saveSession(accessToken: 'rotated_tok', refreshToken: 'ol_rt_new');
          return _jsonResponse(401, {'detail': {'code': 'TOKEN_EXPIRED', 'message': '过期'}});
        }
        return _jsonResponse(200, {'ok': true});
      });

      final dio = createApiDio(
        tokenStorage: storage,
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      final res = await dio.get<Map<String, dynamic>>('/transactions');
      expect(refreshCalls, 0);
      expect(res.data?['ok'], isTrue);
    });
  });
}
