package io.github.xhcfs.beebetter

import java.io.DataInputStream
import java.io.File
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.Collections
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class ServerTest {
    @get:Rule val temp = TemporaryFolder()
    private val held: MutableMap<String, ByteArray> = Collections.synchronizedMap(HashMap())
    private val log = Collections.synchronizedList(ArrayList<String>())
    @Volatile private var answer: Int? = null
    @Volatile private var breakAt: String? = null
    private val server = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))

    @Before fun start() {
        thread { while (true) (try { server.accept() } catch (_: IOException) { return@thread }).use(::serve) }
    }

    @After fun stop() = server.close()

    // one request, with just enough HTTP for a client that behaves
    private fun serve(s: Socket) = runCatching {
        val from = DataInputStream(s.getInputStream().buffered())
        @Suppress("DEPRECATION") val head = generateSequence { from.readLine()?.ifEmpty { null } }.toList()
        val (method, path) = head[0].split(' ')
        fun header(name: String) = head.firstOrNull { it.startsWith("$name: ", true) }?.substringAfter(": ")
        val body = ByteArray(header("Content-Length")?.toInt() ?: 0).also(from::readFully)
        val name = path.substringAfterLast('/')
        log += "$method ${if (name.startsWith(Mirror.LIST)) "list" else "file"}"
        val code = answer ?: when {
            header("Authorization") != "Basic bGV0Omlu" -> 401
            // what arrived until then replaces what was there
            breakAt == log.last() -> { if (method == "PUT") held[name] = body.copyOf(body.size / 2); 503 }
            method == "PUT" -> { held[name] = body; 201 }
            name !in held -> 404
            method == "DELETE" -> { held.remove(name); 204 }
            else -> 200
        }
        val out = if (code == 200) held[name]!! else ByteArray(0)
        val length = if (code == 204) "" else "Content-Length: ${out.size}\r\n"
        s.getOutputStream().apply {
            write("HTTP/1.1 $code x\r\n${length}Location: http://127.0.0.1:${server.localPort}/elsewhere\r\nConnection: close\r\n\r\n".toByteArray())
            write(out)
            flush()
        }
    }

    private fun mirror(phone: String = "phone-1", password: String = "correct horse", login: String = "bGV0Omlu") =
        Mirror(Folder("http://127.0.0.1:${server.localPort}/bee", login), Backup.Password(password), phone)

    private val root by lazy { temp.newFolder() }
    private fun file(name: String, text: String, time: Long = 1_000_000) = File(root, name).apply {
        parentFile!!.mkdirs()
        writeText(text)
        setLastModified(time)
    }
    private fun files() = Backup.kept(root)
    private fun loaded(m: Mirror, whole: Boolean = true): Map<String, String> {
        val into = temp.newFolder()
        assertEquals(whole, m.load(into) { _, _ -> })
        return into.walk().filter { it.isFile }.associate { it.relativeTo(into).path to it.readText() }
    }

    private val walk = "journals/a/2026/12/31/t/entry.md"
    private val voice = "journals/a/2026/12/31/t/voice/1.wav"

    @Before fun fill() {
        file("journals/a/journal.json", "{}")
        file(walk, "Met Omar")
        file(voice, "x".repeat(200_000))
    }

    @Test fun `only what is new is sent and only what is gone is deleted`() {
        mirror().save(files())
        assertEquals(listOf("GET list", "GET list", "PUT list", "PUT list", "PUT file", "PUT file", "PUT file", "PUT list", "PUT list"), log)
        assertEquals(files().mapValues { it.value.readText() }, loaded(mirror()))
        log.clear()
        mirror().save(files())
        assertEquals(listOf("GET list"), log)
        log.clear()
        file(walk, "Met Omar and Noor", 2_000_000)
        File(root, voice).delete()
        mirror().save(files())
        assertEquals(listOf("GET list", "PUT file", "PUT list", "PUT list", "DELETE file", "DELETE file"), log)
        assertEquals("Met Omar and Noor", loaded(mirror())[walk])
        assertEquals(4, held.size)
    }

    @Test fun `the server learns nothing it could read`() {
        mirror().save(files())
        for ((name, bytes) in held) {
            assertTrue(name, name in listOf(Mirror.LIST, Mirror.SPARE) || Regex("[0-9a-f]{64}").matches(name))
            val text = String(bytes, Charsets.ISO_8859_1)
            for (word in listOf("Omar", "journal", "entry", "xxxx", "correct")) assertFalse(text.contains(word))
        }
    }

    @Test fun `a save that breaks off leaves the last good state and finishes later`() {
        mirror().save(files())
        file(walk, "Second", 2_000_000)
        for (at in listOf("PUT file", "PUT list")) {
            breakAt = at
            assertEquals(503, assertThrows(Refused::class.java) { mirror().save(files()) }.code)
            assertEquals("Met Omar", loaded(mirror())[walk])
        }
        breakAt = "DELETE file"
        assertThrows(Refused::class.java) { mirror().save(files()) }
        breakAt = null
        assertEquals("Second", loaded(mirror())[walk])
        assertThrows(Stopped::class.java) { file(walk, "Third", 3_000_000); mirror().save(files()) { _, _ -> throw Stopped() } }
        assertEquals("Second", loaded(mirror())[walk])
    }

    @Test fun `a list that was cut off does not cost the journals`() {
        mirror().save(files())
        file(walk, "Second", 2_000_000)
        mirror().save(files())
        for (left in listOf(0, 60, 80)) {
            held[Mirror.LIST] = held[Mirror.LIST]!!.copyOf(left)
            assertEquals("Second", loaded(mirror())[walk])
            // the next save breaks off at the same place, and one after it has nothing new to send
            breakAt = "PUT list"
            assertThrows(Refused::class.java) { mirror().save(files()) }
            breakAt = null
            assertEquals("Second", loaded(mirror())[walk])
            mirror().save(files())
            assertTrue(held[Mirror.LIST]!!.size > 80)
            file(walk, "After $left", 3_000_000L + left)
            mirror().save(files())
            assertEquals("After $left", loaded(mirror())[walk])
            file(walk, "Second", 4_000_000L + left)
            mirror().save(files())
        }
        // the very first save may break off as well
        held.clear()
        held[Mirror.SPARE] = ByteArray(9)
        mirror().save(files())
        assertEquals("Second", loaded(mirror())[walk])
    }

    @Test fun `a long first save that is stopped goes on where it was`() {
        // three files of 20 MB, so the list is written once in between
        for (i in 1..3) file("journals/a/2026/12/31/t$i/voice/1.wav", "$i".repeat(20 shl 20))
        assertThrows(Stopped::class.java) { mirror().save(files()) { done, _ -> if (done > 50 shl 20) throw Stopped() } }
        log.clear()
        mirror().save(files())
        // the third big file and the small one after it
        assertEquals(2, log.count { it == "PUT file" })
        assertEquals(files().size, loaded(mirror()).size)
    }

    @Test fun `a phone without journals and a second phone change nothing`() {
        mirror().save(files())
        val before = held.toMap()
        mirror().save(emptyMap())
        assertThrows(Taken::class.java) { mirror("phone-2").save(files()) }
        assertTrue(mirror("phone-2").taken())
        assertFalse(mirror().taken())
        assertEquals(before, held)
        // a new phone that took the journals over goes on from there, and the old one stops
        File(root, voice).delete()
        mirror("phone-2").save(files(), claim = true)
        assertTrue(before.keys.all { it in held })
        assertThrows(Taken::class.java) { mirror().save(files()) }
        assertEquals(files().keys, loaded(mirror("phone-2")).keys)
    }

    @Test fun `a wrong password or login and other answers are told apart`() {
        mirror().save(files())
        assertThrows(WrongPassword::class.java) { mirror(password = "wrong horse").save(files()) }
        assertEquals(401, assertThrows(Refused::class.java) { mirror(login = "no").save(files()) }.code)
        // nothing follows the server to another address, where the login would go along
        answer = 302
        log.clear()
        assertEquals(302, assertThrows(Refused::class.java) { mirror().save(files()) }.code)
        assertEquals(1, log.size)
        answer = null
        for (list in listOf(Mirror.LIST, Mirror.SPARE)) held[list] = "<html>hello</html>".toByteArray()
        assertThrows(Damaged::class.java) { mirror().save(files()) }
    }

    @Test fun `files a server lost, changed or swapped are left out and told`() {
        mirror().save(files())
        val good = held.toMap()
        val ids = held.keys.filter { !it.startsWith(Mirror.LIST) }
        held.remove(ids[0])
        assertEquals(2, loaded(mirror(), whole = false).size)
        held.putAll(good)
        held[ids[1]] = held[ids[1]]!!.clone().also { it[it.size - 1] = (it.last().toInt() xor 1).toByte() }
        assertEquals(2, loaded(mirror(), whole = false).size)
        held.putAll(good)
        held[ids[0]] = good[ids[1]]!!
        assertEquals(2, loaded(mirror(), whole = false).size)

        // the salt of one file is damaged, which must not be taken for a wrong password
        held.clear()
        mirror().save(files())
        held.entries.first { !it.key.startsWith(Mirror.LIST) }.value.let { it[10] = (it[10] + 1).toByte() }
        assertEquals(2, loaded(mirror(), whole = false).size)
    }
}
