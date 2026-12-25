/// OneLedger 移动端编译期配置（后端地址由代码/构建参数注入，不在登录页暴露）。
///
/// 本地开发可通过 `--dart-define-from-file=env.local.json` 或
/// `--dart-define=API_BASE_URL=https://your-domain.example/api/v1` 注入。
class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  static const String appName = 'OneLedger';

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 15);
  static const Duration exchangeSyncTimeout = Duration(seconds: 45);
}
