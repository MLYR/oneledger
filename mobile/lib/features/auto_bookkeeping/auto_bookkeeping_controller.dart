import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import '../../ui/theme/theme_controller.dart';
import '../ledger/ledger_providers.dart';
import '../shell/shell_state.dart';
import 'auto_bookkeeping_bridge.dart';
import 'auto_bookkeeping_models.dart';
import 'auto_catalog_sync.dart';
import 'auto_rule_engine.dart';
import 'auto_rule_store.dart';

export 'auto_rule_store.dart' show AutoBookkeepingState;

/// 自动记账原生桥接 Provider。
final autoBookkeepingBridgeProvider = Provider<AutoBookkeepingBridge>(
  (ref) => AutoBookkeepingBridge(),
);

final autoBookkeepingControllerProvider =
    NotifierProvider<AutoBookkeepingController, AutoBookkeepingState>(
  AutoBookkeepingController.new,
);

/// 自动记账全局控制器：随 AppShell 启动即挂载，串联迁移、快照同步、原生队列补发与离线 OCR。
class AutoBookkeepingController extends Notifier<AutoBookkeepingState> {
  static const _uuid = Uuid();
  static const _maxRecords = 50;
  static const _kCatalogSyncCooldown = Duration(seconds: 60);

  late final AutoCatalogSync _catalogSync = AutoCatalogSync(ref);
  final Map<String, AutoParsedDraft> _pendingDrafts = {};
  final Set<String> _seenEventIds = {};
  StreamSubscription<Map<Object?, Object?>>? _eventSub;
  DateTime? _lastCatalogSyncAt;
  bool _initialized = false;
  bool _drainingQueue = false;

  @override
  AutoBookkeepingState build() {
    ref.listen<ThemeSettings>(themeControllerProvider, (prev, next) {
      final changed = prev == null ||
          prev.themeMode != next.themeMode ||
          prev.familyId != next.familyId ||
          prev.pureBlack != next.pureBlack ||
          prev.customAccentArgb != next.customAccentArgb ||
          prev.cornerRadiusDp != next.cornerRadiusDp ||
          prev.pnlScheme != next.pnlScheme ||
          prev.privacyMode != next.privacyMode;
      if (!changed) return;
      unawaited(
        ref.read(autoBookkeepingBridgeProvider).syncOverlayTheme(
              AutoCatalogSync.buildOverlayThemePayload(next),
            ),
      );
    });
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
    final config = await bridge.getAutoConfig();
    final rules = await AutoRuleStore.loadMigrateOrSeedRules(ref.read(appDatabaseProvider));
    final diagnostics = await bridge.getDiagnostics();
    final history = await AutoRuleStore.loadNativeHistory(bridge);
    state = state.copyWith(
      permissions: permissions, config: config, rules: rules,
      records: history, diagnostics: diagnostics, isLoading: false,
    );
    _eventSub?.cancel();
    _eventSub = bridge.rawEvents.listen(_handleRawNativePayload);
    await _syncCatalogToNative();
    await drainConfirmedQueue();
    await _checkPendingEditDraft();
    final pending = await bridge.getPendingEvents();
    if (pending.isNotEmpty) {
      await bridge.clearPendingEvents();
      for (final raw in pending) {
        await _handleRawNativePayload(raw);
      }
    }
  }

  Future<void> syncOnAppResumed({bool forceCatalog = false}) async {
    await refreshPermissions();
    await drainConfirmedQueue();
    await _checkPendingEditDraft();
    final now = DateTime.now();
    final last = _lastCatalogSyncAt;
    // 本地权限/队列/诊断每次即时同步，网络目录快照按 60s 冷却避免与页面保鲜争抢通道。
    if (forceCatalog ||
        last == null ||
        now.difference(last) >= _kCatalogSyncCooldown) {
      await _syncCatalogToNative();
    }
    await _reloadDiagnostics();
  }

  Future<void> refreshPermissions() async {
    final bridge = ref.read(autoBookkeepingBridgeProvider);
    state = state.copyWith(
      permissions: await bridge.getPermissions(),
      config: await bridge.getAutoConfig(),
    );
  }

