import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/logging/app_logger.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import 'auto_bookkeeping_bridge.dart';
import 'auto_bookkeeping_models.dart';
import 'auto_rule_engine.dart';

/// 自动记账原生桥接 Provider。
final autoBookkeepingBridgeProvider = Provider<AutoBookkeepingBridge>(
  (ref) => AutoBookkeepingBridge(),
);

/// 自动记账控制器状态。
class AutoBookkeepingState {
  const AutoBookkeepingState({
    required this.permissions, required this.rules, required this.records,
    required this.isLoading, required this.isSubmitting,
    this.pendingConfirmDraft, this.defaultAccountId,
    this.defaultAccountName, this.feedbackMessage,
  });

  factory AutoBookkeepingState.initial() => const AutoBookkeepingState(
        permissions: AutoPermissionsState.unsupported(),
        rules: <AutoRule>[], records: <AutoCaptureRecord>[],
        isLoading: true, isSubmitting: false,
      );

  final AutoPermissionsState permissions;
  final List<AutoRule> rules;
  final List<AutoCaptureRecord> records;
  final AutoParsedDraft? pendingConfirmDraft;
  final String? defaultAccountId;
  final String? defaultAccountName;
  final bool isLoading;
  final bool isSubmitting;
  final String? feedbackMessage;

  AutoBookkeepingState copyWith({
    AutoPermissionsState? permissions, List<AutoRule>? rules,
    List<AutoCaptureRecord>? records, AutoParsedDraft? pendingConfirmDraft,
    bool clearPendingDraft = false, String? defaultAccountId,
    String? defaultAccountName, bool? isLoading, bool? isSubmitting,
    String? feedbackMessage, bool clearFeedback = false,
  }) =>
      AutoBookkeepingState(
        permissions: permissions ?? this.permissions,
        rules: rules ?? this.rules,
        records: records ?? this.records,
        pendingConfirmDraft: clearPendingDraft
            ? null : (pendingConfirmDraft ?? this.pendingConfirmDraft),
        defaultAccountId: defaultAccountId ?? this.defaultAccountId,
        defaultAccountName: defaultAccountName ?? this.defaultAccountName,
        isLoading: isLoading ?? this.isLoading,
        isSubmitting: isSubmitting ?? this.isSubmitting,
        feedbackMessage:
            clearFeedback ? null : (feedbackMessage ?? this.feedbackMessage),
      );
}

final autoBookkeepingControllerProvider =
    NotifierProvider<AutoBookkeepingController, AutoBookkeepingState>(
  AutoBookkeepingController.new,
);

/// 自动记账状态与入账控制器（规则持久化 Drift + 断网入 Outbox）。
class AutoBookkeepingController extends Notifier<AutoBookkeepingState> {
  static const _uuid = Uuid();
  static const _maxRecords = 50;

  final Map<String, AutoParsedDraft> _pendingDrafts = {};
  // 滑动保留最近 120 条事件 ID，防止无障碍与通知栏双通道同时上报导致重复记账。
  final Set<String> _seenEventIds = {};
  StreamSubscription<Map<Object?, Object?>>? _eventSub;
  bool _initialized = false;

  @override
  AutoBookkeepingState build() {
    ref.onDispose(() {
      _eventSub?.cancel();
      _eventSub = null;
    });
    Future.microtask(() {
      if (!_initialized) {
        _initialized = true;
        unawaited(_initialize());
      }
    });
    return AutoBookkeepingState.initial();
  }

  Future<void> _initialize() async {
    final bridge = ref.read(autoBookkeepingBridgeProvider);
    final permissions = await bridge.getPermissions();
    final rules = await _loadOrSeedRules();
    state = state.copyWith(permissions: permissions, rules: rules, isLoading: false);
    unawaited(_resolveDefaultAccount());

    _eventSub?.cancel();
    _eventSub = bridge.rawEvents.listen(_handleRawNativePayload);

    // 冷启动拉取原生侧在 Flutter 引擎未就绪期间缓存的动账事件，取完即清避免重放。
    final pending = await bridge.getPendingEvents();
    if (pending.isNotEmpty) {
      await bridge.clearPendingEvents();
      for (final raw in pending) { await _handleRawNativePayload(raw); }
    }
  }

