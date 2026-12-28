package xyz.irinsho.irinsho_app

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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

    @Deprecated("Android activity result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 4812) {
            pending?.success(mapOf("position" to (data?.getLongExtra("position", 0L) ?: 0L)))
            pending = null
        }
    }
}
