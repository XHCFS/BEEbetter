package io.github.xhcfs.beebetter

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.provider.DocumentsContract
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import androidx.activity.result.contract.ActivityResultContracts.StartActivityForResult
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.Executors

/** Saves journals to a file or the person's own server and brings them back, away from the thread that draws. */
class Backups(private val app: FlutterFragmentActivity) {
    private val work = Executors.newSingleThreadExecutor()
    private lateinit var channel: MethodChannel
    private var asked: Pair<MethodCall, MethodChannel.Result>? = null
    private var from: Uri? = null
    @Volatile private var stop = false

    // they are apart because a file just made may be deleted again and one picked never
    private val create = app.registerForActivityResult(StartActivityForResult()) { got ->
        val uri = got.data?.data?.takeIf { got.resultCode == Activity.RESULT_OK }
        val (call, result) = asked ?: return@registerForActivityResult discard(uri, false) // the app was closed meanwhile
        asked = null
        if (uri == null) result.success(false) else run(result) { save(call, uri); true }
    }
    private val open = app.registerForActivityResult(StartActivityForResult()) { got ->
        val uri = got.data?.data?.takeIf { got.resultCode == Activity.RESULT_OK }
        val (_, result) = asked ?: return@registerForActivityResult
        asked = null
        from = uri
        if (uri == null) result.success(null) else run(result) {
            app.contentResolver.openInputStream(uri).use { Backup.sealed(Backup.head(it!!)) } ?: throw Damaged("not a backup")
        }
    }

    fun listen(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "beebetter/backup")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> ask(create, call, result, Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .setType(if (call.argument<String>("password") == null) "application/zip" else "application/octet-stream")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")))
                "pick" -> ask(open, call, result, Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"))
                "unpack" -> run(result) {
                    val uri = from ?: throw FileNotFoundException()
                    val size = app.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: 0
                    var done = 0L
                    unpacked { into ->
                        app.contentResolver.openInputStream(uri).use { file ->
                            Backup.read(file!!, call.argument<String>("password")?.let(Backup::Password), into) { n -> done += n; step(done, size) }
                        }
                    }
                }
                "server" -> run(result) { Own.state(app) }
                "connect" -> run(result) {
                    val p = place(call)
                    if (call.argument<Boolean>("claim") != true && p.mirror(app).taken()) "other" else {
                        if (stop) throw Stopped()
                        Own.use(app, p)
                        "ok"
                    }
                }
                "send" -> run(result) { Own.save(app, call.argument<Boolean>("claim") == true, ::step); true }
                "fetch" -> run(result) { val p = place(call); unpacked { p.mirror(app).load(it, ::step) } }
                "wifi" -> run(result) {
                    val p = place(null)
                    Own.use(app, Own.Place(p.address, p.user, p.pass, p.seal, call.arguments == true))
                    true
                }
                "forget" -> run(result) { Own.forget(app); true }
                "stop" -> { stop = true; result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    // the server in use, or the one just typed in
    private fun place(call: MethodCall?) = if (call?.argument<String>("address") == null) Own.place(app) ?: throw FileNotFoundException()
        else Own.Place(call.argument("address")!!, call.argument("user")!!, call.argument("pass")!!, call.argument("seal")!!, call.argument("wifi")!!)

    private fun ask(how: androidx.activity.result.ActivityResultLauncher<Intent>, call: MethodCall, result: MethodChannel.Result, intent: Intent) {
        if (asked != null) return result.error("busy", null, null)
        asked = call to result
        try {
            how.launch(intent.addCategory(Intent.CATEGORY_OPENABLE))
        } catch (_: android.content.ActivityNotFoundException) {
            asked = null
            result.error("picker", null, null)
        }
    }

    private fun run(result: MethodChannel.Result, job: () -> Any?) {
        stop = false
        app.window.addFlags(FLAG_KEEP_SCREEN_ON)
        work.execute {
            val answer = runCatching(job)
            app.runOnUiThread {
                app.window.clearFlags(FLAG_KEEP_SCREEN_ON)
                answer.fold(result::success) { result.error(Own.code(it), null, null) }
            }
        }
    }

    private var told = 0L
    private fun step(done: Long, all: Long) {
        if (stop) throw Stopped()
        val now = SystemClock.uptimeMillis()
        if (now - told < 100 || all <= 0) return
        told = now
        app.runOnUiThread { channel.invokeMethod("progress", (done.toDouble() / all).coerceIn(0.0, 1.0)) }
    }

    private fun save(call: MethodCall, to: Uri) {
        var begun = false
        try {
            val files = Backup.kept(app.filesDir, call.argument("journals"))
            val password = call.argument<String>("password")?.let(Backup::Password)
            val all = 2 * files.values.sumOf { it.length() }
            var done = 0L
            app.contentResolver.openOutputStream(to, "wt").use { out -> begun = true; Backup.write(out!!, files, password) { n -> done += n; step(done, all) } }
            // read back in full, as a backup that can't be read is worse than none
            val whole = app.contentResolver.openInputStream(to).use { Backup.read(it!!, password, null) { n -> done += n; step(done, all) } }
            if (!whole) throw Damaged("not all of it was written")
        } catch (e: Exception) {
            discard(to, begun)
            throw e
        }
    }

    // an empty or half-written file looks like a backup, but one picked to be replaced is still good until it is [begun]
    private fun discard(file: Uri?, begun: Boolean) {
        if (file != null) runCatching {
            val empty = app.contentResolver.openAssetFileDescriptor(file, "r").use { it!!.length } == 0L
            if (begun || empty) DocumentsContract.deleteDocument(app.contentResolver, file)
        }
    }

    private fun unpacked(fill: (File) -> Boolean): Map<String, Any> {
        val into = File(app.filesDir, "restore")
        into.deleteRecursively()
        into.mkdirs()
        try {
            return mapOf("path" to into.path, "whole" to fill(into))
        } catch (e: Exception) {
            into.deleteRecursively()
            throw e
        }
    }
}
