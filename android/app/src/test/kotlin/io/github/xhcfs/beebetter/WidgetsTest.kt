package io.github.xhcfs.beebetter

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetsTest {
    // with any other element the home screen says "Can't load widget"
    @Test
    fun `layouts hold only what a home screen can draw`() {
        val allowed = setOf("FrameLayout", "LinearLayout", "ImageView", "TextView")
        val layouts = File("src/main/res/layout").listFiles { file -> file.name.startsWith("widget_") }!!
        assertEquals(3, layouts.size)
        for (layout in layouts) {
            val all = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(layout).getElementsByTagName("*")
            for (i in 0 until all.length) assertTrue("${layout.name} has a ${all.item(i).nodeName}", all.item(i).nodeName in allowed)
        }
    }
}
