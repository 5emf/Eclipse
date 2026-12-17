package com.pupdates.app

import java.util.Base64
import org.json.JSONArray
import org.json.JSONObject

/**
 * Eclipse news (news.json on main): the posts Eclipse's News window shows. The same cleaning as
 * Eclipse's UIAPI.News and the desktop app's news.py, read and written like tags.json with the
 * same GitHub token (Contents: read and write).
 */
object News {
    const val API = "https://api.github.com/repos/5emf/Eclipse/contents/news.json"
    const val MAX_POSTS = 30
    const val ACCENT = "#FF7A2F"

    /** trimmed, control characters dropped (newlines kept when multi), at most maxBytes of UTF-8 */
    fun cut(v: Any?, maxBytes: Int, multi: Boolean = false): String {
        var s = when {
            v is Boolean -> return ""
            v is Int || v is Long -> v.toString()
            v is Number -> { val d = v.toDouble(); if (d == Math.floor(d) && Math.abs(d) < 9.007199254740992E15) d.toLong().toString() else d.toString() }
            v is String -> v
            else -> return ""
        }
        s = buildString {
            for (ch in s) {
                val c = ch.code
                val control = c < 0x20 || c == 0x7f
                when {
                    !control -> append(ch)
                    multi && c == 0x0a -> append(ch)
                    multi -> {}
                    else -> append(' ')
                }
            }
        }
        s = s.trim { it == ' ' || it == '\t' || it == '\n' || it == '\u000b' || it == '\u000c' || it == '\r' }
        if (s.toByteArray(Charsets.UTF_8).size <= maxBytes) return s
        val out = StringBuilder()
        var used = 0
        var i = 0
        while (i < s.length) {
            val cp = s.codePointAt(i)
            val n = String(Character.toChars(cp)).toByteArray(Charsets.UTF_8).size
            if (used + n > maxBytes) break
            out.appendCodePoint(cp)
            used += n
            i += Character.charCount(cp)
        }
        return out.toString()
    }

    private val URL_OK = Regex("^https?://[A-Za-z0-9-]+\\.[A-Za-z0-9.-]+")
    private val URL_BAD = Regex("[\\s\"'<>]")
    private val DATE = Regex("^(\\d{4})-(\\d{2})-(\\d{2})$")
    private val HEX = Regex("^\\s*#?([0-9a-fA-F]{6})\\s*$")

    fun cleanUrl(v: Any?): String? {
        val u = cut(v, 200)
        return if (URL_OK.containsMatchIn(u) && !URL_BAD.containsMatchIn(u)) u else null
    }

    fun cleanDate(v: Any?): String {
        val m = DATE.find(cut(v, 10)) ?: return ""
        val mo = m.groupValues[2].toInt(); val d = m.groupValues[3].toInt()
        if (mo !in 1..12 || d !in 1..31) return ""
        return "%s-%02d-%02d".format(m.groupValues[1], mo, d)
    }

    fun sanitize(t: Any?): JSONObject {
        val posts = JSONArray()
        val out = JSONObject().put("version", 1).put("posts", posts)
        val src = (t as? JSONObject)?.opt("posts") as? JSONArray ?: return out
        val seen = HashSet<String>()
        for (k in 0 until src.length()) {
            if (posts.length() >= MAX_POSTS) break
            val p = src.opt(k) as? JSONObject ?: continue
            val i = k + 1
            val title = cut(p.opt("title"), 60)
            val body = cut(p.opt("body"), 1500, true)
            if (title.isEmpty() && body.isEmpty()) continue
            val date = cleanDate(p.opt("date"))
            var id = cut(p.opt("id"), 24).filter { it.isLetterOrDigit() && it.code < 128 || it == '_' || it == '-' }
            if (id.isEmpty()) id = (if (date.isNotEmpty()) date.replace("-", "") else "post") + "-$i"
            if (id in seen) id = "$id-$i"
            seen.add(id)
            val col = (p.opt("color") as? String)?.let { HEX.find(it) }
            val post = JSONObject().put("id", id).put("title", title).put("body", body).put("date", date)
                .put("tag", cut(p.opt("tag"), 16))
                .put("color", if (col != null) "#" + col.groupValues[1].uppercase() else ACCENT)
                .put("pinned", p.opt("pinned") == true)
                .put("image", cut(p.opt("image"), 300))
            val link = p.opt("link") as? JSONObject
            if (link != null) {
                val url = cleanUrl(link.opt("url"))
                val label = cut(link.opt("label"), 20)
                if (url != null) post.put("link", JSONObject().put("label", label.ifEmpty { "Open link" }).put("url", url))
            }
            posts.put(post)
        }
        return out
    }

