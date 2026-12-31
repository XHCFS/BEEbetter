package io.github.xhcfs.beebetter

import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.EOFException
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.io.PushbackInputStream
import java.nio.ByteBuffer
import java.security.GeneralSecurityException
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.Normalizer
import java.util.zip.Deflater
import java.util.zip.ZipEntry
import java.util.zip.ZipException
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class Damaged(why: String) : IOException(why)
class WrongPassword : IOException()
class NoSpace : IOException()
class Stopped : IOException()

/**
 * Journals in one zip, sealed when there is a password.
 *
 * A sealed file starts with [MARK], a random salt, how many rounds the password went through, a check of it
 * and a random name for the file, which gives every file a key of its own.
 * The content follows in pieces of 64 KiB, each encrypted with AES-256-GCM under its own number.
 * The last piece says so, which is how a file that was cut short is noticed.
 * tools/open_backup.py opens one without the app.
 */
object Backup {
    private const val MARK = "BEEBAK1\n"
    private const val PIECE = 1 shl 16
    private const val TAG = 16
    private const val ROUNDS = 600_000
    private const val HEAD = 60
    private const val LIST = "backup.json"

    /** Where the files of a journal exported by an older version go, as they sat at the top of its zip. */
    private const val OLD = "imported"

    /** The files in [home] a backup holds, by their names in it: some [journals], or all of them with the prompt packs. */
    fun kept(home: File, journals: List<String>? = null): Map<String, File> {
        val from = journals?.map { File(home, "journals/$it") } ?: listOf(File(home, "journals"), File(home, "packs"))
        // a file still being written has a name of its own until it is whole
        return from.flatMap { it.walk() }.filter { it.isFile && it.extension != "tmp" }
            .associateBy { it.relativeTo(home).invariantSeparatorsPath }.toSortedMap()
    }

    /** Writes [files] to [out] under their names. [step] hears the bytes that went by and may throw to stop. */
    fun write(out: OutputStream, files: Map<String, File>, password: Password?, step: (Int) -> Unit) {
        val body = if (password == null) out else seal(out, password.fresh())
        ZipOutputStream(BufferedOutputStream(body, PIECE)).use { zip ->
            zip.setLevel(Deflater.BEST_SPEED)
            for ((name, file) in files) {
                zip.putNextEntry(ZipEntry(name).apply { time = file.lastModified() })
                file.inputStream().use { from -> each(from) { part, n -> zip.write(part, 0, n); step(n) } }
                zip.closeEntry()
            }
            // comes last, so a backup without it is known to be incomplete
            zip.putNextEntry(ZipEntry(LIST))
            zip.write("""{"version":1,"files":${files.size}}""".toByteArray())
            zip.closeEntry()
        }
    }

    /** Whether a file that starts with [head] is a sealed backup, null when it is no backup at all. */
    fun sealed(head: ByteArray): Boolean? = when {
        head.contentEquals(MARK.toByteArray()) -> true
        head.size > 1 && head[0] == 'P'.code.toByte() && head[1] == 'K'.code.toByte() -> false
        else -> null
    }

    fun head(input: InputStream) = ByteArray(MARK.length).let { it.copyOf(fill(input, it)) }

    /**
     * Unpacks a backup into the empty folder [into], or only checks it when there is none.
     * Returns whether all of it was there. A damaged one still gives the files before the damage.
     */
    fun read(input: InputStream, password: Password?, into: File?, step: (Int) -> Unit = {}): Boolean {
        val whole = BufferedInputStream(input, PIECE)
        whole.mark(MARK.length)
        val sealed = sealed(head(whole)) ?: throw Damaged("not a backup")
        whole.reset()
        val body = if (sealed) unseal(whole, password ?: throw WrongPassword()) else whole
        var files = 0
        var expected: Int? = null
        var old = false
        try {
            val zip = ZipInputStream(body)
            while (true) {
                val entry = zip.nextEntry ?: break
                if (entry.isDirectory) continue
                if (entry.name == LIST) {
                    val list = ByteArray(1000).let { String(it, 0, fill(zip, it)) }
                    expected = Regex("\"files\":(\\d{1,9})").find(list)?.groupValues?.get(1)?.toInt()
                    continue
                }
                if (entry.name == "journal.json") old = true
                // a name that points anywhere else is left out, and the count then tells
                val to = place(entry.name) ?: continue
                if (into == null) each(zip) { _, n -> step(n) } else unpack(zip, File(into, to), into, step)
                files++
            }
            // the seal also covers what follows the last file
            each(body) { _, _ -> }
        } catch (e: IOException) {
            if (files == 0 || e !is ZipException && e !is EOFException && e !is Damaged) throw if (e is ZipException || e is EOFException) Damaged("${e.message}") else e
            return false
        } catch (e: IllegalArgumentException) {
            // a name that is no text at all
            if (files == 0) throw Damaged("${e.message}")
            return false
        }
        if (files == 0 && expected == null) throw Damaged("not a backup")
        // older exports carried no list
        return if (expected == null) old else expected == files
    }

