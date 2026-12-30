import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import '../../core/providers/core_providers.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_providers.dart';
import 'auto_bookkeeping_bridge.dart';
import 'auto_bookkeeping_models.dart';

/// 将移动端账户、分类、规则、商户分类学习表与近期流水摘要同步至 Android 原生层。
///
/// 使得 App 退到后台或被划掉后，原生无障碍/通知栏/截屏 OCR 服务依然能独立完成
/// 智能账户映射、三级分类推导与 `±120s` 历史重复账单提醒。
class AutoCatalogSync {
  const AutoCatalogSync(this._ref);

  static const _merchantCacheKey = 'auto:merchant_category_map';
  static const _pmCacheKey = 'auto:payment_method_account_map';
  static const _merchantCacheCategory = 'auto_bookkeeping';

  final Ref _ref;

  /// 构建并推送完整快照至原生存储；离线时自动复用 Drift 缓存，不抛中断异常。
  Future<({String? defaultAccountId, String? defaultAccountName})> syncSnapshot({
    required List<AutoRule> rules,
    required AutoConfigState config,
    required AutoBookkeepingBridge bridge,
  }) async {
    final repo = _ref.read(ledgerRepositoryProvider);
    List<AccountOption> accounts = const <AccountOption>[];
    List<CategoryNode> roots = const <CategoryNode>[];
    List<LedgerTransaction> recentTxs = const <LedgerTransaction>[];

    try {
      accounts = await repo.fetchAccounts(includeArchived: false);
    } catch (_) {
      // 弱网或未登录时跳过，等待下次恢复前台补同步。
    }
    try {
      roots = await repo.fetchCategories();
    } catch (_) {}
    try {
      final now = DateTime.now();
      final page = await repo.fetchTransactions(
        start: now.subtract(const Duration(days: 30)),
        end: now,
        pageSize: 120,
      );
      recentTxs = page.items;
    } catch (_) {}

    final flatCategories = flattenCategories(roots);
    final learned = await loadMerchantCategoryMap();
    final learnedPm = await loadPaymentMethodAccountMap();
    final mergedMerchantMap = <String, Map<String, dynamic>>{...learned};

    // 从近 30 天已入账流水种子化历史商户分类映射（不覆盖更新的用户显式学习项）。
    final catById = <String, Map<String, dynamic>>{
      for (final c in flatCategories) c['id'] as String: c,
    };
    for (final tx in recentTxs) {
      final catId = tx.categoryId;
      if (catId == null || catId.isEmpty) continue;
      if (tx.txType != 'expense' && tx.txType != 'income') continue;
      final merchant = extractMerchantHintFromNote(tx.note);
      final key = normalizeMerchantKey(merchant);
      if (key.isEmpty || mergedMerchantMap.containsKey(key)) continue;
      mergedMerchantMap[key] = <String, dynamic>{
        'categoryId': catId,
        'categoryName': (catById[catId]?['displayName'] as String?) ?? '',
        'flowType': tx.txType,
        'updatedAtMs': tx.occurredAt.millisecondsSinceEpoch,
      };
    }

    final snapshot = <String, dynamic>{
      'accounts': accounts
          .where((a) => !a.isArchived)
          .map(
            (a) => <String, dynamic>{
              'id': a.id,
              'name': a.name,
              'accountType': a.accountType,
              'currency': a.currency,
              'currentBalance': MoneyUtils.toApiString(
                a.currentBalance,
                maxFractionDigits: 2,
              ),
            },
          )
          .toList(growable: false),
      'categories': flatCategories,
      'rules': rules.map((r) => r.toJson()).toList(growable: false),
      'merchantCategoryMap': mergedMerchantMap,
      'paymentMethodAccountMap': learnedPm,
      'recentTransactions': recentTxs
          .where((t) => t.txType == 'expense' || t.txType == 'income')
          .map(
            (t) => <String, dynamic>{
              'txType': t.txType,
              'amount': MoneyUtils.toApiString(t.amount, maxFractionDigits: 2),
              'occurredAtMs': t.occurredAt.millisecondsSinceEpoch,
              'note': t.note ?? '',
            },
          )
          .toList(growable: false),
      'overlayTheme': buildOverlayThemePayload(_ref.read(themeControllerProvider)),
    };

    if (bridge.isSupported) {
      await bridge.syncSnapshot(snapshot);
    }

    final preferred = accounts.where((a) => !a.isArchived).toList(growable: false);
    if (preferred.isEmpty) {
      return (defaultAccountId: null, defaultAccountName: null);
    }
    final defaultAcc = config.defaultAccountId != null
        ? preferred.firstWhere(
            (a) => a.id == config.defaultAccountId,
            orElse: () => preferred.first,
          )
        : preferred.first;
    return (defaultAccountId: defaultAcc.id, defaultAccountName: defaultAcc.name);
  }

