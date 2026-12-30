package io.github.xhcfs.beebetter

import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "beebetter/screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "keepOn") return@setMethodCallHandler result.notImplemented()
                if (call.arguments == true) window.addFlags(FLAG_KEEP_SCREEN_ON) else window.clearFlags(FLAG_KEEP_SCREEN_ON)
                result.success(null)
            }
    }
}