    fun posts(d: JSONObject): MutableList<JSONObject> {
        val a = d.optJSONArray("posts") ?: return mutableListOf()
        return (0 until a.length()).map { a.getJSONObject(it) }.toMutableList()
    }

    /** pinned first, then newest date, then file order (the order Eclipse shows) */
    fun sorted(d: JSONObject): List<JSONObject> = posts(d).withIndex().sortedWith(
        compareBy<IndexedValue<JSONObject>>({ !it.value.optBoolean("pinned") })
            .thenComparator { a, b ->
                val da = a.value.optString("date"); val db = b.value.optString("date")
                when {
                    da == db -> 0
                    da.isEmpty() -> 1
                    db.isEmpty() -> -1
                    else -> db.compareTo(da)
                }
            }
            .thenBy { it.index }).map { it.value }

    fun newPost(d: JSONObject, today: String): JSONObject {
        val ids = posts(d).map { it.optString("id") }.toSet()
        var n = 1
        while (today.replace("-", "") + "-$n" in ids) n++
        return JSONObject().put("id", today.replace("-", "") + "-$n").put("title", "New post").put("body", "").put("date", today)
            .put("tag", "Update").put("color", ACCENT).put("pinned", false).put("image", "")
    }

    fun encode(d: JSONObject): String = sanitize(d).toString(1) + "\n"

    private fun headers(token: String?) = buildMap {
        put("Accept", "application/vnd.github+json")
        if (!token.isNullOrEmpty()) put("Authorization", "Bearer $token")
    }

    /** (news, sha); no news.json yet = no posts and no sha. A refused token loads without it (warn gets Tags.TOKEN_REFUSED). */
    fun load(http: Core.Http, token: String?, warn: MutableList<String>? = null): Pair<JSONObject, String?> {
        val r = http.request("GET", "$API?ref=${Tags.BRANCH}", headers(token), null)
        if (r.code == 401 && !token.isNullOrEmpty()) {
            warn?.add(Tags.TOKEN_REFUSED)
            return load(http, null)
        }
        when {
            r.code == 404 -> return sanitize(null) to null
            r.code == 403 -> throw Core.PupError("GitHub refused the read (403): wait a while or save a token")
            r.code != 200 -> throw Core.PupError("GitHub answered HTTP ${r.code}")
        }
        val info = JSONObject(r.body)
        val text = String(Base64.getMimeDecoder().decode(info.optString("content")), Charsets.UTF_8)
        return sanitize(if (text.isBlank()) null else JSONObject(text)) to info.optString("sha").ifEmpty { null }
    }

    fun save(http: Core.Http, d: JSONObject, sha: String?, token: String?, message: String = "Pupdates: update news"): String? {
        if (token.isNullOrEmpty()) throw Core.PupError("Saving news needs the GitHub token (Contents: read and write on 5emf/Eclipse)")
        val body = JSONObject().put("message", message).put("branch", Tags.BRANCH)
            .put("content", Base64.getEncoder().encodeToString(encode(d).toByteArray(Charsets.UTF_8)))
        if (sha != null) body.put("sha", sha)
        val r = http.request("PUT", API, headers(token) + ("Content-Type" to "application/json"), body.toString().toByteArray(Charsets.UTF_8))
        return when (r.code) {
            200, 201 -> JSONObject(r.body).optJSONObject("content")?.optString("sha")
            401, 403 -> throw Core.PupError("GitHub refused the token (${r.code}): it needs Contents: read and write on 5emf/Eclipse")
            409, 422 -> throw Core.PupError("The news changed somewhere else since you loaded it: press Load, then make your change again")
            else -> throw Core.PupError("GitHub answered HTTP ${r.code}")
        }
    }
}