  /// 记录一次用户确认或修改过的商户到分类学习映射（写入 Drift 缓存）。
  Future<void> recordLearnedMerchant({
    required String? merchant,
    required String? categoryId,
    required String? categoryName,
    required String flowType,
  }) async {
    final key = normalizeMerchantKey(merchant);
    if (key.isEmpty || categoryId == null || categoryId.isEmpty) return;
    final current = await loadMerchantCategoryMap();
    final next = <String, Map<String, dynamic>>{
      ...current,
      key: <String, dynamic>{
        'categoryId': categoryId,
        'categoryName': categoryName ?? '',
        'flowType': flowType,
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
      },
    };
    if (next.length > 300) {
      final sorted = next.entries.toList()
        ..sort(
          (a, b) => ((a.value['updatedAtMs'] as int?) ?? 0)
              .compareTo((b.value['updatedAtMs'] as int?) ?? 0),
        );
      for (var i = 0; i < next.length - 300; i++) {
        next.remove(sorted[i].key);
      }
    }
    await _ref.read(appDatabaseProvider).putCache(
          cacheKey: _merchantCacheKey,
          category: _merchantCacheCategory,
          payloadJson: jsonEncode(next),
        );
  }

  /// 记录一次用户确认或修改过的支付方式到账户学习映射（写入 Drift 缓存）。
  Future<void> recordLearnedPaymentMethod({
    required String? paymentMethod,
    required String? accountId,
    required String? accountName,
  }) async {
    final key = normalizePaymentMethodKey(paymentMethod);
    if (key.isEmpty || accountId == null || accountId.isEmpty) return;
    final current = await loadPaymentMethodAccountMap();
    final next = <String, Map<String, dynamic>>{
      ...current,
      key: <String, dynamic>{
        'accountId': accountId,
        'accountName': accountName ?? '',
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
      },
    };
    if (next.length > 120) {
      final sorted = next.entries.toList()
        ..sort((a, b) => ((a.value['updatedAtMs'] as int?) ?? 0)
            .compareTo((b.value['updatedAtMs'] as int?) ?? 0));
      for (var i = 0; i < next.length - 120; i++) {
        next.remove(sorted[i].key);
      }
    }
    await _ref.read(appDatabaseProvider).putCache(
          cacheKey: _pmCacheKey,
          category: _merchantCacheCategory,
          payloadJson: jsonEncode(next),
        );
  }

  /// 从 Drift 读出已持久化的支付方式账户学习映射。
  Future<Map<String, Map<String, dynamic>>> loadPaymentMethodAccountMap() async {
    final entry = await _ref.read(appDatabaseProvider).getCache(_pmCacheKey);
    if (entry == null || entry.payloadJson.isEmpty) {
      return const <String, Map<String, dynamic>>{};
    }
    try {
      final decoded = jsonDecode(entry.payloadJson);
      if (decoded is! Map<String, dynamic>) {
        return const <String, Map<String, dynamic>>{};
      }
      final result = <String, Map<String, dynamic>>{};
      decoded.forEach((k, v) {
        if (v is Map<String, dynamic>) result[k] = v;
      });
      return result;
    } catch (_) {
      return const <String, Map<String, dynamic>>{};
    }
  }

