package com.oneledger.oneledger_mobile.autobookkeeping

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 降级通知栏快捷动作接收器：在无悬浮窗/无障碍覆盖权限时接收「1秒入账 / 忽略」。
 */
class AutoConfirmNotificationReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent == null) return
        val notifId = intent.getIntExtra(EXTRA_NOTIF_ID, -1)
        if (notifId > 0) {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            mgr?.cancel(notifId)
        }
        val draftJson = intent.getStringExtra(EXTRA_DRAFT_JSON) ?: return
        val draft = NativeAutoStore.decodeDraftJson(draftJson) ?: return
        when (intent.action) {
            ACTION_CONFIRM -> AutoBookkeepingPipeline.commitDraft(context.applicationContext, draft)
            ACTION_IGNORE -> AutoBookkeepingPipeline.ignoreDraft(context.applicationContext, draft)
        }
    }

    companion object {
        const val ACTION_CONFIRM = "com.oneledger.oneledger_mobile.ACTION_AUTO_CONFIRM"
        const val ACTION_IGNORE = "com.oneledger.oneledger_mobile.ACTION_AUTO_IGNORE"
        const val EXTRA_DRAFT_JSON = "draft_json"
        const val EXTRA_NOTIF_ID = "notif_id"
    }
}
