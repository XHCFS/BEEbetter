package io.github.xhcfs.beebetter

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** The server answered, but not with what was asked for. */
class Refused(val code: Int) : IOException("answer $code")

/** The server has no such file or folder. */
class Missing(name: String) : IOException(name)

/** There is nothing in the folder yet. */
class Empty : IOException()

/** The folder already holds the journals of another phone. */
class Taken : IOException()

/** A WebDAV folder on somebody's own server. */
class Folder(address: String, private val login: String?) {
    private val address = address.trimEnd('/') + "/"

    private fun <T> ask(method: String, name: String, send: ((HttpURLConnection) -> Unit)? = null, use: (HttpURLConnection) -> T): T {
        val link = URL(address + name).openConnection() as HttpURLConnection
        try {
            link.connectTimeout = 20_000
            link.readTimeout = 60_000
            link.useCaches = false
            // the login must not follow the server to another address
            link.instanceFollowRedirects = false
            link.requestMethod = method
            if (login != null) link.setRequestProperty("Authorization", "Basic $login")
            link.setRequestProperty("User-Agent", "BEEbetter")
            send?.invoke(link)
            val code = link.responseCode
            if (code == 404 || code == 409 || code == 410) throw Missing(name)
            if (code !in 200..299) throw Refused(code)
            // closed instead of disconnected, the connection serves the next file too, and setting one up is most of the wait
            return use(link).also { link.inputStream.close() }
        } catch (e: IOException) {
            link.disconnect()
            throw e
        }
    }

    fun <T> get(name: String, use: (InputStream) -> T): T = ask("GET", name) { use(it.inputStream) }

    fun put(name: String, size: Long, write: (OutputStream) -> Unit) {
        fun send() = ask("PUT", name, {
            it.doOutput = true
            it.setFixedLengthStreamingMode(size)
            it.setRequestProperty("Content-Type", "application/octet-stream")
            it.outputStream.use(write)
        }) {}
        try {
            send()
        } catch (e: IOException) {
            if (e is Refused || e is Missing || e is Stopped) throw e
            // a connection that was kept open may have been closed by the server meanwhile
            send()
        }
    }

    fun delete(name: String) = try {
        ask("DELETE", name) {}
    } catch (_: Missing) {
        // already gone
    }
}

/**
 * Keeps the files of the app on a server, sealed, sending only what is new.
 *
 * The folder holds one sealed file per version of a file, named so that its name tells nothing,
 * and a sealed list, [LIST], of which name belongs to which file.
 * The list is sent after the files it speaks of and before the old ones go, so it never points at nothing.
 * There are two of it, [LIST] and [SPARE], as sending one may break off and nothing else tells the files apart.
 */
class Mirror(private val folder: Folder, private val password: Backup.Password, private val phone: String) {
    private class Kept(val size: Long, val time: Long, val id: String)

    // the list that could be read, which is only written over once the other one is whole
    private var good = LIST

    /** What the folder holds, null when it is empty. The first line of the list names the phone it came from. */
    private fun list(): Pair<String, Map<String, Kept>>? = try {
        list(LIST)
    } catch (first: IOException) {
        if (first !is Missing && first !is Damaged) throw first
        try {
            list(SPARE).also { good = SPARE }
        } catch (e: IOException) {
            if (e !is Missing && e !is Damaged) throw e
            if (first is Damaged) throw first
            null
        }
    }

    private fun list(name: String): Pair<String, Map<String, Kept>> {
        val text = folder.get(name) { from ->
            val out = ByteArrayOutputStream()
            Backup.each(Backup.unseal(from, password)) { part, n -> out.write(part, 0, n) }
            String(out.toByteArray())
        }
        val lines = text.split('\n')
        if (!lines[0].startsWith("BEEBETTER 1 ")) throw Damaged("list")
        val files = lines.drop(1).filter { it.isNotEmpty() }.associate { line ->
            val (id, size, time, name) = line.split(' ', limit = 4).also { if (it.size < 4) throw Damaged("list") }
            if (!Regex("[0-9a-f]{64}").matches(id)) throw Damaged("list")
            name to Kept(size.toLongOrNull() ?: throw Damaged("list"), time.toLongOrNull() ?: throw Damaged("list"), id)
        }
        return lines[0].substring(12) to files
    }

    /** Whether the folder holds the journals of another phone. */
    fun taken() = list()?.let { it.first != phone } ?: false

    // the name a file goes by on the server, and its size
    private fun name(from: InputStream): Pair<String, Long> {
        val hash = MessageDigest.getInstance("SHA-256")
        var size = 0L
        Backup.each(from) { part, n -> hash.update(part, 0, n); size += n }
        return password.lastOrFresh().part("name", hash.digest()).joinToString("") { "%02x".format(it) } to size
    }

