package com.pupdates.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.view.View
import org.json.JSONObject

/**
 * Eclipse's News window as players see it in game (Eclipse theme colours, the game's sizes from NewsLook),
 * scaled to the view's width. The whole window is drawn, every post in the game's order; in the game the
 * list scrolls inside a 520 px window instead of the window growing. Pictures load through TagImages.
 */
class NewsPreview(ctx: Context) : View(ctx) {
    // the "Eclipse" theme preset (Eclipse.lua PRESETS): PAL.PANEL = bg, CARD = surface, STROKE = border
    companion object {
        val PANEL = 0xFF08080C.toInt()
        val CARD = 0xFF121016.toInt()
        val TEXT = 0xFFF6F0EA.toInt()
        val DIM = 0xFFA89896.toInt()
        val STROKE = 0xFF4A2C20.toInt()
    }

    var images: TagImages? = null
    private var data = JSONObject().put("posts", org.json.JSONArray())
    private var seen: Set<String> = emptySet()
    private var status = "updated now"
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val text = Paint(Paint.ANTI_ALIAS_FLAG)
    private val bold: Typeface = load("Montserrat-Bold.ttf", Typeface.DEFAULT_BOLD)
    private val semi: Typeface = load("Montserrat-SemiBold.ttf", Typeface.DEFAULT)

    private fun load(file: String, def: Typeface): Typeface =
        try { Typeface.createFromAsset(context.assets, "tagfonts/$file") } catch (e: Exception) { def }

    fun show(news: JSONObject, seenIds: Set<String> = emptySet(), statusText: String = "updated now") {
        data = news
        seen = seenIds
        status = statusText
        requestLayout()
        invalidate()
    }

    private fun face(kind: String) = if (kind == "body") semi else bold

    private fun measure(s: String, size: Float, kind: String): Float {
        text.typeface = face(kind)
        text.textSize = size
        return text.measureText(s)
    }

