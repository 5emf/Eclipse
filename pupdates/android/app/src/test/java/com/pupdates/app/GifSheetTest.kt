package com.pupdates.app

import java.util.Base64
import java.util.zip.CRC32
import java.util.zip.Inflater
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** Animated tag pictures: the GIF decoder (checked against Pillow's frames), the sheet maths, the PNG encoder, cleanAnim, the upload. */
class GifSheetTest {
    // A: ImageMagick, interlaced, cropped frames; B: Pillow, transparent with disposal 2. hash* = Pillow's frames
    private val gifA = Base64.getDecoder().decode("R0lGODlhKAAeAPIDAPoeHgDIABQoyP///wAAAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQEBQAAACH/C0ltYWdlTWFnaWNrDmdhbW1hPTAuNDU0NTQ1ACwAAAAAKAAeAEADRxi63P6QiUmrvThXwDvXYCiOZGmKnneubOueUSzH75p2tXZ/ee//QNdsSCwaacGkMrgDLJvPXfS2rFqv2GxvwO16v+Cw2JsAACH5BAUFAAQAIf8LSW1hZ2VNYWdpY2sOZ2FtbWE9MC40NTQ1NDUALAAACgAoABQAQANCKKrU8K/JSau9OOvN8/jgsDAOBHRoqlKjIJnnerWvKd94rmNhH960EmQnCRJgxIYRmVzaktCodEqtSnzYTmvL7XITACH5BAUGAAQAIf8LSW1hZ2VNYWdpY2sOZ2FtbWE9MC40NTQ1NDUALAQACgAkABQAQANJSLJLDhC6Sau9OOtth/8aIyrjEwFcqq6VKEwnyloufM54rmsfOPkkF2NXM0V2jiIhhgw2jBKkktmsWq/YXq4HTHE9E6H4MsRWEgAh+QQFBwAEACH/C0ltYWdlTWFnaWNrDmdhbW1hPTAuNDU0NTQ1ACwDAAoAJQAUAEADUEi6JO4LSMmqvTjrrYb3zQNxmyhEE0CuLPENq4lOLSYrqVrv7Fe/FtNpAVM8eLsbIYdkKJlNo2hGiYaOuJR1y+UAra9iZer1SZUbn9A67GISACH5BAUIAAQAIf8LSW1hZ2VNYWdpY2sOZ2FtbWE9MC40NTQ1NDUALAIACgAmABQAQANWSLq88m+BOZu9OOvBc4eCJo4MGCpURa4MN5QQ25hSKmc0at+84lqx0Y8Akr2Ip55yVtRRlrAgIQWAOprTnTWXfXqO1tYw7OtEk8Yhl/fDKs0RskMuSgAAIfkEBQkABAAh/wtJbWFnZU1hZ2ljaw5nYW1tYT0wLjQ1NDU0NQAsBAAKACQAEwBAA1ZIutwkEC5Aqbs4kzFabNwjaGRJRpJSWUxYcp04mvSCzsQK1Ng9rTDexSUTwj5CBi7JPKF+labtqVpJFb5qVEGsZXOAoHJpJFKZYqQ0dF4P1NdY6npJAAA7")
    private val hashA = longArrayOf(4174420352L, 3649749888L, 1731343232L, 2957932416L, 951314304L, 3090409174L)
    private val gifB = Base64.getDecoder().decode("R0lGODlhDAAKAIEAAAAAAP//AAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQJDAAAACwAAAAADAAKAAAIHgABCBxIsKDBgQESBjgIQOHCgw4ZRmRIsaLFiwUDAgAh+QQJDAAAACwCAAIABAAEAIEAAAD//wAAAAAAAAAICQADCBxIsGCAgAAh+QQJDAAAACwEAAIABAAEAIEAAAD//wAAAAAAAAAICQADCBxIsGCAgAAh+QQJDAAAACwGAAIABAAEAIEAAAD//wAAAAAAAAAICQADCBxIsGCAgAA7")
    private val hashB = longArrayOf(1130299392L, 2401173504L, 3403612160L, 4137615360L)

    /** a minimal PNG reader for the RGBA 8-bit files GifSheet writes (Android's test classpath has no javax.imageio) */
    private class Png(val width: Int, val height: Int, val px: IntArray) { fun getRGB(x: Int, y: Int) = px[y * width + x] }

    private fun readPng(d: ByteArray): Png {
        fun u32(i: Int) = ((d[i].toInt() and 0xFF) shl 24) or ((d[i + 1].toInt() and 0xFF) shl 16) or ((d[i + 2].toInt() and 0xFF) shl 8) or (d[i + 3].toInt() and 0xFF)
        assertArrayEquals(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A), d.copyOf(8))
        var p = 8
        var w = 0; var h = 0
        val idat = java.io.ByteArrayOutputStream()
        while (p < d.size) {
            val len = u32(p); val type = String(d, p + 4, 4, Charsets.US_ASCII)
            val crc = CRC32(); crc.update(d, p + 4, len + 4)
            assertEquals("CRC of $type", crc.value.toInt(), u32(p + 8 + len))
            when (type) {
                "IHDR" -> { w = u32(p + 8); h = u32(p + 12); assertEquals(8, d[p + 16].toInt()); assertEquals(6, d[p + 17].toInt()) }
                "IDAT" -> idat.write(d, p + 8, len)
            }
            p += 12 + len
        }
        val inf = Inflater(); inf.setInput(idat.toByteArray())
        val raw = ByteArray(h * (w * 4 + 1)); var n = 0
        while (n < raw.size && !inf.finished()) n += inf.inflate(raw, n, raw.size - n)
        assertEquals(raw.size, n)
        val px = IntArray(w * h); val stride = w * 4
        val prev = ByteArray(stride); val cur = ByteArray(stride)
        for (y in 0 until h) {
            val f = raw[y * (stride + 1)].toInt()
            for (i in 0 until stride) {
                val v = raw[y * (stride + 1) + 1 + i].toInt() and 0xFF
                val a = if (i >= 4) cur[i - 4].toInt() and 0xFF else 0
                val b = prev[i].toInt() and 0xFF
                val c = if (i >= 4) prev[i - 4].toInt() and 0xFF else 0
                val pr = when (f) { 0 -> 0; 1 -> a; 2 -> b; 3 -> (a + b) / 2; 4 -> { val q = a + b - c; val pa = Math.abs(q - a); val pb = Math.abs(q - b); val pc = Math.abs(q - c); if (pa <= pb && pa <= pc) a else if (pb <= pc) b else c }; else -> error("filter $f") }
                cur[i] = (v + pr).toByte()
            }
            for (x in 0 until w) px[y * w + x] = ((cur[x * 4 + 3].toInt() and 0xFF) shl 24) or ((cur[x * 4].toInt() and 0xFF) shl 16) or ((cur[x * 4 + 1].toInt() and 0xFF) shl 8) or (cur[x * 4 + 2].toInt() and 0xFF)
            cur.copyInto(prev)
        }
        return Png(w, h, px)
    }

    private fun hash(px: IntArray): Long {
        var s = 0L
        for (v in px) s = (s * 31 + (v.toLong() and 0xFFFFFFFFL)) and 0xFFFFFFFFL
        return s
    }

    @Test fun decodesLikePillow() {
        val a = GifSheet.decode(gifA)
        assertEquals(6, a.frames.size)
        assertEquals(listOf(50, 50, 60, 70, 80, 90), a.delays)
        assertArrayEquals(hashA, a.frames.map { hash(it) }.toLongArray())
        val b = GifSheet.decode(gifB)
        assertEquals(listOf(120, 120, 120, 120), b.delays)
        assertArrayEquals("transparency and disposal 2", hashB, b.frames.map { hash(it) }.toLongArray())
        assertEquals(0, b.frames[1][0])
        assertEquals(0xFFFFFF00.toInt(), b.frames[1][3 * 12 + 3])
        assertArrayEquals(intArrayOf(0, 4, 2, 6, 1, 3, 5, 7), GifSheet.interlaced(8))
    }

    @Test fun refusesWhatIsNotAnAnimatedGif() {
        for ((bytes, why) in listOf("hello world!".toByteArray() to "not a GIF", gifA.copyOf(40) to "cut short")) {
            try { GifSheet.decode(bytes); fail(why) } catch (e: Core.PupError) { assertTrue(e.message, e.message!!.contains(why)) }
        }
    }

    @Test fun framesGridAndTiming() {
        assertEquals(listOf(100, 100, 100, 20, 50, 10000), listOf(null, 0, 10, 11, 50, 99999).map { GifSheet.fixDelay(it) })
        val (idx, d) = GifSheet.pickFrames(List(150) { 40 })
        assertEquals(64, idx.size)
        assertEquals(listOf(0, 2, 4), idx.take(3))
        assertEquals(6000, d.sum())
        assertArrayEquals(intArrayOf(8, 8, 128, 128), GifSheet.grid(64, 500, 500))
        assertArrayEquals("small GIFs are never blown up", intArrayOf(2, 2, 20, 10), GifSheet.grid(4, 20, 10))
        val g = GifSheet.grid(10, 300, 200)
        assertTrue(g[0] * g[2] <= 1024 && g[1] * g[3] <= 1024 && g[0] * g[1] >= 10 && maxOf(g[2], g[3]) <= 256)
        val delays = listOf(100, 50, 200)
        assertEquals(listOf(0, 0, 1, 1, 2, 0, 1), listOf(0L, 99L, 100L, 149L, 150L, 350L, 3600L).map { GifSheet.frameAt(delays, it) })
        assertArrayEquals(intArrayOf(256, 400, 256, 200), GifSheet.frameBox(4, 256, 200, 9))
    }

    @Test fun pngRoundTrip() {
        val px = IntArray(7 * 5) { i -> if (i % 3 == 0) 0 else (0xFF shl 24) or (i * 7 shl 16) or (255 - i shl 8) or (i * 3) }
        val img = readPng(GifSheet.png(px, 7, 5))
        assertEquals(7, img.width)
        for (i in px.indices) {
            val got = img.getRGB(i % 7, i / 7)
            if (px[i] == 0) assertEquals(0, got ushr 24) else assertEquals(px[i], got)
        }
    }

    @Test fun makesASheet() {
        val s = GifSheet.make(gifA)
        assertEquals(6, s.frames)
        assertEquals(listOf(50, 50, 60, 70, 80, 90), s.delays)
        val sheet = readPng(s.png)
        assertEquals(s.cols * s.w, sheet.width)
        assertEquals(s.rows * s.h, sheet.height)
        val frames = GifSheet.decode(gifA).frames
        val box = GifSheet.frameBox(s.cols, s.w, s.h, 2)
        assertEquals("frame 3's red square where frameBox says", frames[2][13 * 40 + 13], sheet.getRGB(box[0] + 13, box[1] + 13))
        val still = readPng(s.still)
        assertEquals(40, still.width)
        val (sheetPath, stillPath) = s.names()
        assertTrue(sheetPath.startsWith("tags/anim/") && stillPath.endsWith("_still.png"))
    }

    private val anim = JSONObject().put("sheet", "https://raw.githubusercontent.com/x.png").put("src", "https://s.png").put("cols", 4).put("rows", 3)
        .put("frames", 10).put("w", 256).put("h", 200).put("delays", JSONArray(listOf(100, 50, 0, 99999, "x")))

    @Test fun cleanAnimMatchesPuppyAdmin() {
        val c = Tags.cleanAnim(anim, "https://s.png")!!
        assertEquals(listOf(100, 50, 20, 10000, 100, 100, 100, 100, 100, 100), Tags.delays(c))
        assertNull("belongs to one image", Tags.cleanAnim(anim, "https://other.png"))
        for ((k, v) in listOf("sheet" to "http://x.png", "frames" to 1, "frames" to 13, "w" to 300, "h" to 400, "cols" to 2.5, "cols" to true)) {
            assertNull(k, Tags.cleanAnim(JSONObject(anim.toString()).put(k, v), "https://s.png"))
        }
        val t = Tags.clean(JSONObject().put("name", "x").put("pfp", JSONObject().put("mode", "custom").put("image", "https://s.png").put("anim", anim)))
        assertEquals(10, t.getJSONObject("pfp").getJSONObject("anim").getInt("frames"))
        val moved = Tags.clean(JSONObject().put("name", "x").put("pfp", JSONObject().put("mode", "custom").put("image", "https://new.png").put("anim", anim)))
        assertTrue(!moved.getJSONObject("pfp").has("anim"))
        assertTrue("tags without one stay as they were", !Tags.clean(JSONObject().put("name", "x")).getJSONObject("backdrop").has("anim"))
        val box = TagLook.animBox(c, 0.1)
        assertArrayEquals("100 ms in: the second frame", intArrayOf(256, 0, 256, 200), box)
    }

    @Test fun writesGifsThatReadBack() {
        // a noisy picture (thousands of LZW codes: code-size growth and table clears) and a flat one
        var seed = 12345
        fun rnd(): Int { seed = seed * 1103515245 + 12345; return (seed ushr 16) and 0x7FFF }
        val w = 160; val h = 120
        val pal = IntArray(200) { (0xFF shl 24) or ((it * 37 % 256) shl 16) or ((it * 91 % 256) shl 8) or (it * 53 % 256) }
        val noisy = IntArray(w * h) { pal[rnd() % pal.size] }
        val flat = IntArray(w * h) { if (it % w < w / 2) 0xFF2050A0.toInt() else 0xFFF0C030.toInt() }
        val gif = GifSheet.encodeGif(listOf(noisy, flat), w, h, listOf(120, 80))
        val back = GifSheet.decode(gif)
        assertEquals(listOf(120, 80), back.delays)
        assertArrayEquals("200 colours fit the palette exactly", noisy, back.frames[0])
        assertArrayEquals(flat, back.frames[1])
        val busy = IntArray(64 * 64) { (0xFF shl 24) or (it * 997 and 0xFFFFFF) }   // 4096 colours: mapped to the nearest of 256
        val q = GifSheet.decode(GifSheet.encodeGif(listOf(busy, busy), 64, 64, listOf(50, 50))).frames[0]
        var worst = 0
        for (i in busy.indices) for (sh in intArrayOf(16, 8, 0)) worst = maxOf(worst, Math.abs(((busy[i] shr sh) and 0xFF) - ((q[i] shr sh) and 0xFF)))
        assertTrue("nearest colours stay close (worst channel error $worst)", worst < 96)
        assertEquals(0, GifSheet.lzwEncode(ByteArray(0), 8).size.let { if (it > 0) 0 else 1 })
    }

    @Test fun previewFramePlan() {
        val anim = JSONObject().put("sheet", "https://x/s.png").put("src", "https://x/still.png").put("cols", 2).put("rows", 1)
            .put("frames", 2).put("w", 10).put("h", 10).put("delays", JSONArray(listOf(120, 80)))
        fun tag(rainbow: Boolean, withAnim: Boolean) = Tags.clean(JSONObject().put("name", "T").put("text", "Pup").put("rainbow", rainbow)
            .put("pfp", JSONObject().put("mode", "custom").put("image", "https://x/still.png").apply { if (withAnim) put("anim", anim) }))
        assertEquals(listOf(0L to 0L), TagLook.framePlan(tag(false, false)))
        assertEquals("one animated picture keeps its own frame times", listOf(0L to 120L, 120L to 80L), TagLook.framePlan(tag(false, true)))
        val rainbow = TagLook.framePlan(tag(true, false))
        assertEquals(80, rainbow.size)
        assertEquals(50L to 50L, rainbow[1])
        assertEquals(4000L, TagLook.framePlan(tag(true, true)).size * 50L)
        val avatar = tag(false, true).also { it.getJSONObject("pfp").put("mode", "avatar") }
        assertEquals(null to null, TagLook.animations(avatar))
    }

    @Test fun uploadsTheSheetAndTheStill() {
        val puts = mutableListOf<Pair<String, String?>>()
        var answer = 201
        val http = Core.Http { method, url, headers, body ->
            puts.add(url to headers["Authorization"])
            assertEquals("PUT", method)
            assertNotNull(JSONObject(String(body!!, Charsets.UTF_8)).optString("content"))
            Core.Response(answer, "{}")
        }
        val s = GifSheet.make(gifB)
        val (image, a) = Tags.uploadSheet(http, s, "ghp_good")
        assertEquals(2, puts.size)
        assertTrue(puts.all { it.first.startsWith(Tags.FILES_API + GifSheet.DIR) && it.second == "Bearer ghp_good" })
        assertTrue(image.startsWith(Tags.RAW + GifSheet.DIR) && image.endsWith("_still.png"))
        assertEquals(image, a.getString("src"))
        assertEquals(4, a.getInt("frames"))
        answer = 422
        Tags.uploadSheet(http, s, "ghp_good")   // already there: the same file, fine
        answer = 401
        try { Tags.uploadSheet(http, s, "ghp_bad"); fail() } catch (e: Core.PupError) { assertTrue(e.message!!.contains("refused")) }
        try { Tags.putFile(http, "x", ByteArray(1), ""); fail() } catch (e: Core.PupError) { assertTrue(e.message!!.contains("token")) }
    }
}