  Future<void> updateConfig(AutoConfigState next) async {
    final bridge = ref.read(autoBookkeepingBridgeProvider);
    final saved = await bridge.setAutoConfig(next);
    state = state.copyWith(
      config: saved,
      permissions: await bridge.getPermissions(),
      feedbackMessage: next.floatingBallEnabled && !saved.floatingBallEnabled
          ? '开启边缘悬浮球需先授予悬浮窗权限' : null,
    );
    await _syncCatalogToNative();
  }

  Future<void> drainConfirmedQueue() async {
    if (_drainingQueue) return;
    _drainingQueue = true;
    try {
      final items = await ref.read(autoBookkeepingBridgeProvider).drainConfirmedQueue();
      for (final raw in items) {
        await commitDraft(AutoParsedDraft.fromNativeMap(raw), fromNativeQueue: true);
      }
    } finally {
      _drainingQueue = false;
    }
  }

  Future<void> pickAndRecognizeScreenshot() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      state = state.copyWith(isSubmitting: true, clearFeedback: true);
      final res = await ref.read(autoBookkeepingBridgeProvider).recognizeImageFile(file.path);
      if (!res.ok || res.draftMap == null) {
        await _reloadDiagnostics();
        state = state.copyWith(isSubmitting: false, feedbackMessage: res.message ?? '未能从所选截图识别到账单信息');
        return;
      }
      final draft = AutoParsedDraft.fromNativeMap(res.draftMap!);
      _pendingDrafts[draft.eventId] = draft;
      _prependRecord(AutoCaptureRecord(
        event: AutoCaptureEvent.fromMap(res.draftMap!), draft: draft,
        status: AutoCaptureStatus.pendingConfirm, message: '离线 OCR 识别完成，等待确认', handledAt: DateTime.now(),
      ));
      state = state.copyWith(
        isSubmitting: false, pendingConfirmDraft: draft,
        feedbackMessage: '已从截图识别 ${draft.displayAmount}，请核对后入账',
      );
      await _reloadDiagnostics();
    } catch (_) {
      state = state.copyWith(isSubmitting: false, feedbackMessage: '读取相册图片失败');
    }
  }

  Future<void> triggerScreenCaptureOcr() => ref.read(autoBookkeepingBridgeProvider).triggerScreenCaptureOcr();

  Future<void> clearDiagnostics() async {
    await ref.read(autoBookkeepingBridgeProvider).clearDiagnostics();
    state = state.copyWith(diagnostics: const <AutoDiagnosticEntry>[]);
  }

  void clearPendingEditPrefill() => state = state.copyWith(clearPendingEditPrefill: true);

  Future<void> upsertRule(AutoRule rule) async {
    final normalized = rule.copyWith(updatedAt: DateTime.now());
    await AutoRuleStore.persistRule(ref.read(appDatabaseProvider), normalized);
    final updated = List<AutoRule>.from(state.rules);
    final idx = updated.indexWhere((r) => r.ruleId == normalized.ruleId);
    if (idx >= 0) {
      updated[idx] = normalized;
    } else {
      updated.insert(0, normalized);
    }
    state = state.copyWith(rules: updated, feedbackMessage: '已保存规则「${normalized.name}」');
    await _syncCatalogToNative();
  }

  Future<void> toggleRule(String ruleId, bool enabled) async {
    final idx = state.rules.indexWhere((r) => r.ruleId == ruleId);
    if (idx < 0) return;
    final next = state.rules[idx].copyWith(enabled: enabled, updatedAt: DateTime.now());
    await AutoRuleStore.persistRule(ref.read(appDatabaseProvider), next);
    state = state.copyWith(rules: List<AutoRule>.from(state.rules)..[idx] = next);
    await _syncCatalogToNative();
  }

  Future<void> deleteRule(String ruleId) async {
    final db = ref.read(appDatabaseProvider);
    await (db.delete(db.autoBookkeepingRules)..where((t) => t.ruleId.equals(ruleId))).go();
    state = state.copyWith(
      rules: state.rules.where((r) => r.ruleId != ruleId).toList(),
      feedbackMessage: '已删除规则',
    );
    await _syncCatalogToNative();
  }

  Future<void> resetDefaultRules() async {
    final db = ref.read(appDatabaseProvider);
    await db.delete(db.autoBookkeepingRules).go();
    final defaults = AutoRuleEngine.defaultRules();
    for (final rule in defaults) {
      await AutoRuleStore.persistRule(db, rule);
    }
    state = state.copyWith(rules: defaults, feedbackMessage: '已恢复 ${defaults.length} 条预置规则');
    await _syncCatalogToNative();
  }

  Future<void> simulateWechatCapture() => handleIncomingEvent(AutoRuleEngine.buildSimulatedWechatEvent());

  Future<void> handleIncomingEvent(AutoCaptureEvent event) async {
    if (!_seenEventIds.add(event.id)) return;
    if (_seenEventIds.length > 120) _seenEventIds.remove(_seenEventIds.first);
    final draft = AutoRuleEngine.matchEvent(event, state.rules);
    if (draft == null) {
      _prependRecord(AutoCaptureRecord(
        event: event, status: AutoCaptureStatus.unmatched, message: '未命中任何已启用规则', handledAt: DateTime.now(),
      ));
      return;
    }
    if (draft.action == AutoRuleAction.silentAutoSave) {
      await commitDraft(draft);
      return;
    }
    _prependRecord(AutoCaptureRecord(
      event: event, draft: draft, status: AutoCaptureStatus.pendingConfirm,
      message: '命中「${draft.ruleName}」，等待确认', handledAt: DateTime.now(),
    ));
    if (draft.action == AutoRuleAction.recordOnly) return;
    _pendingDrafts[draft.eventId] = draft;
    final shown = await ref.read(autoBookkeepingBridgeProvider).showQuickConfirmOverlay(draft);
    state = state.copyWith(
      pendingConfirmDraft: draft,
      feedbackMessage: shown ? '已弹出 1 秒确认悬浮条' : '未开启悬浮窗权限，请在页内一键确认',
    );
  }

  Future<void> confirmPendingDraft(String eventId) async {
    final draft = _pendingDrafts.remove(eventId) ??
        (state.pendingConfirmDraft?.eventId == eventId ? state.pendingConfirmDraft : null);
    if (draft == null) return;
    await ref.read(autoBookkeepingBridgeProvider).hideQuickConfirmOverlay();
    if (state.pendingConfirmDraft?.eventId == eventId) state = state.copyWith(clearPendingDraft: true);
    await commitDraft(draft);
  }

  void ignorePendingDraft(String eventId) {
    _pendingDrafts.remove(eventId);
    unawaited(ref.read(autoBookkeepingBridgeProvider).hideQuickConfirmOverlay());
    _setStatus(eventId, AutoCaptureStatus.ignored, '已忽略本次捕获',
        feedback: '已忽略', clearPending: state.pendingConfirmDraft?.eventId == eventId);
  }

  Future<void> commitDraft(AutoParsedDraft draft, {bool fromNativeQueue = false}) async {
    final accountId = draft.accountId ?? state.config.defaultAccountId ?? state.defaultAccountId;
    if (accountId == null || accountId.isEmpty) {
      _setStatus(draft.eventId, AutoCaptureStatus.pendingConfirm,
          '未找到可用账户，请先在「账户」页创建账户', pending: draft, feedback: '未找到默认入账账户，请先创建或同步账户');
      return;
    }
    state = state.copyWith(isSubmitting: true, clearFeedback: true);
    try {
      final result = await ref.read(ledgerRepositoryProvider).createTransaction(
            txType: draft.txType.wireName, accountId: accountId, categoryId: draft.categoryId,
            amount: draft.amount, currency: 'CNY', occurredAt: draft.occurredAt,
            note: draft.note, tags: <String>['自动记账', draft.sourceApp],
            source: draft.source, summaryTitle: '${draft.sourceApp} ${draft.displayAmount}',
            idempotencyKey: draft.idempotencyKey ?? _uuid.v4(),
          );
      await _catalogSync.recordLearnedMerchant(
        merchant: draft.merchant, categoryId: draft.categoryId,
        categoryName: draft.categoryName, flowType: draft.txType.wireName,
      );
      await _catalogSync.recordLearnedPaymentMethod(
        paymentMethod: draft.paymentMethod,
        accountId: accountId,
        accountName: draft.accountName,
      );
      invalidateAfterLedgerMutationRef(ref);
      final status = result.queuedOffline ? AutoCaptureStatus.queuedOffline : AutoCaptureStatus.savedOnline;
      final prefix = fromNativeQueue ? '已补发入账' : (result.queuedOffline ? '断网已入 Outbox' : '已实时入账');
      _setStatus(draft.eventId, status, prefix, feedback: '$prefix ${draft.displayAmount}');
      unawaited(_syncCatalogToNative());
    } on ApiException catch (e) {
      _setStatus(draft.eventId, AutoCaptureStatus.pendingConfirm, e.message, pending: draft, feedback: e.message);
    } catch (_) {
      _setStatus(draft.eventId, AutoCaptureStatus.pendingConfirm, '入账失败，请稍后重试', pending: draft, feedback: '入账失败，请稍后重试');
    }
  }

  Future<void> _handleRawNativePayload(Map<Object?, Object?> raw) async {
    final kind = raw['kind']?.toString() ?? 'capture';
    switch (kind) {
      case 'permission_changed':
        unawaited(refreshPermissions());
      case 'confirmed_draft':
        final dMap = raw['draft'];
        if (dMap is Map<Object?, Object?>) await commitDraft(AutoParsedDraft.fromNativeMap(dMap));
      case 'open_quick_entry':
        await _checkPendingEditDraft();
      case 'history_updated':
        final history = await AutoRuleStore.loadNativeHistory(ref.read(autoBookkeepingBridgeProvider));
        state = state.copyWith(records: history);
      case 'diagnostics_updated':
        await _reloadDiagnostics();
      case 'overlay_action':
        final id = raw['eventId']?.toString() ?? '';
        raw['action']?.toString() == 'confirm' ? await confirmPendingDraft(id) : ignorePendingDraft(id);
      default:
        await handleIncomingEvent(AutoCaptureEvent.fromMap(raw));
    }
  }

  Future<void> _checkPendingEditDraft() async {
    final raw = await ref.read(autoBookkeepingBridgeProvider).consumePendingEditDraft();
    if (raw == null) return;
    final draft = AutoParsedDraft.fromNativeMap(raw);
    state = state.copyWith(
      pendingEditPrefill: QuickEntryPrefill(
        txType: draft.txType.wireName, amount: draft.amount, accountId: draft.accountId,
        categoryId: draft.categoryId, categoryName: draft.categoryName,
        occurredAt: draft.occurredAt, note: draft.note,
      ),
    );
  }

  Future<void> _syncCatalogToNative() async {
    _lastCatalogSyncAt = DateTime.now();
    final resolved = await _catalogSync.syncSnapshot(
      rules: state.rules, config: state.config, bridge: ref.read(autoBookkeepingBridgeProvider),
    );
    if (resolved.defaultAccountId != null) {
      state = state.copyWith(defaultAccountId: resolved.defaultAccountId, defaultAccountName: resolved.defaultAccountName);
    }
  }

  Future<void> _reloadDiagnostics() async {
    state = state.copyWith(diagnostics: await ref.read(autoBookkeepingBridgeProvider).getDiagnostics());
  }

  void _prependRecord(AutoCaptureRecord record) {
    final next = <AutoCaptureRecord>[record, ...state.records];
    if (next.length > _maxRecords) next.removeRange(_maxRecords, next.length);
    state = state.copyWith(records: next);
  }

  void _setStatus(
    String eventId, AutoCaptureStatus status, String message, {
    AutoParsedDraft? pending, bool clearPending = false, String? feedback,
  }) {
    final next = state.records.any((r) => r.event.id == eventId)
        ? state.records.map((r) => r.event.id == eventId
            ? r.copyWith(status: status, message: message, handledAt: DateTime.now())
            : r).toList()
        : state.records;
    state = state.copyWith(
      records: next, isSubmitting: false, pendingConfirmDraft: pending,
      clearPendingDraft: clearPending, feedbackMessage: feedback,
    );
  }
}
