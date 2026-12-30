import 'package:drift/drift.dart' show OrderingTerm, Value;

import '../../core/database/app_database.dart';
import '../../core/logging/app_logger.dart';
import '../shell/shell_state.dart';
import 'auto_bookkeeping_bridge.dart';
import 'auto_bookkeeping_models.dart';
import 'auto_rule_engine.dart';

/// 自动记账控制器状态。
class AutoBookkeepingState {
  const AutoBookkeepingState({
    required this.permissions, required this.config, required this.rules,
    required this.records, required this.diagnostics, required this.isLoading,
    required this.isSubmitting, this.pendingConfirmDraft,
    this.pendingEditPrefill, this.defaultAccountId, this.defaultAccountName,
    this.feedbackMessage,
  });

  factory AutoBookkeepingState.initial() => const AutoBookkeepingState(
        permissions: AutoPermissionsState.unsupported(),
        config: AutoConfigState(),
        rules: <AutoRule>[], records: <AutoCaptureRecord>[],
        diagnostics: <AutoDiagnosticEntry>[],
        isLoading: true, isSubmitting: false,
      );

  final AutoPermissionsState permissions;
  final AutoConfigState config;
  final List<AutoRule> rules;
  final List<AutoCaptureRecord> records;
  final List<AutoDiagnosticEntry> diagnostics;
  final AutoParsedDraft? pendingConfirmDraft;
  final QuickEntryPrefill? pendingEditPrefill;
  final String? defaultAccountId;
  final String? defaultAccountName;
  final bool isLoading;
  final bool isSubmitting;
  final String? feedbackMessage;

  AutoBookkeepingState copyWith({
    AutoPermissionsState? permissions, AutoConfigState? config,
    List<AutoRule>? rules, List<AutoCaptureRecord>? records,
    List<AutoDiagnosticEntry>? diagnostics,
    AutoParsedDraft? pendingConfirmDraft, bool clearPendingDraft = false,
    QuickEntryPrefill? pendingEditPrefill, bool clearPendingEditPrefill = false,
    String? defaultAccountId, String? defaultAccountName,
    bool? isLoading, bool? isSubmitting,
    String? feedbackMessage, bool clearFeedback = false,
  }) =>
      AutoBookkeepingState(
        permissions: permissions ?? this.permissions,
        config: config ?? this.config,
        rules: rules ?? this.rules,
        records: records ?? this.records,
        diagnostics: diagnostics ?? this.diagnostics,
        pendingConfirmDraft: clearPendingDraft
            ? null : (pendingConfirmDraft ?? this.pendingConfirmDraft),
        pendingEditPrefill: clearPendingEditPrefill
            ? null : (pendingEditPrefill ?? this.pendingEditPrefill),
        defaultAccountId: defaultAccountId ?? this.defaultAccountId,
        defaultAccountName: defaultAccountName ?? this.defaultAccountName,
        isLoading: isLoading ?? this.isLoading,
        isSubmitting: isSubmitting ?? this.isSubmitting,
        feedbackMessage: clearFeedback ? null : (feedbackMessage ?? this.feedbackMessage),
      );
}

/// 本地自动记账规则读写、一次性旧预置迁移与原生捕获历史解码助手。
class AutoRuleStore {
  const AutoRuleStore._();

  /// 读取规则表；为空时种入预置规则，非空时执行旧版单通道预置规则幂等迁移。
  static Future<List<AutoRule>> loadMigrateOrSeedRules(AppDatabase db) async {
    final rows = await (db.select(db.autoBookkeepingRules)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    if (rows.isEmpty) {
      final defaults = AutoRuleEngine.defaultRules();
      for (final rule in defaults) {
        await persistRule(db, rule);
      }
      return defaults;
    }
    final parsed = <AutoRule>[];
    for (final row in rows) {
      try {
        parsed.add(
          AutoRule.fromRuleJsonString(row.ruleJson)
              .copyWith(enabled: row.enabled, name: row.name),
        );
      } catch (e) {
        AppLogger.instance.warning(
          '跳过损坏规则 ${row.ruleId}：$e',
          category: 'client',
          loggerName: 'mobile.auto_bookkeeping',
        );
      }
    }
    if (parsed.isEmpty) return AutoRuleEngine.defaultRules();
    final migrated = AutoRuleEngine.migrateLegacyPresets(parsed);
    if (migrated.changed) {
      for (final rule in migrated.rules) {
        await persistRule(db, rule);
      }
    }
    return migrated.rules;
  }

  /// 插入或更新单条本地规则至 Drift SQLite。
  static Future<void> persistRule(AppDatabase db, AutoRule rule) =>
      db.into(db.autoBookkeepingRules).insertOnConflictUpdate(
            AutoBookkeepingRulesCompanion.insert(
              ruleId: rule.ruleId,
              channel: rule.channelFilter,
              name: rule.name,
              enabled: Value(rule.enabled),
              ruleJson: rule.toRuleJsonString(),
              updatedAt: rule.updatedAt,
            ),
          );

  /// 读取并解码 Android 原生持久化的最近捕获历史。
  static Future<List<AutoCaptureRecord>> loadNativeHistory(
    AutoBookkeepingBridge bridge,
  ) async {
    final rows = await bridge.getCaptureHistory();
    final out = <AutoCaptureRecord>[];
    for (final row in rows) {
      final dMap = row['draft'];
      if (dMap is! Map<Object?, Object?>) continue;
      final draft = AutoParsedDraft.fromNativeMap(dMap);
      final tsRaw = row['handledAtMs'];
      out.add(
        AutoCaptureRecord(
          event: AutoCaptureEvent.fromMap(dMap),
          draft: draft,
          status: AutoCaptureStatus.fromNative(row['status']?.toString()),
          message: row['message']?.toString(),
          handledAt: DateTime.fromMillisecondsSinceEpoch(
            tsRaw is int ? tsRaw : DateTime.now().millisecondsSinceEpoch,
          ),
        ),
      );
    }
    return out;
  }
}
