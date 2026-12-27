package com.oneledger.oneledger_mobile

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

class MainActivity : FlutterFragmentActivity() {

    private var autoBookkeepingBridge: AutoBookkeepingBridge? = null
    private var filePickerChannel: MethodChannel? = null
    private var pendingCsvResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        autoBookkeepingBridge = AutoBookkeepingBridge(this, messenger)

        filePickerChannel = MethodChannel(messenger, FILE_PICKER_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickCsvFile" -> launchCsvPicker(result)
                    else -> result.notImplemented()
                }
            }
        }
    }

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

    override fun onDestroy() {
        pendingCsvResult?.success(null)
        pendingCsvResult = null
        filePickerChannel?.setMethodCallHandler(null)
        filePickerChannel = null
        autoBookkeepingBridge?.dispose()
        autoBookkeepingBridge = null
        super.onDestroy()
    }

    companion object {
        const val FILE_PICKER_CHANNEL = "com.oneledger/file_picker"
        private const val REQ_PICK_CSV = 4091
        private const val MAX_CSV_BYTES = 15 * 1024 * 1024
    }
}
