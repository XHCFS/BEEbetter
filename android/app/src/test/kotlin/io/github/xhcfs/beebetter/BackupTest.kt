package io.github.xhcfs.beebetter

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class BackupTest {
    @get:Rule val temp = TemporaryFolder()
    private val password = "correct horse"

    private val names = mapOf(
        "journals/a-1/journal.json" to "{}".toByteArray(),
        "journals/a-1/2026/12/31/2026-12-31T09-00-00_walk/entry.md" to "Met Omar 🐝".toByteArray(),
        // longer than one sealed piece and hard to compress
        "journals/a-1/2026/12/31/2026-12-31T09-00-00_walk/voice/1.wav" to ByteArray(300_000).also { java.util.Random(1).nextBytes(it) },
        "packs/mine.beepack" to ByteArray(0),
    )

    private fun saved(password: String?): ByteArray {
        val from = temp.newFolder()
        val files = names.map { (name, bytes) -> name to File(from, name.hashCode().toString()).apply { writeBytes(bytes) } }.toMap()
        return ByteArrayOutputStream().also { Backup.write(it, files, password?.let(Backup::Password)) {} }.toByteArray()
    }

    private fun open(bytes: ByteArray, password: String?, into: File? = temp.newFolder()) = Backup.read(ByteArrayInputStream(bytes), password?.let(Backup::Password), into)

    private fun zip(vararg names: String) = ByteArrayOutputStream().also { out ->
        ZipOutputStream(out).use { z -> for (n in names) { z.putNextEntry(ZipEntry(n)); z.write(1); z.closeEntry() } }
    }.toByteArray()

    private fun File.files() = walk().filter { it.isFile }.associate { it.relativeTo(this).path to it.readBytes().toList() }

    @Test fun `everything comes back the same, sealed or not`() {
        for (p in listOf(null, password)) {
            val into = temp.newFolder()
            assertTrue(open(saved(p), p, into))
            assertEquals(names.mapValues { it.value.toList() }, into.files())
            assertTrue(open(saved(p), p, null))
        }
    }

    @Test fun `a sealed backup shows nothing without its password`() {
        val bytes = saved(password)
        assertFalse(String(bytes, Charsets.ISO_8859_1).contains("journal"))
        for (wrong in listOf(null, "correct horsE", "")) {
            val into = temp.newFolder()
            assertThrows(WrongPassword::class.java) { open(bytes, wrong, into) }
            assertTrue(into.files().isEmpty())
        }
        // two keyboards can write the same é differently
        val accents = ByteArrayOutputStream().also { Backup.write(it, emptyMap(), Backup.Password("caf\u00e9 caf\u00e9")) {} }.toByteArray()
        assertTrue(open(accents, "cafe\u0301 cafe\u0301"))
    }

    @Test fun `any changed or missing byte of a sealed backup is noticed`() {
        val bytes = saved(password)
        // one place in every part of the head and pieces from the first to the last
        for (at in listOf(8, 25, 28, 43, 44, 59, 60, 200, 65_620, 65_640, bytes.size - 1)) {
            val changed = bytes.clone().also { it[at] = (it[at].toInt() xor 1).toByte() }
            assertFalse("byte $at", runCatching { open(changed, password) }.getOrDefault(false))
        }
        // cut in the middle of a piece, right between two, and one that goes on after its end
        val head = 60
        for (cut in listOf(10, head, 5000, head + 65_552, head + 2 * 65_552, bytes.size - 1)) {
            assertFalse("cut at $cut", runCatching { open(bytes.copyOf(cut), password) }.getOrDefault(false))
        }
        assertFalse(open(bytes + 0, password))
    }

    @Test fun `a damaged one still gives the files before the damage and never half a file`() {
        val bytes = saved(password)
        val into = temp.newFolder()
        assertFalse(open(bytes.copyOf(200_000), password, into))
        assertEquals(names.keys.take(2).toSet(), into.files().keys)
        val plain = saved(null)
        val plainInto = temp.newFolder()
        assertFalse(open(plain.copyOf(200_000), null, plainInto))
        assertEquals(names.keys.take(2).toSet(), plainInto.files().keys)
    }

    @Test fun `names can't leave the folder`() {
        for (bad in listOf(
            "../a", "journals/../../a", "journals/x/../../../a", "/etc/a", "journals/x/", "journals//a", "journals/a", "packs/a.txt", "packs/a/b.beepack",
            "journals/x/a\\b", "journals/x/a\u0000b", "journals/x/./a", "packs/../prefs.beepack", "journals/x/" + "a".repeat(300), "prefs.json/..",
        )) assertNull(bad, Backup.place(bad))
        assertEquals("journals/x/journal.json", Backup.place("journals/x/journal.json"))
        val into = temp.newFolder("deep", "er")
        assertFalse(runCatching { open(zip("journals/x/journal.json", "../../escaped", "journals/x/../../../escaped"), null, into) }.getOrDefault(false))
        assertEquals(setOf("journals/x/journal.json"), into.files().keys)
        assertFalse(temp.root.walk().any { it.name == "escaped" })
    }

    @Test fun `an export from an older version is one journal`() {
        val into = temp.newFolder()
        assertTrue(open(zip("journal.json", "2026/12/31/t/entry.md"), null, into))
        assertEquals(setOf("journals/imported/journal.json", "journals/imported/2026/12/31/t/entry.md"), into.files().keys)
    }

    @Test fun `other files are no backup`() {
        for (other in listOf(ByteArray(0), "hello there".toByteArray(), zip(), zip("photo.jpg/.."))) {
            assertThrows(Damaged::class.java) { open(other, null) }
        }
        assertFalse(open(zip("photo.jpg"), null))
    }

    // a published answer for this password and salt
    @Test fun `the key is made as the standard says`() {
        val key = Backup.derive("passwd".toByteArray(), "salt".toByteArray(), 1).joinToString("") { "%02x".format(it) }
        assertEquals("55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc", key)
    }
}
