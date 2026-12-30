package com.oneledger.oneledger_mobile

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import com.oneledger.oneledger_mobile.autobookkeeping.AutoBookkeepingPipeline
import com.oneledger.oneledger_mobile.autobookkeeping.AutoEventHub
import com.oneledger.oneledger_mobile.autobookkeeping.NativeAutoStore
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

/**
 * 移动端主 Activity。
 *
 * 继承 [FlutterFragmentActivity] 以满足 `local_auth` 系统生物识别弹窗宿主约束；
 * 同时初始化自动记账桥接（MethodChannel + EventChannel）与零插件 SAF CSV 文件选择通道。
 */
class MainActivity : FlutterFragmentActivity() {

    private var autoBookkeepingBridge: AutoBookkeepingBridge? = null
    private var appUpdateBridge: AppUpdateBridge? = null
    private var filePickerChannel: MethodChannel? = null
    private var pendingCsvResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NativeAutoStore.init(applicationContext)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(AutoBookkeepingPipeline.EXTRA_AUTO_EDIT_DRAFT, false)) {
            AutoEventHub.emit(mapOf("kind" to "open_quick_entry"))
        }
    }

    /** 绑定 Flutter 引擎并注册自动记账双通道、应用更新通道与 `com.oneledger/file_picker` 通道。 */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        autoBookkeepingBridge = AutoBookkeepingBridge(this, messenger)
        appUpdateBridge = AppUpdateBridge(this, messenger)

        filePickerChannel = MethodChannel(messenger, FILE_PICKER_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickCsvFile" -> launchCsvPicker(result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** 拉起系统 SAF 文档选择器读取账单 CSV，使用 [pendingCsvResult] 防止并发重入。 */
    private fun launchCsvPicker(result: MethodChannel.Result) {
        if (pendingCsvResult != null) {
            result.error("PICKER_BUSY", "文件选择器正在打开中", null)
            return
        }
        pendingCsvResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf(
                    "text/csv",
                    "text/comma-separated-values",
                    "text/plain",
                    "application/csv",
                    "application/vnd.ms-excel",
                ),
            )
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_PICK_CSV)
        } catch (e: Exception) {
            val pending = pendingCsvResult
            pendingCsvResult = null
            pending?.error("PICKER_UNAVAILABLE", "无法打开系统文件选择器", null)
        }
    }

    /** 处理 SAF 选中的文档 URI，转交后台线程异步读取，取消选择时回传 null。 */
    @Deprecated("Uses Activity result callback for lightweight zero-plugin CSV picking.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_CSV) {
            val result = pendingCsvResult
            pendingCsvResult = null
            if (result == null) return

            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                result.success(null)
                return
            }
            readCsvUriAsync(uri, result)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    /** 在独立后台线程读取文件名与受限字节内容（上限 15MB），再切回主线程回调 Flutter。 */
    private fun readCsvUriAsync(uri: Uri, result: MethodChannel.Result) {
        thread(start = true, name = "oneledger-csv-read") {
            try {
                val fileName = queryDisplayName(uri) ?: "bill.csv"
                val bytes = readBytesLimited(uri, MAX_CSV_BYTES)
                runOnUiThread {
                    if (bytes == null) {
                        result.error("FILE_TOO_LARGE", "CSV 文件超过 15MB 上限", null)
                    } else {
                        result.success(mapOf("name" to fileName, "bytes" to bytes))
                    }
                }
            } catch (_: Exception) {
                runOnUiThread {
                    result.error("FILE_READ_FAILED", "读取所选 CSV 文件失败", null)
                }
            }
        }
    }

    /** 通过 ContentResolver 查询文档显示名称；查询异常时静默返回 null 由上层兜底。 */
    private fun queryDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    /** 分块读取输入流，超过 [maxBytes] 立即返回 null 防止超大文件导致 OOM。 */
    private fun readBytesLimited(uri: Uri, maxBytes: Int): ByteArray? {
        contentResolver.openInputStream(uri)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            var total = 0
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                total += read
                if (total > maxBytes) return null
                output.write(buffer, 0, read)
            }
            return output.toByteArray()
        }
        return ByteArray(0)
    }

    /** 释放未完成的 Picker 回调、注销通道监听并销毁自动记账桥接与悬浮窗。 */
    override fun onDestroy() {
        pendingCsvResult?.success(null)
        pendingCsvResult = null
        filePickerChannel?.setMethodCallHandler(null)
        filePickerChannel = null
        autoBookkeepingBridge?.dispose()
        autoBookkeepingBridge = null
        appUpdateBridge?.dispose()
        appUpdateBridge = null
        super.onDestroy()
    }

    companion object {
        const val FILE_PICKER_CHANNEL = "com.oneledger/file_picker"
        private const val REQ_PICK_CSV = 4091
        private const val MAX_CSV_BYTES = 15 * 1024 * 1024
    }
}
