package com.oneledger.oneledger_mobile

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import com.oneledger.oneledger_mobile.autobookkeeping.AutoBookkeepingPipeline
import com.oneledger.oneledger_mobile.autobookkeeping.AutoEventHub
import com.oneledger.oneledger_mobile.autobookkeeping.NativeAutoStore
import com.oneledger.oneledger_mobile.autobookkeeping.NotificationBillParser
import com.oneledger.oneledger_mobile.autobookkeeping.ParseOutcome

/**
 * 通知栏动账采集服务（保持原包名与类名，确保老版本升级不断开系统授权）。
 *
 * 独立于 Flutter 存活：提取 `EXTRA_TITLE` / `EXTRA_BIG_TEXT` / `EXTRA_TEXT` / `EXTRA_TEXT_LINES` / `EXTRA_SUB_TEXT`，
 * 经 [NotificationBillParser] 结构化解析后直接送入 [AutoBookkeepingPipeline]。
 */
class OneLedgerNotificationService : NotificationListenerService() {

    override fun onCreate() {
        super.onCreate()
        NativeAutoStore.init(applicationContext)
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        NativeAutoStore.init(applicationContext)
        isConnected = true
        AutoEventHub.emit(
            mapOf(
                "kind" to "permission_changed",
                "channel" to "notification",
                "enabled" to true,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
    }

    override fun onListenerDisconnected() {
        isConnected = false
        AutoEventHub.emit(
            mapOf(
                "kind" to "permission_changed",
                "channel" to "notification",
                "enabled" to false,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        isConnected = false
        super.onDestroy()
    }

    /** 过滤自身/常驻/分组汇总通知，全量提取多行正文后交给统一管线处理。 */
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg == applicationContext.packageName) return
        val notification = sbn.notification ?: return
        if ((notification.flags and Notification.FLAG_ONGOING_EVENT) != 0) return
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        if (!NativeAutoStore.getConfig(applicationContext).masterEnabled) return

        val extras = notification.extras ?: return
        val titleRaw = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty().trim()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString().orEmpty().trim()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty().trim()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString().orEmpty().trim()
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            ?.joinToString(" ") { it?.toString().orEmpty().trim() }
            .orEmpty()
            .trim()

        val bodyParts = listOf(bigText.ifEmpty { text }, lines, subText)
            .filter { it.isNotEmpty() }
            .distinct()
        val bodyRaw = bodyParts.joinToString(" ")
        if (titleRaw.isEmpty() && bodyRaw.isEmpty()) return

        val timestampMs = sbn.postTime.takeIf { it > 0L } ?: System.currentTimeMillis()
        when (val outcome = NotificationBillParser.parse(pkg, titleRaw, bodyRaw, timestampMs)) {
            is ParseOutcome.Matched -> {
                AutoBookkeepingPipeline.handleParsedCandidate(
                    applicationContext,
                    outcome.candidate,
                    OneLedgerAccessibilityService.activeServiceRef,
                )
            }
            is ParseOutcome.Skipped -> {
                if (outcome.reason in setOf("sensitive_notification", "wechat_non_payment", "no_amount")) {
                    AutoBookkeepingPipeline.recordDiagnostic(
                        applicationContext,
                        "notification",
                        pkg,
                        "skipped",
                        outcome.reason,
                        outcome.detail,
                    )
                }
            }
        }
    }

    companion object {
        @Volatile
        var isConnected: Boolean = false
    }
}
