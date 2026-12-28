package xyz.irinsho.irinsho_app

import android.app.Activity
import android.content.Intent
import java.io.File
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import org.json.JSONObject
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var fileResult: MethodChannel.Result? = null
    private var exportFile: File? = null
    private var reminderResult: MethodChannel.Result? = null
    private var reminderData: JSONObject? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val playback = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumiark/playback")
        PlaybackService.emit = { action, position -> playback.invokeMethod("action", mapOf("action" to action, "position" to position)) }
        playback.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "userPaused" -> { PlaybackService.cancelFocusResume(); result.success(null) }
                    "update" -> { PlaybackService.update(this, call.arguments as Map<*, *>); result.success(null) }
                    "stop" -> { PlaybackService.stop(this); result.success(null) }
                    "display" -> {
                        @Suppress("DEPRECATION")
                        val display = windowManager.defaultDisplay
                        val supported = if (Build.VERSION.SDK_INT >= 24) display.hdrCapabilities.supportedHdrTypes.toList() else emptyList()
                        val mode = if (Build.VERSION.SDK_INT >= 34) display.mode.supportedHdrTypes.toList() else null
                        result.success(mapOf("supported" to supported, "mode" to mode, "api" to Build.VERSION.SDK_INT))
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) { result.error("playback", "System media control unavailable", null) }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumiark/reminders")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "cancel" -> {
                            ReminderReceiver.cancel(this, call.argument<Int>("id") ?: 0)
                            result.success(null)
                        }
                        "schedule" -> {
                            if (reminderResult != null) {
                                result.error("busy", "Permission request in progress", null)
                            } else {
                                val data = JSONObject(call.arguments as Map<*, *>)
                                if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                    reminderResult = result
                                    reminderData = data
                                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4815)
                                } else {
                                    ReminderReceiver.schedule(this, data)
                                    result.success(true)
                                }
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) { result.error("reminder", "Cannot schedule reminder", null) }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumiark/files")
            .setMethodCallHandler { call, result ->
                if (fileResult != null) {
                    result.error("busy", "File picker is already open", null)
                } else try {
                    when (call.method) {
                        "save" -> {
                            val file = File(call.argument<String>("path") ?: "").canonicalFile
                            val root = File(applicationInfo.dataDir).canonicalFile
                            require(file.isFile && file.path.startsWith(root.path + File.separator))
                            exportFile = file
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = call.argument<String>("mime") ?: "application/octet-stream"
                                putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: file.name)
                            }
                            fileResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, 4813)
                        }
                        "open" -> {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = call.argument<String>("mime") ?: "application/json"
                            }
                            fileResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, 4814)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    fileResult = null
                    exportFile = null
                    result.error("file", "Cannot open document picker", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumiark/native_hdr")
            .setMethodCallHandler { call, result ->
                if (call.method != "play") {
                    result.notImplemented()
                } else if (pending != null) {
                    result.error("busy", "Native player is already open", null)
                } else {
                    val url = call.argument<String>("url") ?: ""
                    val uri = android.net.Uri.parse(url)
                    if (uri.scheme !in listOf("https", "http")) {
                        result.error("url", "Unsupported stream URL", null)
                    } else {
                        val intent = Intent(this, NativeHdrActivity::class.java)
                            .putExtra("url", url)
                            .putExtra("position", call.argument<Number>("position")?.toLong() ?: 0L)
                        try {
                            pending = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, 4812)
                        } catch (e: Exception) {
                            pending = null
                            result.error("activity", "Cannot open native player", null)
                        }
                    }
                }
            }
    }

    override fun onDestroy() {
        PlaybackService.emit = null
        if (isFinishing) PlaybackService.stop(this)
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4815) {
            val result = reminderResult
            val data = reminderData
            reminderResult = null
            reminderData = null
            if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED && data != null) {
                try { ReminderReceiver.schedule(this, data); result?.success(true) }
                catch (_: Exception) { result?.success(false) }
            } else result?.success(false)
        }
    }

    @Deprecated("Android activity result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 4812) {
            pending?.success(mapOf("position" to (data?.getLongExtra("position", 0L) ?: 0L)))
            pending = null
        }
        if (requestCode == 4813 || requestCode == 4814) {
            val result = fileResult
            val source = exportFile
            fileResult = null
            exportFile = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result?.success(null)
                return
            }
            Thread {
                try {
                    if (requestCode == 4813) {
                        requireNotNull(source).inputStream().use { input ->
                            requireNotNull(contentResolver.openOutputStream(uri)).use { input.copyTo(it) }
                        }
                        runOnUiThread { result?.success(true) }
                    } else {
                        val target = File.createTempFile("lumiark_import_", ".json", cacheDir)
                        requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                            target.outputStream().use { output ->
                                val buffer = ByteArray(8192)
                                var total = 0L
                                while (true) {
                                    val count = input.read(buffer)
                                    if (count < 0) break
                                    total += count
                                    require(total <= 100L * 1024 * 1024)
                                    output.write(buffer, 0, count)
                                }
                            }
                        }
                        runOnUiThread { result?.success(target.path) }
                    }
                } catch (e: Exception) {
                    runOnUiThread { result?.error("file", "Document transfer failed", null) }
                }
            }.start()
        }
    }
}
