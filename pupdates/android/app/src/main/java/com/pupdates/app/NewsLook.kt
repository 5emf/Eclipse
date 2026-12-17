package com.pupdates.app

import org.json.JSONObject

/**
 * How Eclipse's News window lays out the posts (UIAPI.News: N.render + UIAPI.buildNewsPanel in Eclipse.lua),
 * in the game's own pixels, so the app can show a post exactly as players will see it. Pure: the caller
 * measures text. Window 460 wide (uiWindow: title "News" GothamBold 14 at x 16 in a 40 px bar), header line
 * at y 40, list from y 66 with 12 px sides + 2 px padding; each card is 6 px narrower than the list, padding
 * 10 / 10 / 14 / 12, rows 4 px apart, cards 8 px apart, a 4 px colour bar 10 px left of the text and a 1.2 px
 * border in the post's colour at 30 % see-through. Rows: tag line (GothamBold 11, the post's colour),
 * title (GothamBlack 16, wrapped), picture (full width x 160, Fit), body (GothamSemibold 13, dim, wrapped),
 * link button (160 x 26).
 */
object NewsLook {
    const val W = 460f
    const val MIN_H = 520f
    const val LIST_X = 14f          // 12 + 2 padding
    const val LIST_Y = 68f          // 66 + 2 padding
    const val CARD_W = W - 24f - 2f - 6f
    const val PAD_T = 10f
    const val PAD_B = 10f
    const val PAD_L = 14f
    const val PAD_R = 12f
    const val ROW_GAP = 4f
    const val CARD_GAP = 8f
    const val TAG_H = 14f
    const val TAG_SIZE = 11f
    const val TITLE_SIZE = 16f
    const val BODY_SIZE = 13f
    const val PIC_H = 160f
    const val LINK_W = 160f
    const val LINK_H = 26f
    /** Roblox draws a wrapped line about this many times the text size apart (Gotham) */
    const val LINE = 1.2f
    const val INNER_W = CARD_W - PAD_L - PAD_R

    data class Row(val kind: String, val y: Float, val h: Float, val lines: List<String> = emptyList(), val text: String = "")
    data class Card(val post: JSONObject, val y: Float, val h: Float, val color: Int, val rows: List<Row>)
    data class Layout(val height: Float, val header: String, val cards: List<Card>, val contentBottom: Float)

    /** "#FF7A2F" -> 0xFFFF7A2F; anything else -> the default accent */
    fun color(hex: String?): Int {
        val m = Regex("^#?([0-9a-fA-F]{6})$").find((hex ?: "").trim()) ?: return 0xFFFF7A2F.toInt()
        return (0xFF000000 or m.groupValues[1].toLong(16)).toInt()
    }

    /** the small line over the title: PINNED, TAG, NEW, date (three spaces apart, like the game) */
    fun tagLine(p: JSONObject, seen: Set<String>): String {
        val parts = mutableListOf<String>()
        if (p.optBoolean("pinned")) parts += "PINNED"
        val tag = p.optString("tag")
        if (tag.isNotEmpty()) parts += tag.uppercase()
        if (p.optString("id") !in seen) parts += "NEW"
        val date = p.optString("date")
        if (date.isNotEmpty()) parts += date
        return parts.joinToString("   ")
    }

    /** word wrap to width (newlines kept; a word wider than the line is broken), like TextWrapped */
    fun wrap(text: String, width: Float, measure: (String) -> Float): List<String> {
        val out = mutableListOf<String>()
        for (para in text.split("\n")) {
            var line = ""
            for (word in para.split(" ")) {
                val cand = if (line.isEmpty()) word else "$line $word"
                if (measure(cand) <= width || line.isEmpty() && measure(word) <= width) { line = cand; continue }
                if (line.isNotEmpty()) out += line
                var w = word
                while (measure(w) > width && w.length > 1) {
                    var n = w.length - 1
                    while (n > 1 && measure(w.substring(0, n)) > width) n--
                    out += w.substring(0, n)
                    w = w.substring(n)
                }
                line = w
            }
            out += line
        }
        return out
    }

    /**
     * The whole window for `data` (cleaned with News.sanitize first, sorted like the game).
     * measure(text, sizePx, kind) gives the width at the game's size; kind = "tag" / "title" / "body".
     */
    fun layout(data: JSONObject, seen: Set<String>, status: String, measure: (String, Float, String) -> Float): Layout {
        val posts = News.sorted(News.sanitize(data))
        val header = if (posts.isEmpty()) "No news yet." else "${posts.size} post${if (posts.size == 1) "" else "s"}   |   $status"
        val cards = mutableListOf<Card>()
        var y = LIST_Y
        for (p in posts) {
            val rows = mutableListOf<Row>()
            var ry = PAD_T
            fun add(r: Row) { if (rows.isNotEmpty()) ry += ROW_GAP; rows += r.copy(y = ry); ry += r.h }
            val tl = tagLine(p, seen)
            if (tl.isNotEmpty()) add(Row("tag", 0f, TAG_H, text = tl))
            val title = p.optString("title")
            if (title.isNotEmpty()) {
                val lines = wrap(title, INNER_W) { measure(it, TITLE_SIZE, "title") }
                add(Row("title", 0f, lines.size * TITLE_SIZE * LINE, lines))
            }
            if (p.optString("image").isNotEmpty()) add(Row("image", 0f, PIC_H, text = p.optString("image")))
            val body = p.optString("body")
            if (body.isNotEmpty()) {
                val lines = wrap(body, INNER_W) { measure(it, BODY_SIZE, "body") }
                add(Row("body", 0f, lines.size * BODY_SIZE * LINE, lines))
            }
            p.optJSONObject("link")?.let { add(Row("link", 0f, LINK_H, text = it.optString("label"))) }
            val h = ry + PAD_B
            cards += Card(p, y, h, color(p.optString("color")), rows)
            y += h + CARD_GAP
        }
        val bottom = if (cards.isEmpty()) LIST_Y else y - CARD_GAP
        return Layout(maxOf(MIN_H, bottom + 12f), header, cards, bottom)
    }
}
