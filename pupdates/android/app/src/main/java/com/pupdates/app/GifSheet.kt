package com.pupdates.app

import java.io.ByteArrayOutputStream
import java.security.MessageDigest
import java.util.zip.CRC32
import java.util.zip.Deflater
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Animated tag pictures, the same as the desktop app's gifsheet.py: Roblox shows only a GIF's first
 * frame, so a GIF becomes one sprite sheet (every frame in a grid on one PNG) plus the frame info
 * Puppy Admin plays as a flipbook (Tags.stepAnim). A still PNG of the first frame goes in the tag's
 * image field, so older Puppy Admin builds show a picture instead of the whole sheet.
 *
 * Limits (Tags.cleanAnim in Puppy Admin, tags.clean_anim, Tags.cleanAnim here): at most 64 frames
 * (longer GIFs keep 64 evenly spread frames, each lasting as long as the frames it stands for), a
 * sheet of at most 1024 x 1024, frames of at most 256 px, delays 20-10000 ms (0 or 10 ms = 100 ms).
 *
 * Pure Kotlin (the GIF decoder, scaling and the PNG encoder too), so it is checked on the plain JVM.
 */
object GifSheet {
    const val MAX_FRAMES = 64
    const val SHEET_MAX = 1024
    const val CELL_MAX = 256
    const val STILL_MAX = 420
    const val MAX_GIF = 15 * 1024 * 1024
    const val MAX_SOURCE_FRAMES = 2000
    const val TARGET_BYTES = 1024 * 1024
    const val DIR = "tags/anim/"

    class Gif(val width: Int, val height: Int, val frames: List<IntArray>, val delays: List<Int>, val sourceFrames: Int)
    class Sheet(val png: ByteArray, val still: ByteArray, val cols: Int, val rows: Int, val frames: Int, val w: Int, val h: Int,
                val delays: List<Int>, val sourceFrames: Int) {
        fun names(): Pair<String, String> = (DIR + sha1(png).take(16) + ".png") to (DIR + sha1(still).take(16) + "_still.png")
    }

    fun isGif(d: ByteArray) = d.size >= 6 && String(d, 0, 6, Charsets.US_ASCII).let { it == "GIF87a" || it == "GIF89a" }

    fun fixDelay(ms: Int?): Int = if (ms == null || ms <= 10) 100 else ms.coerceIn(20, 10000)

    /** (kept frame indices, their delays): over the limit, evenly spread frames, the loop keeps its length */
    fun pickFrames(delays: List<Int?>, limit: Int = MAX_FRAMES): Pair<List<Int>, List<Int>> {
        val n = delays.size
        if (n <= limit) return (0 until n).toList() to delays.map { fixDelay(it) }
        val idx = (0 until limit).map { (it.toLong() * n / limit).toInt() }
        val out = idx.mapIndexed { k, i ->
            val j = if (k + 1 < limit) idx[k + 1] else n
            fixDelay((i until j).sumOf { fixDelay(delays[it]) })
        }
        return idx to out
    }

    /** (cols, rows, w, h): frames as large as they can be (never above the original or 256 px) on one sheet <= 1024 x 1024 */
    fun grid(n: Int, width: Int, height: Int, sheet: Int = SHEET_MAX, cell: Int = CELL_MAX, scaleCap: Double = 1.0): IntArray {
        var best: DoubleArray? = null
        var pick = intArrayOf(1, n)
        var scale = 1.0
        for (cols in 1..n) {
            val rows = (n + cols - 1) / cols
            val s = minOf(scaleCap, sheet.toDouble() / (cols * width), sheet.toDouble() / (rows * height), cell.toDouble() / max(width, height))
            val key = doubleArrayOf(s, -(cols * rows - n).toDouble(), -abs(cols - rows).toDouble())
            val b = best
            if (b == null || key[0] > b[0] || (key[0] == b[0] && (key[1] > b[1] || (key[1] == b[1] && key[2] > b[2])))) {
                best = key; pick = intArrayOf(cols, rows); scale = s
            }
        }
        return intArrayOf(pick[0], pick[1], max(1, (width * scale).toInt()), max(1, (height * scale).toInt()))
    }

