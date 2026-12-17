"""news.py cleans news.json exactly like Eclipse's UIAPI.News (tools/test_news.lua --dump) and talks to GitHub."""
import base64
import io
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from pupdates_app import news  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


class NewsTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("lua5.4"), "needs lua5.4")
    def test_same_as_the_script(self):
        lua = json.loads(subprocess.check_output(["lua5.4", os.path.join(ROOT, "tools", "test_news.lua"), os.path.join(ROOT, "Eclipse.lua"), "--dump"]))
        with open(os.path.join(ROOT, "credits", "news_fixtures.json"), encoding="utf-8") as fh:
            fixtures = json.load(fh)
        for n, fx in enumerate(fixtures):
            d = news.sanitize(fx)
            order = [p["id"] for p in news.sorted_posts(d)]
            unseen = [i for i in order if i not in ("launch", "nothing")]
            want = lua[n]
            if want["data"]["posts"] == {}:
                want["data"]["posts"] = []
            self.assertEqual(want["data"], d, "fixture %d" % (n + 1))
            self.assertEqual(want["order"], order)
            self.assertEqual(want.get("unseen") or [], unseen)

    def test_new_post_ids_are_unique(self):
        d = news.sanitize({"posts": [{"id": "20261214-1", "title": "a"}]})
        p = news.new_post(d, "2026-12-14")
        self.assertEqual(p["id"], "20261214-2")
        self.assertEqual(news.sanitize({"posts": [p]})["posts"][0]["title"], "New post")

    def test_load_and_save(self):
        calls = []
        stored = {"text": None, "sha": None}

        class Resp(io.BytesIO):
            def __init__(self, status, body):
                super().__init__(body); self.status = status
            def __enter__(self): return self
            def __exit__(self, *a): return False

        def opener(req, timeout=30):
            calls.append((req.get_method(), req.full_url))
            if req.get_method() == "GET":
                if stored["text"] is None:
                    import urllib.error
                    raise urllib.error.HTTPError(req.full_url, 404, "nf", {}, io.BytesIO(b""))
                return Resp(200, json.dumps({"content": base64.b64encode(stored["text"].encode()).decode(), "sha": stored["sha"]}).encode())
            body = json.loads(req.data.decode())
            stored["text"], stored["sha"] = base64.b64decode(body["content"]).decode(), "s2"
            return Resp(201, json.dumps({"content": {"sha": "s2"}}).encode())

        d, sha = news.load(None, opener)
        self.assertEqual((d["posts"], sha), ([], None))
        d["posts"].append({"title": "Hi", "body": "There", "date": "2026-12-14", "link": {"url": "javascript:1"}})
        self.assertEqual(news.save(d, sha, "tok", opener=opener), "s2")
        d2, sha2 = news.load("tok", opener)
        self.assertEqual(sha2, "s2")
        self.assertEqual(d2["posts"][0]["id"], "20261214-1")
        self.assertNotIn("link", d2["posts"][0])
        self.assertTrue(calls[1][1].endswith("/contents/news.json"))
        with self.assertRaises(RuntimeError):
            news.save(d, None, None, opener=opener)


if __name__ == "__main__":
    unittest.main()
