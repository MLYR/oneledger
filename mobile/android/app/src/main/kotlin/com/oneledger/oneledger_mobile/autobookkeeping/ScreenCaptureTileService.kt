package com.oneledger.oneledger_mobile.autobookkeeping

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.oneledger.oneledger_mobile.R

/**
 * 下拉快捷设置磁贴：一键拉起单次截屏离线 OCR 记账。
 *
 * Android 14+ (API 34+) 强制使用 `startActivityAndCollapse(PendingIntent)`，低版本兼容 `Intent`。
 */
class ScreenCaptureTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            label = getString(R.string.qs_tile_ocr_label)
            updateTile()
        }
    }

    override fun onClick() {
        super.onClick()
        val intent = ScreenCaptureActivity.createIntent(this, fromTile = true).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val pi = PendingIntent.getActivity(
                this,
                REQ_TILE_CAPTURE,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            startActivityAndCollapse(pi)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }

    companion object {
        private const val REQ_TILE_CAPTURE = 5101
    }
}