    /** which frame shows tMs into the loop */
    fun frameAt(delays: List<Int>, tMs: Long): Int {
        val total = delays.sum()
        if (total <= 0) return 0
        var t = tMs % total
        for ((i, d) in delays.withIndex()) {
            if (t < d) return i
            t -= d
        }
        return delays.size - 1
    }

    /** (x, y, w, h) of frame i on the sheet */
    fun frameBox(cols: Int, w: Int, h: Int, i: Int) = intArrayOf((i % cols) * w, (i / cols) * h, w, h)

    // ------------------------------------------------------------------ GIF decoding
    private class Reader(val d: ByteArray) {
        var p = 0
        fun u8(): Int { if (p >= d.size) throw Core.PupError("That GIF is cut short"); return d[p++].toInt() and 0xFF }
        fun u16(): Int = u8() or (u8() shl 8)
        fun skip(n: Int) { p += n; if (p > d.size) throw Core.PupError("That GIF is cut short") }
        fun blocks(keep: ByteArrayOutputStream?) {
            while (true) {
                val n = u8()
                if (n == 0) return
                if (p + n > d.size) throw Core.PupError("That GIF is cut short")
                keep?.write(d, p, n)
                p += n
            }
        }
    }

    private fun palette(r: Reader, size: Int): IntArray = IntArray(size) { (0xFF shl 24) or (r.u8() shl 16) or (r.u8() shl 8) or r.u8() }

    /** frame delays (raw ms, null when unset) without decoding pixels */
    private fun scan(data: ByteArray): Triple<Int, Int, List<Int?>> {
        val r = Reader(data)
        r.skip(6)
        val w = r.u16(); val h = r.u16(); val packed = r.u8(); r.skip(2)
        if (packed and 0x80 != 0) r.skip(3 * (2 shl (packed and 7)))
        val delays = ArrayList<Int?>()
        var pending: Int? = null
        loop@ while (r.p < data.size) {
            when (r.u8()) {
                0x21 -> {
                    if (r.u8() == 0xF9) {
                        val n = r.u8(); val start = r.p
                        if (n >= 4) { r.u8(); pending = r.u16() * 10 }
                        r.p = start + n
                        r.blocks(null)
                    } else r.blocks(null)
                }
                0x2C -> {
                    r.skip(8); val p = r.u8()
                    if (p and 0x80 != 0) r.skip(3 * (2 shl (p and 7)))
                    r.u8(); r.blocks(null)
                    delays.add(pending); pending = null
                    if (delays.size > MAX_SOURCE_FRAMES) break@loop
                }
                0x3B -> break@loop
                else -> break@loop   // junk after the last frame: keep what was read
            }
        }
        return Triple(w, h, delays)
    }

    /** LZW (GIF's flavour) into palette indices */
    fun lzw(data: ByteArray, minCode: Int, count: Int): ByteArray {
        val out = ByteArray(count)
        if (minCode < 1 || minCode > 11) return out
        val clear = 1 shl minCode
        val eoi = clear + 1
        val prefix = IntArray(4096)
        val suffix = ByteArray(4096)
        val stack = ByteArray(4097)
        for (i in 0 until clear) suffix[i] = i.toByte()
        var size = minCode + 1
        var next = clear + 2
        var old = -1
        var first = 0
        var bits = 0
        var datum = 0
        var pos = 0
        var op = 0
        while (op < count) {
            while (bits < size) {
                if (pos >= data.size) return out
                datum = datum or ((data[pos++].toInt() and 0xFF) shl bits)
                bits += 8
            }
            var code = datum and ((1 shl size) - 1)
            datum = datum ushr size
            bits -= size
            if (code == clear) { size = minCode + 1; next = clear + 2; old = -1; continue }
            if (code == eoi) break
            if (old == -1) {
                if (code >= clear) break
                out[op++] = suffix[code]; old = code; first = code; continue
            }
            if (code > next) break
            val inCode = code
            var sp = 0
            if (code == next) { stack[sp++] = first.toByte(); code = old }
            while (code >= clear) { stack[sp++] = suffix[code]; code = prefix[code] }
            first = suffix[code].toInt() and 0xFF
            stack[sp++] = first.toByte()
            if (next < 4096) {
                prefix[next] = old; suffix[next] = first.toByte(); next++
                if (next == (1 shl size) && size < 12) size++
            }
            while (sp > 0 && op < count) out[op++] = stack[--sp]
            old = inCode
        }
        return out
    }