  Future<void> refreshPermissions() async {
    final permissions =
        await ref.read(autoBookkeepingBridgeProvider).getPermissions();
    state = state.copyWith(permissions: permissions);
    unawaited(_resolveDefaultAccount());
  }

  Future<List<AutoRule>> _loadOrSeedRules() async {
    final db = ref.read(appDatabaseProvider);
    final rows = await (db.select(db.autoBookkeepingRules)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    // 规则表为空（首次安装）时自动种入 4 条预置规则。
    if (rows.isEmpty) {
      final defaults = AutoRuleEngine.defaultRules();
      for (final rule in defaults) {
        await _persistRule(db, rule);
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
        // 跳过损坏的单条本地规则，记录诊断警告并防止阻塞整个模块启动。
        AppLogger.instance.warning(
          '跳过损坏的自动记账规则 ${row.ruleId}：$e',
          category: 'client',
          loggerName: 'mobile.auto_bookkeeping',
        );
      }
    }
    return parsed.isEmpty ? AutoRuleEngine.defaultRules() : parsed;
  }

  Future<void> _persistRule(AppDatabase db, AutoRule rule) =>
      db.into(db.autoBookkeepingRules).insertOnConflictUpdate(
            AutoBookkeepingRulesCompanion.insert(
              ruleId: rule.ruleId, channel: rule.channelFilter, name: rule.name,
              enabled: Value(rule.enabled), ruleJson: rule.toRuleJsonString(),
              updatedAt: rule.updatedAt,
            ),
          );

  Future<void> upsertRule(AutoRule rule) async {
    final normalized = rule.copyWith(updatedAt: DateTime.now());
    await _persistRule(ref.read(appDatabaseProvider), normalized);
    final updated = List<AutoRule>.from(state.rules);
    final idx = updated.indexWhere((r) => r.ruleId == normalized.ruleId);
    if (idx >= 0) { updated[idx] = normalized; } else { updated.insert(0, normalized); }
    state = state.copyWith(rules: updated, feedbackMessage: '已保存规则「${normalized.name}」');
  }

  Future<void> toggleRule(String ruleId, bool enabled) async {
    final idx = state.rules.indexWhere((r) => r.ruleId == ruleId);
    if (idx < 0) return;
    final next = state.rules[idx].copyWith(enabled: enabled, updatedAt: DateTime.now());
    await _persistRule(ref.read(appDatabaseProvider), next);
    final updated = List<AutoRule>.from(state.rules)..[idx] = next;
    state = state.copyWith(rules: updated);
  }

  Future<void> deleteRule(String ruleId) async {
    final db = ref.read(appDatabaseProvider);
    await (db.delete(db.autoBookkeepingRules)
          ..where((t) => t.ruleId.equals(ruleId)))
        .go();
    state = state.copyWith(
      rules: state.rules.where((r) => r.ruleId != ruleId).toList(),
      feedbackMessage: '已删除规则',
    );
  }

  Future<void> resetDefaultRules() async {
    final db = ref.read(appDatabaseProvider);
    await db.delete(db.autoBookkeepingRules).go();
    final defaults = AutoRuleEngine.defaultRules();
    for (final rule in defaults) {
      await _persistRule(db, rule);
    }
    state = state.copyWith(rules: defaults, feedbackMessage: '已恢复 4 条预置规则');
  }

  Future<void> _handleRawNativePayload(Map<Object?, Object?> raw) async {
    final kind = raw['kind']?.toString() ?? 'capture';
    if (kind == 'permission_changed') {
      unawaited(refreshPermissions());
      return;
    }
    if (kind == 'overlay_action') {
      final eventId = raw['eventId']?.toString() ?? '';
      if (raw['action']?.toString() == 'confirm') {
        await confirmPendingDraft(eventId);
      } else {
        ignorePendingDraft(eventId);
      }
      return;
    }
    await handleIncomingEvent(AutoCaptureEvent.fromMap(raw));
  }

  /// 一键模拟微信支付 ¥38.50 动账捕获（用于桌面/真机链路验收）。
  Future<void> simulateWechatCapture() =>
      handleIncomingEvent(AutoRuleEngine.buildSimulatedWechatEvent());

  Future<void> handleIncomingEvent(AutoCaptureEvent event) async {
    if (!_seenEventIds.add(event.id)) return;
    if (_seenEventIds.length > 120) {
      _seenEventIds.remove(_seenEventIds.first);
    }

    final draft = AutoRuleEngine.matchEvent(event, state.rules);
    if (draft == null) {
      AppLogger.instance.info(
        '自动记账未命中规则（渠道：${event.channel}）',
        loggerName: 'mobile.auto_bookkeeping',
        context: <String, dynamic>{'channel': event.channel, 'matched': false},
        autoEnqueueUpload: true,
      );
      _prependRecord(AutoCaptureRecord(
        event: event, status: AutoCaptureStatus.unmatched,
        message: '未命中任何已启用规则', handledAt: DateTime.now(),
      ));
      return;
    }
    final isSilent = draft.action == AutoRuleAction.silentAutoSave;
    final isRecordOnly = draft.action == AutoRuleAction.recordOnly;
    final msg = isSilent
        ? '命中白名单「${draft.ruleName}」，正在入账'
        : isRecordOnly
            ? '命中规则「${draft.ruleName}」（仅记录）'
            : '命中「${draft.ruleName}」，等待确认';
    _prependRecord(AutoCaptureRecord(
      event: event, draft: draft, status: AutoCaptureStatus.pendingConfirm,
      message: msg, handledAt: DateTime.now(),
    ));
    // 三态流转：silentAutoSave 直接入账；recordOnly 仅落记录；confirmOverlay 优先弹悬浮条。
    if (isSilent) {
      await commitDraft(draft);
      return;
    }
    if (isRecordOnly) return;

    _pendingDrafts[draft.eventId] = draft;
    final shown = await ref.read(autoBookkeepingBridgeProvider).showQuickConfirmOverlay(draft);
    AppLogger.instance.info(
      '自动记账命中「${draft.ruleName}」，悬浮条${shown ? '已弹出' : '未弹出(缺权限)'}',
      loggerName: 'mobile.auto_bookkeeping',
      context: <String, dynamic>{'rule': draft.ruleName, 'channel': event.channel, 'overlay_shown': shown},
      autoEnqueueUpload: true,
    );
    state = state.copyWith(
      pendingConfirmDraft: draft,
      feedbackMessage: shown ? '已弹出 1 秒确认悬浮条' : '未开启悬浮窗权限，请在页内一键确认',
    );
  }

  Future<void> confirmPendingDraft(String eventId) async {
    final draft = _pendingDrafts.remove(eventId) ??
        (state.pendingConfirmDraft?.eventId == eventId
            ? state.pendingConfirmDraft
            : null);
    if (draft == null) return;
    await ref.read(autoBookkeepingBridgeProvider).hideQuickConfirmOverlay();
    if (state.pendingConfirmDraft?.eventId == eventId) {
      state = state.copyWith(clearPendingDraft: true);
    }
    await commitDraft(draft);
  }

  void ignorePendingDraft(String eventId) {
    _pendingDrafts.remove(eventId);
    unawaited(ref.read(autoBookkeepingBridgeProvider).hideQuickConfirmOverlay());
    _setStatus(eventId, AutoCaptureStatus.ignored, '已忽略本次捕获',
        feedback: '已忽略', clearPending: state.pendingConfirmDraft?.eventId == eventId);
  }

  Future<void> commitDraft(AutoParsedDraft draft) async {
    final accountId =
        draft.accountId ?? state.defaultAccountId ?? await _resolveDefaultAccount();
    if (accountId == null || accountId.isEmpty) {
      _setStatus(draft.eventId, AutoCaptureStatus.pendingConfirm,
          '未找到可用账户，请先在「账户」页创建账户',
          pending: draft, feedback: '未找到默认入账账户，请先创建或同步账户');
      return;
    }

    state = state.copyWith(isSubmitting: true, clearFeedback: true);
    final idempotencyKey = _uuid.v4();
    final payload = draft.toTransactionPayload(resolvedAccountId: accountId);
    try {
      await ref.read(apiDioProvider).post<dynamic>(
            '/transactions',
            data: payload,
            options: Options(headers: {ApiHeaders.idempotencyKey: idempotencyKey}),
          );
      _setStatus(draft.eventId, AutoCaptureStatus.savedOnline, '已实时入账',
          feedback: '已入账 ${draft.displayAmount}');
    // 仅在网络类异常时写入 Outbox 离线补发；服务端 4xx/5xx 业务错误保留草稿交由用户修正重试。
    } on DioException catch (e) {
      final apiError = ApiException.fromDio(e);
      if (apiError.isNetworkError) {
        await ref.read(appDatabaseProvider).enqueueOutbox(
              idempotencyKey: idempotencyKey,
              endpoint: '/transactions',
              payloadJson: jsonEncode(payload),
              summaryTitle: '${draft.sourceApp} ${draft.displayAmount}',
            );
        _setStatus(draft.eventId, AutoCaptureStatus.queuedOffline,
            '断网已入 Outbox，联网后自动补发',
            feedback: '离线已暂存 ${draft.displayAmount} 至待发队列');
      } else {
        _setStatus(draft.eventId, AutoCaptureStatus.pendingConfirm,
            apiError.message, pending: draft, feedback: apiError.message);
      }
    } catch (_) {
      _setStatus(draft.eventId, AutoCaptureStatus.pendingConfirm,
          '入账失败，请稍后重试', pending: draft, feedback: '入账失败，请稍后重试');
    }
  }

  Future<String?> _resolveDefaultAccount() async {
    try {
      final res = await ref.read(apiDioProvider).get<dynamic>('/accounts');
      final data = res.data;
      final items = data is List
          ? data
          : (data is Map<String, dynamic> && data['items'] is List
              ? data['items'] as List
              : const <dynamic>[]);
      for (final raw in items) {
        if (raw is Map<String, dynamic> && raw['is_archived'] != true) {
          final id = raw['id']?.toString();
          if (id != null && id.isNotEmpty) {
            state = state.copyWith(
              defaultAccountId: id,
              defaultAccountName: raw['name']?.toString(),
            );
            return id;
          }
        }
      }
    } catch (_) {
      // 离线冷启动时保持已有状态，交由用户在联网后确认。
    }
    return state.defaultAccountId;
  }

  void _prependRecord(AutoCaptureRecord record) {
    final next = <AutoCaptureRecord>[record, ...state.records];
    if (next.length > _maxRecords) next.removeRange(_maxRecords, next.length);
    state = state.copyWith(records: next);
  }

  void _setStatus(
    String eventId,
    AutoCaptureStatus status,
    String message, {
    AutoParsedDraft? pending,
    bool clearPending = false,
    String? feedback,
  }) {
    final next = state.records
        .map((r) => r.event.id == eventId
            ? r.copyWith(status: status, message: message, handledAt: DateTime.now())
            : r)
        .toList();
    state = state.copyWith(
      records: next,
      isSubmitting: false,
      pendingConfirmDraft: pending,
      clearPendingDraft: clearPending,
      feedbackMessage: feedback,
    );
  }
}
