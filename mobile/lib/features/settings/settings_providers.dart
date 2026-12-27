import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import 'settings_models.dart';
import 'settings_repository.dart';

/// 设置与运维仓库 Provider。
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(apiDioProvider));
});

/// 服务端用户设置（主币种、时区、2FA、行情刷新策略）。
final userSettingsProvider = FutureProvider<UserSettingsData>((ref) {
  return ref.watch(settingsRepositoryProvider).fetchSettings();
});

/// 币安只读连接列表。
final exchangeConnectionsProvider =
    FutureProvider<List<ExchangeConnectionData>>((ref) {
  return ref.watch(settingsRepositoryProvider).listExchangeConnections();
});

/// 本地数据库加密备份文件列表。
final localBackupsProvider = FutureProvider<List<BackupFileData>>((ref) {
  return ref.watch(settingsRepositoryProvider).listLocalBackups();
});
