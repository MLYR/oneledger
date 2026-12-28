package com.oneledger.oneledger_mobile

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import kotlin.concurrent.thread

/**
 * Android 应用内自更新原生桥接。
 *
 * 通过 `com.oneledger/app_update` 通道提供版本读取、未知来源安装权限检查/跳转、
 * SHA-256 完整性校验以及基于 [FileProvider] 的系统安装器拉起能力。
 */
class AppUpdateBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME).apply {
        setMethodCallHandler(this@AppUpdateBridge)
    }

    /** 分发 Flutter 端应用更新方法调用。 */
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAppVersion" -> handleGetAppVersion(result)
            "canRequestPackageInstalls" -> result.success(canRequestPackageInstalls())
            "openInstallPermissionSettings" -> handleOpenInstallSettings(result)
            "installApk" -> {
                val filePath = call.argument<String>("filePath").orEmpty()
                val expectedSha256 = call.argument<String>("expectedSha256").orEmpty()
                handleInstallApk(filePath, expectedSha256, result)
            }
            else -> result.notImplemented()
        }
    }

    /** 读取当前已安装 APK 的 versionName 与 versionCode（兼容 API 28+ / 33+）。 */
    private fun handleGetAppVersion(result: MethodChannel.Result) {
        try {
            val pm = activity.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(activity.packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(activity.packageName, 0)
            }
            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode.toInt()
            } else {
                @Suppress("DEPRECATION")
                info.versionCode
            }
            result.success(
                mapOf(
                    "versionName" to (info.versionName ?: "0.0.0"),
                    "versionCode" to code,
                ),
            )
        } catch (_: Exception) {
            result.error("VERSION_READ_FAILED", "读取当前应用版本失败", null)
        }
    }

    /** 判断系统是否已允许本应用安装更新 APK（Android 8.0 以下默认允许）。 */
    private fun canRequestPackageInstalls(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    /** 跳转系统「安装未知应用」授权页。 */
    private fun handleOpenInstallSettings(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            result.success(true)
            return
        }
        try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            result.error("SETTINGS_UNAVAILABLE", "无法打开安装权限设置页", null)
        }
    }

    /** 后台校验路径安全与 SHA-256，校验通过后在主线程拉起系统 APK 安装器。 */
    private fun handleInstallApk(
        filePath: String,
        expectedSha256: String,
        result: MethodChannel.Result,
    ) {
        if (filePath.isBlank()) {
            result.error("INVALID_PATH", "安装包路径为空", null)
            return
        }
        thread(start = true, name = "oneledger-apk-verify") {
            try {
                val updatesDir = File(activity.cacheDir, "updates").canonicalPath + File.separator
                val apkFile = File(filePath)
                val canonicalPath = apkFile.canonicalPath
                if (!apkFile.isFile || !canonicalPath.startsWith(updatesDir)) {
                    activity.runOnUiThread {
                        result.error("INVALID_APK_PATH", "安装包路径不合法或文件不存在", null)
                    }
                    return@thread
                }
                if (expectedSha256.isNotBlank()) {
                    val actual = computeSha256(apkFile)
                    if (!actual.equals(expectedSha256.trim(), ignoreCase = true)) {
                        activity.runOnUiThread {
                            result.error("SHA256_MISMATCH", "安装包校验失败，请重新下载", null)
                        }
                        return@thread
                    }
                }
                activity.runOnUiThread {
                    if (!canRequestPackageInstalls()) {
                        result.success(mapOf("status" to "permission_required"))
                        return@runOnUiThread
                    }
                    try {
                        val contentUri = FileProvider.getUriForFile(
                            activity,
                            "${activity.packageName}.fileprovider",
                            apkFile,
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(contentUri, APK_MIME_TYPE)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        activity.startActivity(intent)
                        result.success(mapOf("status" to "launched"))
                    } catch (_: Exception) {
                        result.error("INSTALL_LAUNCH_FAILED", "无法调起系统安装器", null)
                    }
                }
            } catch (_: Exception) {
                activity.runOnUiThread {
                    result.error("INSTALL_VERIFY_FAILED", "安装包校验异常，请重试", null)
                }
            }
        }
    }

    /** 以 64KB 分块流式计算文件 SHA-256 十六进制小写摘要，避免大文件占满内存。 */
    private fun computeSha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** 注销 MethodChannel 处理器防止 Activity 销毁后泄漏引用。 */
    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL_NAME = "com.oneledger/app_update"
        private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    }
}
