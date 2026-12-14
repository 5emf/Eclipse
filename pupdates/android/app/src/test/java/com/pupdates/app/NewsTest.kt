package com.pupdates.app

import java.io.File
import java.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

class NewsTest {
    private fun repoRoot(): File? {
        var d: File? = File(System.getenv("ECLIPSE_ROOT") ?: System.getProperty("user.dir")).absoluteFile
        while (d != null && !File(d, "credits/news_fixtures.json").isFile) d = d.parentFile
        return d
    }

    private fun lua(): Boolean = try { ProcessBuilder("lua5.4", "-v").start().waitFor() == 0 } catch (e: Exception) { false }

    /** the same output as Eclipse's News block (tools/test_news.lua --dump) on credits/news_fixtures.json */
    @Test fun sameAsTheScript() {
        val root = repoRoot()
        assumeTrue("needs the repository and lua5.4", root != null && lua())
        val p = ProcessBuilder("lua5.4", File(root, "tools/test_news.lua").path, File(root, "Eclipse.lua").path, "--dump").start()
        val dump = JSONArray(p.inputStream.bufferedReader().readText())
        p.waitFor()
        val fixtures = JSONArray(File(root, "credits/news_fixtures.json").readText())
        assertEquals(fixtures.length(), dump.length())
        for (n in 0 until fixtures.length()) {
            val d = News.sanitize(fixtures.opt(n))
            val want = dump.getJSONObject(n)
            assertTrue("fixture ${n + 1}: $d vs ${want.get("data")}", d.similar(want.getJSONObject("data")))
            val order = News.sorted(d).map { it.getString("id") }
            assertEquals("fixture ${n + 1} order", (0 until want.getJSONArray("order").length()).map { want.getJSONArray("order").getString(it) }, order)
            assertEquals(want.getString("all"), News.posts(d).joinToString(",") { it.getString("id") })
        }
    }

    @Test fun cleaning() {
        val d = News.sanitize(JSONObject("""{"posts":[{"title":"  Hi\tthere ","body":"a\u0001b\nc","color":"abcdef","date":"2026-13-01",
            "link":{"url":"javascript:alert(1)"}},{"title":"","body":""},{"id":"x y!","title":"T","date":"2026-02-03","link":{"url":"https://example.com/a"}},
            {"id":"xy","title":"dup"}]}"""))
        val posts = News.posts(d)
        assertEquals(3, posts.size)
        assertEquals("Hi there", posts[0].getString("title"))
        assertEquals("ab\nc", posts[0].getString("body"))
        assertEquals("#ABCDEF", posts[0].getString("color"))
        assertEquals("", posts[0].getString("date"))
        assertTrue(!posts[0].has("link"))
        assertEquals("post-1", posts[0].getString("id"))
        assertEquals("xy", posts[1].getString("id"))
        assertEquals("Open link", posts[1].getJSONObject("link").getString("label"))
        assertEquals("xy-4", posts[2].getString("id"))
        assertEquals(60, News.cut("é".repeat(40), 61).toByteArray().size)
        val fresh = News.newPost(JSONObject().put("posts", JSONArray().put(JSONObject().put("id", "20261214-1"))), "2026-12-14")
        assertEquals("20261214-2", fresh.getString("id"))
    }

    @Test fun loadAndSave() {
        var text = """{"posts":[{"id":"launch","title":"Launch","date":"2026-12-01"}]}"""
        var sha = "n1"
        val http = Core.Http { method, url, headers, body ->
            assertTrue(url.startsWith(News.API))
            when {
                method == "GET" && headers["Authorization"] == "Bearer ghp_expired" -> Core.Response(401, "{}")
                method == "GET" -> Core.Response(200, JSONObject().put("sha", sha)
                    .put("content", Base64.getMimeEncoder().encodeToString(text.toByteArray())).toString())
                headers["Authorization"] != "Bearer ghp_good" -> Core.Response(401, "{}")
                else -> {
                    val b = JSONObject(String(body!!))
                    if (b.optString("sha") != sha) Core.Response(409, "{}") else {
                        text = String(Base64.getDecoder().decode(b.getString("content")))
                        sha = "n2"
                        Core.Response(200, """{"content":{"sha":"n2"}}""")
                    }
                }
            }
        }
        val warn = mutableListOf<String>()
        val (d, s1) = News.load(http, "ghp_expired", warn)
        assertEquals("n1", s1)
        assertTrue(warn.single().contains("401"))
        d.getJSONArray("posts").put(0, News.newPost(d, "2026-12-14").put("title", "Build 201").put("pinned", true))
        try { News.save(http, d, s1, "ghp_bad"); throw AssertionError() } catch (e: Core.PupError) { assertTrue(e.message!!.contains("refused")) }
        assertEquals("n2", News.save(http, d, s1, "ghp_good"))
        assertEquals("Build 201", News.sorted(JSONObject(text))[0].getString("title"))
        try { News.save(http, d, s1, "ghp_good"); throw AssertionError() } catch (e: Core.PupError) { assertTrue(e.message!!.contains("changed")) }
    }
}