    private fun layout() = NewsLook.layout(data, seen, status) { s, size, kind -> measure(s, size, kind) }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val w = MeasureSpec.getSize(widthMeasureSpec)
        val k = w / NewsLook.W
        setMeasuredDimension(w, (layout().height * k).toInt() + 2)
    }

    private fun round(r: RectF, rad: Float) = Path().apply { addRoundRect(r, rad, rad, Path.Direction.CW) }

    private fun drawText(c: Canvas, s: String, x: Float, top: Float, size: Float, color: Int, kind: String, lineH: Float = size) {
        text.typeface = face(kind)
        text.textSize = size
        text.color = color
        // the game centres a line in its box: baseline = middle + half the cap height
        val fm = text.fontMetrics
        c.drawText(s, x, top + lineH / 2 - (fm.ascent + fm.descent) / 2, text)
    }

    override fun onDraw(c: Canvas) {
        val k = width / NewsLook.W
        val L = layout()
        c.save()
        c.scale(k, k)
        // the window
        val win = RectF(0.5f, 0.5f, NewsLook.W - 0.5f, L.height - 0.5f)
        paint.style = Paint.Style.FILL; paint.color = PANEL; paint.alpha = 242
        c.drawPath(round(win, 12f), paint)
        paint.style = Paint.Style.STROKE; paint.strokeWidth = 1f; paint.color = STROKE
        c.drawPath(round(win, 12f), paint)
        drawText(c, "News", 16f, 0f, 14f, TEXT, "tag", 40f)
        drawText(c, "X", NewsLook.W - 36f + 9f, 6f, 14f, DIM, "tag", 28f)
        drawText(c, L.header, 16f, 40f, 11f, DIM, "body", 18f)
        // Reload button (uiButton: CARD at 0.2 see-through, corner 8)
        val reload = RectF(NewsLook.W - 100f, 38f, NewsLook.W - 16f, 62f)
        paint.style = Paint.Style.FILL; paint.color = CARD; paint.alpha = 204
        c.drawPath(round(reload, 8f), paint)
        text.typeface = bold; text.textSize = 12f
        drawText(c, "Reload", reload.centerX() - text.measureText("Reload") / 2, 38f, 12f, TEXT, "tag", 24f)

        for (card in L.cards) {
            val x0 = NewsLook.LIST_X
            val box = RectF(x0, card.y, x0 + NewsLook.CARD_W, card.y + card.h)
            paint.style = Paint.Style.FILL; paint.color = CARD; paint.alpha = 255
            c.drawPath(round(box, 12f), paint)
            paint.style = Paint.Style.STROKE; paint.strokeWidth = 1.2f; paint.color = card.color; paint.alpha = 179
            c.drawPath(round(box, 12f), paint)
            // colour bar: 4 px wide, 10 px left of the text, 6 px in from the top / bottom of the text area
            paint.style = Paint.Style.FILL; paint.alpha = 255; paint.color = card.color
            val tx = x0 + NewsLook.PAD_L
            val ty = card.y + NewsLook.PAD_T
            val th = card.h - NewsLook.PAD_T - NewsLook.PAD_B
            c.drawPath(round(RectF(tx - 10f, ty + 6f, tx - 6f, ty + th - 6f), 2f), paint)
            for (r in card.rows) {
                val top = card.y + r.y
                when (r.kind) {
                    "tag" -> drawText(c, r.text, tx, top, NewsLook.TAG_SIZE, card.color, "tag", NewsLook.TAG_H)
                    "title" -> r.lines.forEachIndexed { i, s ->
                        val lh = NewsLook.TITLE_SIZE * NewsLook.LINE
                        drawText(c, s, tx, top + i * lh, NewsLook.TITLE_SIZE, TEXT, "title", lh)
                    }
                    "body" -> r.lines.forEachIndexed { i, s ->
                        val lh = NewsLook.BODY_SIZE * NewsLook.LINE
                        drawText(c, s, tx, top + i * lh, NewsLook.BODY_SIZE, DIM, "body", lh)
                    }
                    "image" -> drawImage(c, RectF(tx, top, tx + NewsLook.INNER_W, top + r.h), r.text)
                    "link" -> {
                        val b = RectF(tx, top, tx + NewsLook.LINK_W, top + NewsLook.LINK_H)
                        paint.color = CARD; paint.alpha = 204
                        c.drawPath(round(b, 8f), paint)
                        paint.alpha = 255
                        text.typeface = bold; text.textSize = 12f
                        drawText(c, r.text, b.centerX() - text.measureText(r.text) / 2, top, 12f, TEXT, "tag", NewsLook.LINK_H)
                    }
                }
            }
        }
        c.restore()
    }

    private fun drawImage(c: Canvas, box: RectF, src: String) {
        paint.style = Paint.Style.FILL; paint.color = PANEL; paint.alpha = 255
        c.drawPath(round(box, 8f), paint)
        val pic = images?.get(TagLook.resolve(src)) { invalidate() }
        val bmp: Bitmap? = pic?.bitmap
        if (bmp == null) {
            val why = when (pic?.state) { "failed" -> "Picture failed: " + pic.error.take(60); null -> "No picture"; else -> "Loading picture..." }
            text.typeface = semi; text.textSize = 11f
            drawText(c, why, box.centerX() - text.measureText(why) / 2, box.top, 11f, DIM, "body", box.height())
            return
        }
        // ScaleType.Fit: the whole picture, centred, aspect kept
        val s = minOf(box.width() / bmp.width, box.height() / bmp.height)
        val w = bmp.width * s; val h = bmp.height * s
        val dst = RectF(box.centerX() - w / 2, box.centerY() - h / 2, box.centerX() + w / 2, box.centerY() + h / 2)
        c.save()
        c.clipPath(round(box, 8f))
        c.drawBitmap(bmp, Rect(0, 0, bmp.width, bmp.height), dst, Paint(Paint.FILTER_BITMAP_FLAG))
        c.restore()
    }
}