    /** every frame put together the way browsers show it (disposal, transparency, interlacing); only `keep` frames are copied */
    fun decode(data: ByteArray, limit: Int = MAX_FRAMES): Gif {
        if (data.size > MAX_GIF) throw Core.PupError("That GIF is bigger than ${MAX_GIF / (1024 * 1024)} MB")
        if (!isGif(data)) throw Core.PupError("That file is not a GIF")
        val (W, H, rawDelays) = scan(data)
        if (rawDelays.size < 2) throw Core.PupError("That GIF has one frame: use it as a normal picture (PNG is safest)")
        if (rawDelays.size > MAX_SOURCE_FRAMES || W > 4096 || H > 4096 || W < 1 || H < 1)
            throw Core.PupError("That GIF is too large (at most $MAX_SOURCE_FRAMES frames and 4096 x 4096)")
        val (keep, delays) = pickFrames(rawDelays, limit)
        val wanted = keep.toHashSet()
        val r = Reader(data)
        r.skip(6); r.skip(4)
        val packed = r.u8(); r.skip(2)
        val global = if (packed and 0x80 != 0) palette(r, 2 shl (packed and 7)) else null
        val canvas = IntArray(W * H)
        val frames = ArrayList<IntArray>()
        var disposal = 0; var transparent = -1
        var index = 0
        loop@ while (r.p < data.size && index < rawDelays.size) {
            when (r.u8()) {
                0x21 -> {
                    if (r.u8() == 0xF9) {
                        val n = r.u8(); val start = r.p
                        if (n >= 4) {
                            val p = r.u8(); r.u16(); val t = r.u8()
                            disposal = (p shr 2) and 7
                            transparent = if (p and 1 != 0) t else -1
                        }
                        r.p = start + n
                        r.blocks(null)
                    } else r.blocks(null)
                }
                0x2C -> {
                    val fx = r.u16(); val fy = r.u16(); val fw = r.u16(); val fh = r.u16(); val p = r.u8()
                    val local = if (p and 0x80 != 0) palette(r, 2 shl (p and 7)) else null
                    val pal = local ?: global ?: IntArray(256) { (0xFF shl 24) or (it * 0x010101) }
                    val minCode = r.u8()
                    val buf = ByteArrayOutputStream()
                    r.blocks(buf)
                    val saved = if (disposal == 3) canvas.copyOf() else null
                    val px = lzw(buf.toByteArray(), minCode, fw * fh)
                    val rowsOrder = if (p and 0x40 != 0) interlaced(fh) else IntArray(fh) { it }
                    for (srcRow in 0 until fh) {
                        val y = fy + rowsOrder[srcRow]
                        if (y < 0 || y >= H) continue
                        for (x in 0 until fw) {
                            val cx = fx + x
                            if (cx >= W) break
                            val ci = px[srcRow * fw + x].toInt() and 0xFF
                            if (ci == transparent || ci >= pal.size) continue
                            canvas[y * W + cx] = pal[ci]
                        }
                    }
                    if (index in wanted) frames.add(canvas.copyOf())
                    when (disposal) {
                        2 -> for (y in max(0, fy) until min(H, fy + fh)) for (x in max(0, fx) until min(W, fx + fw)) canvas[y * W + x] = 0
                        3 -> saved?.copyInto(canvas)
                    }
                    disposal = 0; transparent = -1
                    index++
                }
                0x3B -> break@loop
                else -> break@loop
            }
        }
        if (frames.size < 2) throw Core.PupError("Could not read the GIF's frames")
        return Gif(W, H, frames, delays.take(frames.size), rawDelays.size)
    }