    internal fun unpack(from: InputStream, to: File, into: File, step: (Int) -> Unit) {
        if (!to.canonicalPath.startsWith(into.canonicalPath + File.separator)) throw Damaged("a file outside the backup")
        to.parentFile!!.mkdirs()
        try {
            to.outputStream().use { out ->
                each(from) { part, n ->
                    // the phone needs some room to itself
                    if (into.usableSpace < 100L shl 20) throw NoSpace()
                    out.write(part, 0, n)
                    step(n)
                }
            }
        } catch (e: IOException) {
            to.delete()
            throw e
        }
    }

    /** The place of a file in the unpacked folder, null when it has none. */
    internal fun place(name: String): String? {
        val path = if (name.startsWith("journals/") || name.startsWith("packs/")) name else "journals/$OLD/$name"
        val parts = path.split('/')
        val safe = parts.size in 2..9 && parts.all { p ->
            p.isNotEmpty() && p != "." && p != ".." && p.toByteArray().size <= 255 && p.none { it < ' ' || it == '\\' }
        }
        return path.takeIf { safe && if (parts[0] == "packs") parts.size == 2 && path.endsWith(".beepack") else parts.size > 2 }
    }

    internal inline fun each(from: InputStream, use: (ByteArray, Int) -> Unit) {
        val part = ByteArray(1 shl 16)
        while (true) {
            val n = from.read(part)
            if (n < 0) return
            use(part, n)
        }
    }

    // reads until the array is full or the file ends
    internal fun fill(from: InputStream, part: ByteArray): Int {
        var n = 0
        while (n < part.size) {
            val got = from.read(part, n, part.size - n)
            if (got < 0) break
            n += got
        }
        return n
    }

    /** PBKDF2 with HMAC-SHA256 for one 32-byte key, as Android has it built in only from version 8. */
    internal fun derive(password: ByteArray, salt: ByteArray, rounds: Int): ByteArray {
        val mac = mac(password)
        val block = mac.doFinal(salt + byteArrayOf(0, 0, 0, 1))
        val key = block.clone()
        repeat(rounds - 1) {
            mac.update(block)
            mac.doFinal(block, 0)
            for (i in key.indices) key[i] = (key[i].toInt() xor block[i].toInt()).toByte()
        }
        return key
    }

    private fun mac(key: ByteArray) = Mac.getInstance("HmacSHA256").apply { init(SecretKeySpec(key, "HmacSHA256")) }
    internal fun random() = ByteArray(16).also { SecureRandom().nextBytes(it) }

    /** What a password becomes with one salt. Getting there is slow on purpose, so it is done once for many files. */
    class Key internal constructor(password: String, private val salt: ByteArray, private val rounds: Int) {
        // the same password can reach the app as different bytes from different keyboards
        private val main = derive(Normalizer.normalize(password, Normalizer.Form.NFKC).toByteArray(), salt, rounds)
        val check = part("check").copyOf(16)
        val head get() = MARK.toByteArray() + salt + ByteBuffer.allocate(4).putInt(rounds).array() + check
        fun part(use: String, of: ByteArray = ByteArray(0)): ByteArray = mac(main).run { update(use.toByteArray()); doFinal(of) }
        internal fun fits(salt: ByteArray, rounds: Int) = this.rounds == rounds && this.salt.contentEquals(salt)
    }

