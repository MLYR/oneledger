package com.oneledger.oneledger_mobile

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.UUID

/**
 * 通知栏动账采集服务：监听微信/支付宝/招商银行/云闪付及银行动账短信。
 *
 * 跳过常驻通知与含敏感词内容，对微信额外校验支付标题/文案避免误抓普通聊天消息，
 * 并按 `notif|pkg|direction|amount` 签名在 2 秒内去重后推入 [AutoEventHub]。
 */
class OneLedgerNotificationService : NotificationListenerService() {

    /** 通知监听服务连接后置位在线状态并通知 Flutter 立即刷新权限。 */
    override fun onListenerConnected() {
        super.onListenerConnected()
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

    /** 通知监听服务断开时清除在线标志并通知 Flutter 刷新。 */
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

    /** 接收通知到达回调，完成来源识别、动账关键词与金额校验后投递脱敏事件。 */
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val notification = sbn.notification ?: return
        if ((notification.flags and Notification.FLAG_ONGOING_EVENT) != 0) {
            return
        }
        val pkg = sbn.packageName ?: return
        val extras = notification.extras ?: return

        val titleRaw = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty().trim()
        val textRaw = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))
            ?.toString()
            .orEmpty()
            .trim()
        if (titleRaw.isEmpty() && textRaw.isEmpty()) return

        val combined = "$titleRaw $textRaw".trim()
        if (AutoTextSanitizer.containsSensitiveMarker(combined)) return

        val sourceApp = resolveSourceApp(pkg, titleRaw, combined) ?: return
        if (sourceApp == "wechat" && !isWechatPaymentNotification(titleRaw, textRaw)) {
            return
        }
        if (TX_KEYWORDS.none { combined.contains(it) }) return

        val amountHint = AutoTextSanitizer.extractAmount(combined) ?: return
        val direction = AutoTextSanitizer.detectDirection(combined)
        val signature = "notif|$pkg|$direction|$amountHint"
        if (!AutoEventHub.shouldEmit(signature)) return

        val merchantHint = AutoTextSanitizer.extractMerchant(combined)
        val safeTitle = AutoTextSanitizer.sanitizeSnippet(
            titleRaw.ifEmpty { defaultTitleFor(sourceApp) },
            maxLen = 48,
        )
        val safeRaw = AutoTextSanitizer.sanitizeSnippet(combined)

        AutoEventHub.emit(
            mapOf(
                "id" to UUID.randomUUID().toString(),
                "kind" to "capture",
                "channel" to "notification",
                "sourceApp" to sourceApp,
                "packageName" to pkg,
                "title" to safeTitle,
                "rawText" to safeRaw,
                "amountHint" to amountHint,
                "merchantHint" to merchantHint,
                "txTypeHint" to direction,
                "timestampMs" to System.currentTimeMillis(),
            ),
        )
    }

    /** 按包名优先匹配目标应用，系统短信包与通用标题则进一步核验银行/云闪付特征词。 */
    private fun resolveSourceApp(pkg: String, title: String, combined: String): String? {
        return when {
            pkg == "com.tencent.mm" -> "wechat"
            pkg == "com.eg.android.AlipayGphone" -> "alipay"
            pkg == "cmb.pb" -> "bank"
            pkg == "com.unionpay" -> "unionpay"
            pkg in SMS_PACKAGES && BANK_SMS_MARKERS.any { combined.contains(it) } -> {
                if (combined.contains("云闪付")) "unionpay" else "bank"
            }
            BANK_TITLE_MARKERS.any { title.contains(it) } -> {
                if (title.contains("云闪付")) "unionpay" else "bank"
            }
            else -> null
        }
    }

    /** 二次校验微信通知标题或正文，防止将普通好友聊天中包含金额的文本误判为支付。 */
    private fun isWechatPaymentNotification(title: String, text: String): Boolean {
        return WECHAT_PAYMENT_TITLES.any { title.contains(it) } ||
            WECHAT_PAYMENT_PATTERNS.any { text.contains(it) }
    }

    private fun defaultTitleFor(sourceApp: String): String {
        return when (sourceApp) {
            "wechat" -> "微信支付通知"
            "alipay" -> "支付宝动账通知"
            "unionpay" -> "云闪付动账通知"
            else -> "银行动账通知"
        }
    }

    companion object {
        @Volatile
        var isConnected: Boolean = false

        private val SMS_PACKAGES = setOf(
            "com.android.mms",
            "com.google.android.apps.messaging",
            "com.huawei.message",
            "com.xiaomi.mms",
            "com.samsung.android.messaging",
            "com.coloros.mms",
            "com.vivo.mms",
        )

        private val BANK_SMS_MARKERS = listOf(
            "招商银行",
            "招行",
            "云闪付",
            "工商银行",
            "建设银行",
            "农业银行",
            "中国银行",
            "交通银行",
            "邮储银行",
            "信用卡",
            "借记卡",
        )

        private val BANK_TITLE_MARKERS = listOf(
            "招商银行",
            "云闪付",
            "动账通知",
            "交易提醒",
        )

        private val WECHAT_PAYMENT_TITLES = listOf(
            "微信支付",
            "微信收款助手",
            "服务通知",
            "零钱",
        )

        private val WECHAT_PAYMENT_PATTERNS = listOf(
            "已支付",
            "付款金额",
            "收款到账",
            "微信支付收款",
            "微信支付凭证",
        )

        private val TX_KEYWORDS = listOf(
            "支付",
            "付款",
            "扣款",
            "消费",
            "收款",
            "到账",
            "转账",
            "收入",
            "退款",
            "入账",
            "支出",
        )
    }
}
