package com.oneledger.oneledger_mobile.autobookkeeping

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Bundle
import android.widget.Toast
import androidx.core.content.ContextCompat

/**
 * 透明无历史授权宿主 Activity：向系统申请单次 `MediaProjection` 屏幕投射授权。
 *
 * 授权成功后立即以前台服务启动 [ScreenCaptureService] 并关闭自身，不留在任务列表。
 */
class ScreenCaptureActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NativeAutoStore.init(applicationContext)
        val mgr = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as? MediaProjectionManager
        if (mgr == null) {
            Toast.makeText(this, "当前设备不支持截屏识别", Toast.LENGTH_SHORT).show()
            FloatingCaptureBallService.restoreVisibility()
            finish()
            return
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(mgr.createScreenCaptureIntent(), REQ_MEDIA_PROJECTION)
        } catch (_: Exception) {
            Toast.makeText(this, "无法发起截屏授权", Toast.LENGTH_SHORT).show()
            FloatingCaptureBallService.restoreVisibility()
            finish()
        }
    }

    @Deprecated("Lightweight single-shot MediaProjection permission Activity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_MEDIA_PROJECTION) {
            if (resultCode == RESULT_OK && data != null) {
                val serviceIntent = Intent(this, ScreenCaptureService::class.java).apply {
                    putExtra(ScreenCaptureService.EXTRA_RESULT_CODE, resultCode)
                    putExtra(ScreenCaptureService.EXTRA_RESULT_DATA, data)
                }
                ContextCompat.startForegroundService(this, serviceIntent)
            } else {
                Toast.makeText(this, "已取消截屏记账", Toast.LENGTH_SHORT).show()
                FloatingCaptureBallService.restoreVisibility()
            }
            finish()
            overridePendingTransition(0, 0)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    companion object {
        private const val REQ_MEDIA_PROJECTION = 5102
        const val EXTRA_FROM_TILE = "from_tile"

        /** 构建透明截屏授权页 Intent。 */
        fun createIntent(context: Context, fromTile: Boolean = false): Intent =
            Intent(context, ScreenCaptureActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                putExtra(EXTRA_FROM_TILE, fromTile)
            }
    }
}