    /** A password with the last key it became. */
    class Password(private val text: String) {
        private var last: Key? = null
        fun fresh() = Key(text, random(), ROUNDS).also { last = it }
        @Synchronized internal fun lastOrFresh() = last ?: fresh()
        @Synchronized internal fun key(salt: ByteArray, rounds: Int, check: ByteArray): Key {
            val key = last?.takeIf { it.fits(salt, rounds) } ?: if (text.isEmpty()) throw WrongPassword() else Key(text, salt, rounds)
            if (!MessageDigest.isEqual(key.check, check)) throw WrongPassword()
            return key.also { last = it }
        }
    }

    fun seal(out: OutputStream, key: Key): OutputStream = Sealing(out, key)
    fun unseal(from: InputStream, password: Password): InputStream = Unsealing(from, password)

    /** How long [plain] bytes are once sealed. */
    fun sealedSize(plain: Long) = HEAD + plain + TAG * maxOf(1, (plain + PIECE - 1) / PIECE)

    // no two files share a key, so the pieces of one can simply be numbered
    private fun cipher(mode: Int, key: SecretKeySpec, head: ByteArray, number: Long, last: Boolean) = Cipher.getInstance("AES/GCM/NoPadding").apply {
        init(mode, key, GCMParameterSpec(8 * TAG, ByteBuffer.allocate(12).putLong(number).put(11, if (last) 1 else 0).array()))
        updateAAD(head)
    }

    private fun own(key: Key, head: ByteArray) = SecretKeySpec(key.part("seal", head.copyOfRange(HEAD - 16, HEAD)), "AES")

    private class Sealing(private val out: OutputStream, key: Key) : OutputStream() {
        private val head = key.head + random()
        private val own = own(key, head)
        private val piece = ByteArray(PIECE)
        private var size = 0
        private var number = 0L
        private var open = true

        init {
            out.write(head)
        }

        override fun write(b: Int) = write(byteArrayOf(b.toByte()), 0, 1)
        override fun write(b: ByteArray, off: Int, len: Int) {
            var at = off
            while (at < off + len) {
                // a full piece waits until more follows, as it may be the last
                if (size == PIECE) put(false)
                val n = minOf(PIECE - size, off + len - at)
                b.copyInto(piece, size, at, at + n)
                size += n
                at += n
            }
        }

        private fun put(last: Boolean) {
            out.write(cipher(Cipher.ENCRYPT_MODE, own, head, number++, last).doFinal(piece, 0, size))
            size = 0
        }

        override fun close() {
            if (!open) return
            open = false
            out.use { put(true) }
        }
    }

    private class Unsealing(from: InputStream, password: Password) : InputStream() {
        private val from = PushbackInputStream(from, 1)
        private val own: SecretKeySpec
        private val head = ByteArray(HEAD)
        private val sealed = ByteArray(PIECE + TAG)
        private var piece = ByteArray(0)
        private var at = 0
        private var number = 0L
        private var last = false

        init {
            if (fill(this.from, head) < HEAD || sealed(head.copyOf(MARK.length)) != true) throw Damaged("no sealed file")
            val rounds = ByteBuffer.wrap(head, 24, 4).int
            // a changed file must not keep the phone busy for hours
            if (rounds !in 1..10_000_000) throw Damaged("rounds")
            own = own(password.key(head.copyOfRange(MARK.length, 24), rounds, head.copyOfRange(28, 44)), head)
        }

        private fun next(): Boolean {
            while (at == piece.size) {
                if (last) return false
                val n = fill(from, sealed)
                if (n < TAG) throw Damaged("piece $number")
                val more = from.read()
                if (more < 0) last = true else from.unread(more)
                piece = try {
                    cipher(Cipher.DECRYPT_MODE, own, head, number++, last).doFinal(sealed, 0, n)
                } catch (e: GeneralSecurityException) {
                    throw Damaged("piece ${number - 1}")
                }
                at = 0
            }
            return true
        }

        override fun read(): Int = if (next()) piece[at++].toInt() and 0xff else -1
        override fun read(b: ByteArray, off: Int, len: Int): Int {
            if (len == 0) return 0
            if (!next()) return -1
            val n = minOf(len, piece.size - at)
            piece.copyInto(b, off, at, at + n)
            at += n
            return n
        }
    }
}
