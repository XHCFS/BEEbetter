package io.github.xhcfs.beebetter

import android.app.UiModeManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.BinaryCodec
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import kotlin.concurrent.thread

class MainActivity : FlutterFragmentActivity() {
    private var scrub: Scrub? = null
    private val backups = Backups(this)
    private var widgets: MethodChannel? = null
    // what a widget was tapped for, until the app takes it
    private var asked: String? = null

    override fun onCreate(state: Bundle?) {
        if (state == null) asked = Ask.by(intent)
        super.onCreate(state)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        asked = Ask.by(intent) ?: return
        widgets?.invokeMethod("tap", null)
    }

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
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        backups.listen(messenger)
        widgets = MethodChannel(messenger, "beebetter/widget").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> result.success(asked.also { asked = null })
                    "keep" -> {
                        PromptWidget.keep(this@MainActivity, call.argument("days")!!, call.argument("rest")!!)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        BasicMessageChannel(messenger, "beebetter/asset", BinaryCodec.INSTANCE, messenger.makeBackgroundTaskQueue())
            .setMessageHandler { name, reply -> reply.reply(name?.let { asset(Charsets.UTF_8.decode(it).toString()) }) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "beebetter/scrub")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "to" -> {
                        val path = call.argument<String>("path")!!
                        val at = call.argument<Double>("at")!!
                        if (scrub?.path != path) {
                            quiet()
                            scrub = Scrub(path, at).apply { start() }
                        }
                        scrub?.at = at
                    }
                    "stop" -> quiet()
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
    }

    // unpacks a model away from the thread that draws, straight into memory the app can read without another copy
    private fun asset(name: String): ByteBuffer = assets.open("flutter_assets/$name").use {
        val all = ByteBuffer.allocateDirect(it.available())
        val part = ByteArray(1 shl 16)
        while (true) {
            val n = it.read(part)
            if (n < 0) return all
            all.put(part, 0, n)
        }
        all
    }

    private fun quiet() {
        scrub?.held = false
        scrub = null
    }

    // a disc still coasting when the app is left is not heard anymore
    override fun onStop() {
        quiet()
        thread { Own.later(applicationContext) }
        super.onStop()
    }
}
