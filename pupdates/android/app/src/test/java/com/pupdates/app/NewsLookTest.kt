package com.pupdates.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NewsLookTest {
    // every letter 7 px at size 13, scaled with the size (a stand-in for the real font)
    private val measure: (String, Float, String) -> Float = { s, size, _ -> s.length * 7f * size / 13f }

    private fun news(vararg posts: JSONObject) = JSONObject().put("posts", JSONArray().apply { posts.forEach { put(it) } })

    @Test fun tagLineLikeTheGame() {
        val p = JSONObject().put("id", "a").put("pinned", true).put("tag", "Update").put("date", "2026-12-14")
        assertEquals("PINNED   UPDATE   NEW   2026-12-14", NewsLook.tagLine(p, emptySet()))
        assertEquals("PINNED   UPDATE   2026-12-14", NewsLook.tagLine(p, setOf("a")))
        assertEquals("", NewsLook.tagLine(JSONObject().put("id", "b"), setOf("b")))
    }

    @Test fun wrapsLikeTextWrapped() {
        val m: (String) -> Float = { it.length * 10f }
        assertEquals(listOf("one two", "three"), NewsLook.wrap("one two three", 75f, m))
        assertEquals(listOf("a", "", "b"), NewsLook.wrap("a\n\nb", 100f, m))
        assertEquals(listOf("abcde", "fgh"), NewsLook.wrap("abcdefgh", 50f, m)) // a word wider than the line is broken
    }

    @Test fun cardRowsAndSizes() {
        val full = JSONObject().put("id", "full").put("title", "Eclipse build 206").put("body", "line one\nline two")
            .put("date", "2026-12-14").put("tag", "Update").put("image", "https://example.com/a.png")
            .put("link", JSONObject().put("label", "Discord").put("url", "https://discord.gg/x")).put("color", "#3366ff")
        val bare = JSONObject().put("id", "bare").put("body", "just text")
        val L = NewsLook.layout(news(bare, full), emptySet(), "updated 12:00", measure)
        assertEquals("2 posts   |   updated 12:00", L.header)
        // newest first: the dated post before the undated one
        assertEquals(listOf("full", "bare"), L.cards.map { it.post.getString("id") })
        val c = L.cards[0]
        assertEquals(listOf("tag", "title", "image", "body", "link"), c.rows.map { it.kind })
        assertEquals(0xFF3366FF.toInt(), c.color)
        assertEquals(NewsLook.PAD_T, c.rows[0].y, 0.001f)
        val body = c.rows.first { it.kind == "body" }
        assertEquals(2, body.lines.size)
        assertEquals(2 * NewsLook.BODY_SIZE * NewsLook.LINE, body.h, 0.001f)
        // rows 4 px apart, card = its rows + padding
        val last = c.rows.last()
        assertEquals(last.y + last.h + NewsLook.PAD_B, c.h, 0.001f)
        for (i in 1 until c.rows.size) assertEquals(c.rows[i - 1].y + c.rows[i - 1].h + NewsLook.ROW_GAP, c.rows[i].y, 0.001f)
        // cards 8 px apart from the list's top
        assertEquals(NewsLook.LIST_Y, c.y, 0.001f)
        assertEquals(c.y + c.h + NewsLook.CARD_GAP, L.cards[1].y, 0.001f)
        // the game window is at least 520 tall
        assertTrue(L.height >= NewsLook.MIN_H)
        assertEquals(0xFFFF7A2F.toInt(), L.cards[1].color)
    }

    @Test fun emptyAndCleaned() {
        val L = NewsLook.layout(news(JSONObject().put("title", "").put("body", "")), emptySet(), "x", measure)
        assertEquals("No news yet.", L.header)
        assertTrue(L.cards.isEmpty())
        // a long title wraps inside the card's text width
        val t = NewsLook.layout(news(JSONObject().put("id", "t").put("title", "word ".repeat(30).trim())), setOf("t"), "x", measure)
        val title = t.cards[0].rows.first { it.kind == "title" }
        assertTrue(title.lines.size > 1)
        assertTrue(title.lines.all { measure(it, NewsLook.TITLE_SIZE, "title") <= NewsLook.INNER_W })
    }
}
