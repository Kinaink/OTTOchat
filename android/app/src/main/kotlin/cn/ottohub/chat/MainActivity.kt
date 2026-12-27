package cn.ottohub.chat

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.OpenableColumns
import android.provider.Settings
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileOutputStream
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channel = "ottochat/keepalive"
    private val notificationChannel = "ottochat/notification"
    private val filePickerChannel = "ottochat/filepicker"
    private val pickRequestCode = 7101
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingPickMultiple = false

    private var lastTapId = 0
    private var lastTapPayload: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        handleNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleNotificationIntent(intent)
    }

    /// 用系统文件管理器选图片（不走相册 App，避免澎湃「安全相册」）
    private fun startPickImages(multiple: Boolean, result: MethodChannel.Result) {
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
                if (multiple) {
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            pendingPickResult = result
            pendingPickMultiple = multiple
            startActivityForResult(intent, pickRequestCode)
        } catch (e: Exception) {
            try {
                val fallback = Intent(Intent.ACTION_GET_CONTENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/*"
                    if (multiple) putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
                pendingPickResult = result
                pendingPickMultiple = multiple
                startActivityForResult(Intent.createChooser(fallback, "选择图片"), pickRequestCode)
            } catch (e2: Exception) {
                result.error("pick_failed", e2.message, null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickRequestCode) return
        val result = pendingPickResult
        pendingPickResult = null
        if (result == null) return
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<String>())
            return
        }
        try {
            val uris = ArrayList<Uri>()
            val clip = data.clipData
            if (clip != null && pendingPickMultiple) {
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i)?.uri?.let { uris.add(it) }
                }
            } else {
                data.data?.let { uris.add(it) }
            }
            val out = ArrayList<String>()
            val ts = System.currentTimeMillis()
            uris.take(20).forEachIndexed { index, uri ->
                try {
                    val copied = copyUriToCache(uri, ts, index)
                    if (copied != null) out.add(copied.absolutePath)
                } catch (_: Exception) {
                }
            }
            result.success(out)
        } catch (e: Exception) {
            result.success(emptyList<String>())
        }
    }

    private fun copyUriToCache(uri: Uri, ts: Long, index: Int): File? {
        val resolver = contentResolver
        var displayName: String? = null
        try {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) displayName = c.getString(idx)
                }
            }
        } catch (_: Exception) {
        }
        var ext = displayName?.substringAfterLast('.', "")?.lowercase().orEmpty()
        if (ext.isEmpty() || ext.length > 5) {
            val mime = resolver.getType(uri) ?: ""
            ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)?.lowercase() ?: "jpg"
        }
        val file = File(cacheDir, "pick_${ts}_$index.$ext")
        resolver.openInputStream(uri)?.use { input ->
            FileOutputStream(file).use { output -> input.copyTo(output) }
        } ?: return null
        return if (file.length() > 0) file else null
    }

    /// 通知点击后 Activity 的 intent 带 SELECT_NOTIFICATION action 和 payload；
    /// 统一转发给 Dart（引擎常驻时 Dart main 不会重跑，插件启动参数拿不到点击）
    private fun handleNotificationIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.action != "SELECT_NOTIFICATION") return
        val payload = intent.getStringExtra("payload")
        intent.action = null
        if (payload.isNullOrEmpty()) return
        lastTapId += 1
        lastTapPayload = payload
        try {
            val engine = flutterEngine ?: return
            MethodChannel(engine.dartExecutor.binaryMessenger, notificationChannel)
                .invokeMethod("notificationTap", mapOf("id" to lastTapId, "payload" to payload))
        } catch (_: Exception) {
        }
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        return FlutterEngineCache.getInstance().get(OttoApplication.ENGINE_ID)
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, filePickerChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickImages" -> {
                    val multiple = (call.argument<Boolean>("multiple")) ?: false
                    startPickImages(multiple, result)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, notificationChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "consumePendingTap" -> {
                    val p = lastTapPayload
                    if (p.isNullOrEmpty()) {
                        result.success(null)
                    } else {
                        result.success(mapOf("id" to lastTapId, "payload" to p))
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            when (call.method) {
                "isIgnoringBatteryOptimizations" -> {
                    try {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "requestIgnoreBatteryOptimizations" -> {
                    try {
                        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                        intent.data = Uri.parse("package:$packageName")
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        // 部分机型无该页面，退回电池优化列表
                        try {
                            val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                            startActivity(fallback)
                            result.success(true)
                        } catch (e2: Exception) {
                            result.success(false)
                        }
                    }
                }
                "startKeepAlive" -> {
                    try {
                        val intent = Intent(this, KeepAliveService::class.java)
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "stopKeepAlive" -> {
                    try {
                        stopService(Intent(this, KeepAliveService::class.java))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "openNotificationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        intent.putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "openAppSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        intent.data = Uri.parse("package:$packageName")
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
