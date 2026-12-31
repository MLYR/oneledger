/// OneLedger 移动端编译期配置（后端地址由代码/构建参数注入，不在登录页暴露）。
///
/// 本地开发可通过 `--dart-define-from-file=env.local.json` 或
/// `--dart-define=API_BASE_URL=https://your-domain.example/api/v1` 注入。
class AppConfig {
  const AppConfig._();

  /// 后端 `/api/v1` 根地址（默认指向 Android 模拟器宿主机回环地址）。
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  /// 应用展示名称。
  static const String appName = '洞见账';

  /// 建连超时时间（兼顾跨境中继弱网握手）。
  static const Duration connectTimeout = Duration(seconds: 15);

  /// 常规接口读取超时时间（兼顾跨境中继弱网抖动）。
  static const Duration receiveTimeout = Duration(seconds: 25);

  /// 交易所同步等长耗时接口专用读取超时时间。
  static const Duration exchangeSyncTimeout = Duration(seconds: 45);
}