    // a few at a time, as small files mostly wait for an answer
    private fun <T> together(all: Collection<T>, job: (T) -> Unit) {
        val pool = Executors.newFixedThreadPool(4)
        try {
            for (one in all.map { pool.submit { job(it) } }) one.get()
        } catch (e: ExecutionException) {
            throw e.cause!!
        } finally {
            pool.shutdownNow()
            // nothing may still write once this returns
            pool.awaitTermination(2, TimeUnit.MINUTES)
        }
    }

    /**
     * Makes the folder hold [files]. One of another phone is left alone, unless this phone just took its journals over
     * and says so with [claim]. [step] hears how many bytes of how many are done and may throw to stop.
     */
    fun save(files: Map<String, File>, claim: Boolean = false, step: (Long, Long) -> Unit = { _, _ -> }) {
        // a phone that lost its journals must not empty the server too
        if (files.isEmpty()) return
        val (owner, before) = list() ?: (phone to emptyMap<String, Kept>()).also { put(it.second) }
        if (owner != phone && !claim) throw Taken()
        val key = password.lastOrFresh()
        val now = ConcurrentHashMap<String, Kept>()
        val there = ConcurrentHashMap.newKeySet<String>().apply { before.values.mapTo(this) { it.id } }
        val fresh = files.filter { (name, file) ->
            val old = before[name]
            if (old != null && old.size == file.length() && old.time == file.lastModified()) now[name] = old
            !now.containsKey(name)
        }
        val total = fresh.values.sumOf { it.length() }
        val done = AtomicLong()
        step(0, total)
        var round = ArrayList<Map.Entry<String, File>>()
        var size = 0L
        for ((i, one) in fresh.entries.withIndex()) {
            round += one
            size += one.value.length()
            if (size < STEP && i < fresh.size - 1) continue
            together(round) { (name, file) ->
                // read once to name it and once to send it
                val time = file.lastModified()
                val (id, length) = file.inputStream().use(::name)
                if (there.add(id)) folder.put(id, Backup.sealedSize(length)) { out ->
                    val sealing = Backup.seal(out, key)
                    file.inputStream().use { from ->
                        Backup.each(from) { part, n ->
                            sealing.write(part, 0, n)
                            step(done.addAndGet(n.toLong()), total)
                        }
                    }
                    sealing.close()
                } else step(done.addAndGet(length), total)
                now[name] = Kept(length, time, id)
            }
            // a first save can take hours, so one that is stopped goes on from about here
            if (i < fresh.size - 1) put(before + now)
            round = ArrayList()
            size = 0
        }
        val gone = before.values.mapTo(HashSet()) { it.id } - now.values.mapTo(HashSet()) { it.id }
        if (fresh.isEmpty() && before.keys == now.keys && owner == phone && good == LIST) return
        put(now)
        // what another phone left stays, as this one may not have been able to read all of it
        if (owner == phone) for (id in gone) folder.delete(id)
    }

    private fun put(files: Map<String, Kept>) {
        val text = "BEEBETTER 1 $phone\n" + files.entries.sortedBy { it.key }.joinToString("") { (name, k) -> "${k.id} ${k.size} ${k.time} $name\n" }
        val bytes = text.toByteArray()
        for (list in if (good == LIST) arrayOf(SPARE, LIST) else arrayOf(LIST, SPARE)) {
            folder.put(list, Backup.sealedSize(bytes.size.toLong())) { out -> Backup.seal(out, password.lastOrFresh()).use { it.write(bytes) } }
        }
    }

    /** Brings everything the folder holds into the empty folder [into] and returns whether all of it was there. */
    fun load(into: File, step: (Long, Long) -> Unit): Boolean {
        val files = list()?.second?.ifEmpty { null } ?: throw Empty()
        val total = files.values.sumOf { it.size }
        val done = AtomicLong()
        val whole = AtomicBoolean(true)
        together(files.entries) { (name, kept) ->
            val to = Backup.place(name)?.let { File(into, it) } ?: return@together whole.set(false)
            try {
                folder.get(kept.id) { from -> Backup.unpack(Backup.unseal(from, password), to, into) { n -> step(done.addAndGet(n.toLong()), total) } }
                // a server could hand out one file for another
                if (to.inputStream().use(::name).first != kept.id) throw Damaged("another file")
            } catch (e: IOException) {
                // the list opened with this password, so a file that doesn't is damaged
                if (e !is Missing && e !is Damaged && e !is WrongPassword) throw e
                to.delete()
                whole.set(false)
            }
        }
        return whole.get()
    }

    companion object {
        const val LIST = "beebetter.list"
        const val SPARE = "beebetter.list.new"
        private const val STEP = 32L shl 20
    }
}
