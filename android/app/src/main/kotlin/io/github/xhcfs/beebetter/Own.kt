package io.github.xhcfs.beebetter

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.io.File
import java.io.FileNotFoundException
import java.net.ConnectException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.security.KeyStore
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.net.ssl.SSLException
import kotlin.concurrent.thread
import org.json.JSONObject

/**
 * The person's own server and the copy the app keeps there.
 * The passwords are stored under a key that stays in the phone's key store, so the file they are in is worth nothing elsewhere.
 */
object Own {
    private const val KEY = "own-server"
    private const val JOB = 614

    class Place(val address: String, val user: String, val pass: String, val seal: String, val wifi: Boolean) {
        init {
            val url = java.net.URL(address)
            require(url.protocol == "https" && url.host.isNotEmpty() && url.userInfo == null && url.query == null && url.ref == null)
        }

        fun mirror(c: Context) = Mirror(
            Folder(address, if (user.isEmpty() && pass.isEmpty()) null else Base64.encodeToString("$user:$pass".toByteArray(), Base64.NO_WRAP)),
            Backup.Password(seal),
            phone(c),
        )
    }

    private fun prefs(c: Context) = c.getSharedPreferences("server", Context.MODE_PRIVATE)

    // tells this phone from another one that saves to the same folder
    @Synchronized private fun phone(c: Context) = prefs(c).run {
        getString("phone", null) ?: UUID.randomUUID().toString().also { edit().putString("phone", it).commit() }
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY, null) as SecretKey?)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(KEY, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build(),
            )
            generateKey()
        }
    }

    /** The server in use, null when there is none or its passwords can't be read anymore. */
    fun place(c: Context): Place? = try {
        prefs(c).getString("place", null)?.let { Base64.decode(it, Base64.NO_WRAP) }?.let { all ->
            val open = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, all, 0, 12)) }
            JSONObject(String(open.doFinal(all, 12, all.size - 12))).run {
                Place(getString("address"), getString("user"), getString("pass"), getString("seal"), getBoolean("wifi"))
            }
        }
    } catch (_: Exception) {
        null
    }

    fun use(c: Context, p: Place) = synchronized(prefs(c)) {
        // a save under way still goes to the server before this one
        c.getSystemService(JobScheduler::class.java).cancel(JOB)
        val text = JSONObject(mapOf("address" to p.address, "user" to p.user, "pass" to p.pass, "seal" to p.seal, "wifi" to p.wifi)).toString()
        val seal = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val all = seal.iv + seal.doFinal(text.toByteArray())
        prefs(c).edit().putString("place", Base64.encodeToString(all, Base64.NO_WRAP)).remove("held").remove("error").commit()
    }

    fun forget(c: Context) = synchronized(prefs(c)) {
        c.getSystemService(JobScheduler::class.java).cancel(JOB)
        prefs(c).edit().remove("place").remove("held").remove("error").remove("saved").commit()
        KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.deleteEntry(KEY)
    }

    /** What the settings page shows, null when no server is in use. */
    fun state(c: Context): Map<String, Any?>? {
        val prefs = prefs(c)
        if (!prefs.contains("place")) return null
        val place = place(c) ?: return mapOf("address" to "", "user" to "", "wifi" to true, "saved" to null, "error" to "forgotten")
        return mapOf(
            "address" to place.address,
            "user" to place.user,
            "wifi" to place.wifi,
            "saved" to prefs.getLong("saved", 0).takeIf { it > 0 },
            "error" to prefs.getString("error", null),
        )
    }

    // sizes and times are enough to see a change, and quick to read
    private fun look(files: Map<String, File>) = MessageDigest.getInstance("SHA-256").run {
        for ((name, file) in files) update("$name ${file.length()} ${file.lastModified()}\n".toByteArray())
        Base64.encodeToString(digest(), Base64.NO_WRAP)
    }

    /** Makes the server in use hold what the phone holds. One save at a time, whoever asks. */
    @Synchronized fun save(c: Context, claim: Boolean = false, step: (Long, Long) -> Unit) {
        val prefs = prefs(c)
        val used = prefs.getString("place", null)
        val p = place(c) ?: throw FileNotFoundException()
        // says nothing about another server that came into use meanwhile
        fun note(what: SharedPreferences.Editor.() -> Unit) = synchronized(prefs) {
            if (prefs.getString("place", null) == used) prefs.edit().apply(what).commit()
        }
        try {
            val files = Backup.kept(c.filesDir)
            val look = look(files)
            p.mirror(c).save(files, claim, step)
            note { putString("held", look).putLong("saved", System.currentTimeMillis()).remove("error") }
        } catch (e: Exception) {
            // being stopped is no fault, the next save goes on
            if (e !is Stopped) note { putString("error", code(e)) }
            throw e
        }
    }

    /** Saves in the background once there is a network for it, when anything changed. */
    fun later(c: Context) {
        val p = place(c) ?: return
        if (look(Backup.kept(c.filesDir)) == prefs(c).getString("held", null)) return
        c.getSystemService(JobScheduler::class.java).schedule(
            JobInfo.Builder(JOB, ComponentName(c, ServerJob::class.java))
                .setRequiredNetworkType(if (p.wifi) JobInfo.NETWORK_TYPE_UNMETERED else JobInfo.NETWORK_TYPE_ANY)
                // most often the app is only left for a moment
                .setMinimumLatency(10_000)
                .setBackoffCriteria(60_000, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .setPersisted(true)
                .build(),
        )
    }

    /** One word for what went wrong, which the app turns into a sentence. */
    fun code(e: Throwable): String = when (e) {
        is WrongPassword -> "password"
        is Stopped -> "stopped"
        is NoSpace -> "space"
        is Damaged -> "damaged"
        is Taken -> "taken"
        is Empty -> "empty"
        is Missing -> "folder"
        is Refused -> when (e.code) {
            401, 403 -> "login"
            in 300..399 -> "moved"
            413, 507 -> "full"
            else -> "server"
        }
        is SSLException -> "unsafe"
        is UnknownHostException, is ConnectException, is SocketTimeoutException, is SocketException -> "offline"
        else -> "failed"
    }
}

/** The save Android runs once the app was left and the network is right. */
class ServerJob : JobService() {
    private var stop = AtomicBoolean()

    override fun onStartJob(job: JobParameters): Boolean {
        val stop = AtomicBoolean().also { this.stop = it }
        thread {
            val again = try {
                if (Own.place(this) != null) Own.save(this) { _, _ -> if (stop.get()) throw Stopped() }
                false
            } catch (e: Exception) {
                // the rest needs the person, who sees it in the settings
                Own.code(e) in setOf("offline", "server", "failed")
            }
            if (!stop.get()) jobFinished(job, again)
        }
        return true
    }

    override fun onStopJob(job: JobParameters): Boolean {
        stop.set(true)
        return true
    }
}