    /** source row order of an interlaced image: entry k = which row the k-th stored row is */
    fun interlaced(h: Int): IntArray {
        val out = IntArray(h)
        var k = 0
        for ((start, step) in listOf(0 to 8, 4 to 8, 2 to 4, 1 to 2)) {
            var y = start
            while (y < h) { out[k++] = y; y += step }
        }
        return out
    }

    // ------------------------------------------------------------------ pixels
    /** area-average shrink (alpha-weighted, so see-through edges keep their colour) */
    fun shrink(src: IntArray, sw: Int, sh: Int, dw: Int, dh: Int): IntArray {
        if (sw == dw && sh == dh) return src
        val out = IntArray(dw * dh)
        for (y in 0 until dh) {
            val y0 = y * sh / dh; val y1 = max(y0 + 1, (y + 1) * sh / dh)
            for (x in 0 until dw) {
                val x0 = x * sw / dw; val x1 = max(x0 + 1, (x + 1) * sw / dw)
                var a = 0L; var r = 0L; var g = 0L; var b = 0L; var n = 0
                for (yy in y0 until min(y1, sh)) for (xx in x0 until min(x1, sw)) {
                    val c = src[yy * sw + xx]
                    val al = (c ushr 24) and 0xFF
                    a += al; r += ((c shr 16) and 0xFF) * al; g += ((c shr 8) and 0xFF) * al; b += (c and 0xFF) * al; n++
                }
                out[y * dw + x] = if (a == 0L) 0 else
                    ((a / n).toInt() shl 24) or ((r / a).toInt() shl 16) or ((g / a).toInt() shl 8) or (b / a).toInt()
            }
        }
        return out
    }

