package io.github.xhcfs.beebetter

import android.app.UiModeManager
import android.os.Build
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "beebetter/screen")
            .setMethodCallHandler { call, result ->
                val on = call.arguments == true
                when (call.method) {
                    "keepOn" -> if (on) window.addFlags(FLAG_KEEP_SCREEN_ON) else window.clearFlags(FLAG_KEEP_SCREEN_ON)
                    // keeps a locked journal out of the recent apps preview, before Android 13 this blocks screenshots too
                    "hide" -> if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(!on)
                        else if (on) window.addFlags(FLAG_SECURE) else window.clearFlags(FLAG_SECURE)
                    // kept by Android, so the next launch screen already has the chosen theme
                    "theme" -> if (Build.VERSION.SDK_INT >= 31) getSystemService(UiModeManager::class.java).setApplicationNightMode(
                        when (call.arguments) {
                            "light" -> UiModeManager.MODE_NIGHT_NO
                            "dark" -> UiModeManager.MODE_NIGHT_YES
                            else -> UiModeManager.MODE_NIGHT_AUTO
                        })
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
    }
}