  /// 与 Kotlin `AutoTextSanitizer.normalizePaymentMethodKey` 同口径的支付方式键规范化。
  static String normalizePaymentMethodKey(String? paymentMethod) {
    final cleaned = (paymentMethod ?? '')
        .replaceAll(RegExp(r'[>›»＞]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    if (cleaned.isEmpty) return '';
    return cleaned
        .replaceAll('招行', '招商银行')
        .replaceAll('建行', '建设银行')
        .replaceAll('工行', '工商银行')
        .replaceAll('农行', '农业银行')
        .replaceAll('中行', '中国银行')
        .replaceAll('交行', '交通银行')
        .replaceAll('邮储', '邮政储蓄银行')
        .replaceAll(RegExp(r'[\s·•.,，。:：;；/\-_()]'), '');
  }

  /// 从 Drift 读出已持久化的商户分类学习映射。
  Future<Map<String, Map<String, dynamic>>> loadMerchantCategoryMap() async {
    final entry = await _ref.read(appDatabaseProvider).getCache(_merchantCacheKey);
    if (entry == null || entry.payloadJson.isEmpty) {
      return const <String, Map<String, dynamic>>{};
    }
    try {
      final decoded = jsonDecode(entry.payloadJson);
      if (decoded is! Map<String, dynamic>) {
        return const <String, Map<String, dynamic>>{};
      }
      final result = <String, Map<String, dynamic>>{};
      decoded.forEach((k, v) {
        if (v is Map<String, dynamic>) result[k] = v;
      });
      return result;
    } catch (_) {
      return const <String, Map<String, dynamic>>{};
    }
  }

  /// 将两级分类树扁平化为供原生浮卡与规则匹配的列表（保留 `icon` 键，子类缺省继承父图标）。
  static List<Map<String, dynamic>> flattenCategories(List<CategoryNode> roots) {
    final out = <Map<String, dynamic>>[];
    for (final root in roots) {
      out.add(<String, dynamic>{
        'id': root.id,
        'parentId': root.parentId,
        'name': root.name,
        'displayName': root.name,
        'flowType': root.flowType,
        'txCount': root.txCount,
        'icon': root.icon,
      });
      for (final child in root.children) {
        out.add(<String, dynamic>{
          'id': child.id,
          'parentId': root.id,
          'name': child.name,
          'displayName': '${root.name} / ${child.name}',
          'flowType': child.flowType,
          'txCount': child.txCount,
          'icon': child.icon ?? root.icon,
        });
      }
    }
    return out;
  }

  /// 构建同步给原生确认面板的亮暗双套主题 ARGB Token 载荷。
  static Map<String, dynamic> buildOverlayThemePayload(ThemeSettings settings) {
    Map<String, int> encodePalette(OpticalThemeData t) => <String, int>{
          'surface': t.surface.toARGB32(),
          'surfaceRaised': t.surfaceRaised.toARGB32(),
          'surfaceFloating': t.surfaceFloating.toARGB32(),
          'primary': t.primary.toARGB32(),
          'primaryContainer': t.primaryContainer.toARGB32(),
          'onPrimary': t.onPrimary.toARGB32(),
          'primaryOnSurface': t.primaryOnSurface.toARGB32(),
          'text': t.text.toARGB32(),
          'textDim': t.textDim.toARGB32(),
          'rimBorder': t.rimBorder.toARGB32(),
          'income': t.finance.income.toARGB32(),
          'warning': t.finance.warning.toARGB32(),
        };
    // 强制分别按亮色/暗色解析双套配色，避免 settings.themeMode 为固定值时覆盖另一侧。
    final lightTheme = settings
        .copyWith(themeMode: ThemeMode.light)
        .resolve(Brightness.light);
    final darkTheme = settings
        .copyWith(themeMode: ThemeMode.dark)
        .resolve(Brightness.dark);
    return <String, dynamic>{
      'themeMode': settings.themeMode.name,
      'cornerRadiusDp': settings.cornerRadiusDp,
      'privacyMode': settings.privacyMode,
      'light': encodePalette(lightTheme),
      'dark': encodePalette(darkTheme),
    };
  }

  /// 从形如 `微信支付 · 星巴克咖啡` 的备注中抽离商户名称用于初始学习。
  static String? extractMerchantHintFromNote(String? note) {
    final trimmed = note?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.contains(' · ')) {
      final right = trimmed.split(' · ').last.trim();
      if (right.length >= 2 && right != '自动识别' && right != '退款' && right != '红包' && right != '转账') {
        return right;
      }
    }
    if (trimmed.length >= 2 && trimmed.length <= 20) return trimmed;
    return null;
  }

  /// 与 Kotlin `AutoTextSanitizer.normalizeMerchantKey` 同口径的商户键规范化。
  static String normalizeMerchantKey(String? merchant) {
    final base = merchant?.trim().toLowerCase() ?? '';
    if (base.isEmpty) return '';
    final stripped = base.replaceAll(RegExp(r'[（(].*?[)）]$'), '');
    final compact = stripped.replaceAll(RegExp(r'[\s·•.,，。:：;；/\-_]'), '');
    return compact.isNotEmpty
        ? compact
        : base.replaceAll(RegExp(r'[\s·•.,，。:：;；/\-_]'), '');
  }
}