    /** RGBA PNG (per-row filter chosen by the smallest sum, deflate level 9) */
    fun png(px: IntArray, w: Int, h: Int): ByteArray {
        val raw = ByteArray(w * 4)
        val prev = ByteArray(w * 4)
        val rows = ByteArrayOutputStream(w * h * 4 + h)
        val cand = Array(5) { ByteArray(w * 4) }
        for (y in 0 until h) {
            for (x in 0 until w) {
                val c = px[y * w + x]
                raw[x * 4] = (c shr 16).toByte(); raw[x * 4 + 1] = (c shr 8).toByte(); raw[x * 4 + 2] = c.toByte(); raw[x * 4 + 3] = (c ushr 24).toByte()
            }
            var bestF = 0; var bestSum = Long.MAX_VALUE
            for (f in 0..4) {
                val o = cand[f]
                var sum = 0L
                for (i in raw.indices) {
                    val a = if (i >= 4) raw[i - 4].toInt() and 0xFF else 0
                    val b = prev[i].toInt() and 0xFF
                    val c = if (i >= 4) prev[i - 4].toInt() and 0xFF else 0
                    val v = raw[i].toInt() and 0xFF
                    val pred = when (f) { 0 -> 0; 1 -> a; 2 -> b; 3 -> (a + b) / 2; else -> paeth(a, b, c) }
                    val out = (v - pred) and 0xFF
                    o[i] = out.toByte()
                    sum += if (out < 128) out else 256 - out
                }
                if (sum < bestSum) { bestSum = sum; bestF = f }
            }
            rows.write(bestF); rows.write(cand[bestF])
            raw.copyInto(prev)
        }
        val def = Deflater(9)
        def.setInput(rows.toByteArray()); def.finish()
        val z = ByteArrayOutputStream()
        val chunk = ByteArray(64 * 1024)
        while (!def.finished()) { val n = def.deflate(chunk); z.write(chunk, 0, n) }
        def.end()
        val out = ByteArrayOutputStream()
        out.write(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A))
        fun chunk(type: String, body: ByteArray) {
            val t = type.toByteArray(Charsets.US_ASCII)
            out.write(be(body.size)); out.write(t); out.write(body)
            val crc = CRC32(); crc.update(t); crc.update(body)
            out.write(be(crc.value.toInt()))
        }
        chunk("IHDR", be(w) + be(h) + byteArrayOf(8, 6, 0, 0, 0))
        chunk("IDAT", z.toByteArray())
        chunk("IEND", ByteArray(0))
        return out.toByteArray()
    }

    private fun paeth(a: Int, b: Int, c: Int): Int {
        val p = a + b - c
        val pa = abs(p - a); val pb = abs(p - b); val pc = abs(p - c)
        return if (pa <= pb && pa <= pc) a else if (pb <= pc) b else c
    }

    private fun be(v: Int) = byteArrayOf((v ushr 24).toByte(), (v ushr 16).toByte(), (v ushr 8).toByte(), v.toByte())

    // ------------------------------------------------------------------ GIF writing (the tag preview download)
    /** an endlessly looping GIF of opaque ARGB frames; each frame gets its own 256-colour palette */
    fun encodeGif(frames: List<IntArray>, w: Int, h: Int, delaysMs: List<Int>): ByteArray {
        val out = ByteArrayOutputStream()
        fun u16(v: Int) { out.write(v and 0xFF); out.write((v shr 8) and 0xFF) }
        out.write("GIF89a".toByteArray(Charsets.US_ASCII)); u16(w); u16(h); out.write(0); out.write(0); out.write(0)
        out.write(byteArrayOf(0x21, 0xFF.toByte(), 11)); out.write("NETSCAPE2.0".toByteArray(Charsets.US_ASCII))
        out.write(byteArrayOf(3, 1, 0, 0, 0))
        for ((i, px) in frames.withIndex()) {
            val (pal, idx) = quantize(px)
            out.write(byteArrayOf(0x21, 0xF9.toByte(), 4, (1 shl 2).toByte()))
            u16(if (frames.size > 1) maxOf(2, (delaysMs.getOrElse(i) { 100 } + 5) / 10) else 0)
            out.write(0); out.write(0)
            out.write(0x2C); u16(0); u16(0); u16(w); u16(h); out.write(0x80 or 7)
            for (k in 0 until 256) { val c = pal.getOrElse(k) { 0 }; out.write((c shr 16) and 0xFF); out.write((c shr 8) and 0xFF); out.write(c and 0xFF) }
            out.write(8)
            val data = lzwEncode(idx, 8)
            var p = 0
            while (p < data.size) { val n = minOf(255, data.size - p); out.write(n); out.write(data, p, n); p += n }
            out.write(0)
        }
        out.write(0x3B)
        return out.toByteArray()
    }

    /** (palette of up to 256 RGB colours, one index per pixel): the 256 most used 15-bit colours (averaged), others to the nearest */
    fun quantize(px: IntArray): Pair<IntArray, ByteArray> {
        val count = IntArray(32768); val sr = LongArray(32768); val sg = LongArray(32768); val sb = LongArray(32768)
        for (c in px) {
            val r = (c shr 16) and 0xFF; val g = (c shr 8) and 0xFF; val b = c and 0xFF
            val k = ((r shr 3) shl 10) or ((g shr 3) shl 5) or (b shr 3)
            count[k]++; sr[k] += r.toLong(); sg[k] += g.toLong(); sb[k] += b.toLong()
        }
        val used = (0 until 32768).filter { count[it] > 0 }.sortedByDescending { count[it] }
        val keys = used.take(256)
        val pal = IntArray(keys.size) { j -> val k = keys[j]; val n = count[k]; ((sr[k] / n).toInt() shl 16) or ((sg[k] / n).toInt() shl 8) or (sb[k] / n).toInt() }
        val map = IntArray(32768) { -1 }
        for ((j, k) in keys.withIndex()) map[k] = j
        val idx = ByteArray(px.size)
        for ((i, c) in px.withIndex()) {
            val r = (c shr 16) and 0xFF; val g = (c shr 8) and 0xFF; val b = c and 0xFF
            val k = ((r shr 3) shl 10) or ((g shr 3) shl 5) or (b shr 3)
            var j = map[k]
            if (j < 0) {
                var best = Int.MAX_VALUE
                for ((q, pc) in pal.withIndex()) {
                    val dr = r - ((pc shr 16) and 0xFF); val dg = g - ((pc shr 8) and 0xFF); val db = b - (pc and 0xFF)
                    val dist = dr * dr + dg * dg + db * db
                    if (dist < best) { best = dist; j = q }
                }
                map[k] = j
            }
            idx[i] = j.toByte()
        }
        return pal to idx
    }

    /** GIF LZW (codes up to 12 bits, a clear code when the table fills), bits packed low first */
    fun lzwEncode(idx: ByteArray, minCode: Int): ByteArray {
        val clear = 1 shl minCode; val eoi = clear + 1
        val out = ByteArrayOutputStream()
        var acc = 0L; var nbits = 0
        var size = minCode + 1
        fun emit(code: Int) {
            acc = acc or (code.toLong() shl nbits); nbits += size
            while (nbits >= 8) { out.write((acc and 0xFF).toInt()); acc = acc ushr 8; nbits -= 8 }
        }
        val table = HashMap<Int, Int>(8192)
        var next = clear + 2
        emit(clear)
        if (idx.isEmpty()) { emit(eoi); if (nbits > 0) out.write((acc and 0xFF).toInt()); return out.toByteArray() }
        var cur = idx[0].toInt() and 0xFF
        for (i in 1 until idx.size) {
            val b = idx[i].toInt() and 0xFF
            val key = (cur shl 8) or b
            val found = table[key]
            if (found != null) { cur = found; continue }
            emit(cur)
            if (next < 4096) {
                table[key] = next
                if (next == (1 shl size) && size < 12) size++
                next++
            } else {
                emit(clear); table.clear(); next = clear + 2; size = minCode + 1
            }
            cur = b
        }
        emit(cur)
        emit(eoi)
        if (nbits > 0) out.write((acc and 0xFF).toInt())
        return out.toByteArray()
    }

    fun sha1(d: ByteArray): String = MessageDigest.getInstance("SHA-1").digest(d).joinToString("") { "%02x".format(it) }

    /** the sheet + still from GIF bytes (redrawn smaller while the sheet is over 1 MB: every viewer downloads it) */
    fun make(data: ByteArray): Sheet {
        val gif = decode(data)
        val n = gif.frames.size
        val k = min(1.0, STILL_MAX.toDouble() / max(gif.width, gif.height))
        val sw = max(1, (gif.width * k).toInt()); val sh = max(1, (gif.height * k).toInt())
        val still = png(shrink(gif.frames[0], gif.width, gif.height, sw, sh), sw, sh)
        var cap = 1.0
        var result: Sheet? = null
        repeat(6) {
            if (result != null) return@repeat
            val (cols, rows, w, h) = grid(n, gif.width, gif.height, scaleCap = cap).let { listOf(it[0], it[1], it[2], it[3]) }
            val sheetW = cols * w
            val px = IntArray(sheetW * rows * h)
            for ((i, f) in gif.frames.withIndex()) {
                val cell = shrink(f, gif.width, gif.height, w, h)
                val ox = (i % cols) * w; val oy = (i / cols) * h
                for (y in 0 until h) System.arraycopy(cell, y * w, px, (oy + y) * sheetW + ox, w)
            }
            val bytes = png(px, sheetW, rows * h)
            if (bytes.size <= TARGET_BYTES || w <= 16 || it == 5) result = Sheet(bytes, still, cols, rows, n, w, h, gif.delays, gif.sourceFrames)
            else cap = min(cap, w.toDouble() / gif.width) * 0.8
        }
        return result!!
    }
}
