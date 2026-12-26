"""Eclipse news (news.json on the repository's main branch): the posts Eclipse's News window shows.
Read and written like tags.json (tags.py's GitHub helpers and the same token: Contents read and write).
The cleaning is the same as Eclipse's UIAPI.News (tools/test_news.lua, compared in tests/test_news.py),
so what the app saves is exactly what Eclipse shows.
"""
import base64
import datetime
import json
import re

from . import tags

PATH = "news.json"
API = "https://api.github.com/repos/%s/%s/contents/%s" % (tags.OWNER, tags.REPO, PATH)
MAX_POSTS, ACCENT = 30, "#FF7A2F"


def _cut(v, max_bytes, multi=False):
    """Trimmed, control characters dropped (newlines kept when multi), at most max_bytes of UTF-8."""
    if isinstance(v, bool):
        return ""
    if isinstance(v, (int, float)):
        v = ("%d" % v) if float(v).is_integer() and abs(v) < 2 ** 53 else repr(float(v))
    if not isinstance(v, str):
        return ""
    v = re.sub(r"[\x00-\x09\x0b-\x1f\x7f]", "", v) if multi else re.sub(r"[\x00-\x1f\x7f]", " ", v)
    v = v.strip(" \t\n\v\f\r")
    b = v.encode("utf-8")
    if len(b) > max_bytes:
        b = b[:max_bytes]
        i = len(b) - 1
        while i >= 0 and (b[i] & 0xC0) == 0x80:
            i -= 1
        if i >= 0 and b[i] >= 0xC0:
            b = b[:i]
        v = b.decode("utf-8", "ignore")
    return v


def clean_url(v):
    u = _cut(v, 200)
    if re.match(r"^https?://[A-Za-z0-9-]+\.[A-Za-z0-9.-]+", u) and not re.search(r"[\s\"'<>]", u):
        return u
    return None


def clean_date(v):
    m = re.match(r"^(\d{4})-(\d{2})-(\d{2})$", _cut(v, 10))
    if not m:
        return ""
    mo, d = int(m.group(2)), int(m.group(3))
    if not (1 <= mo <= 12 and 1 <= d <= 31):
        return ""
    return "%s-%02d-%02d" % (m.group(1), mo, d)


def sanitize(t):
    out = {"version": 1, "posts": []}
    if not isinstance(t, dict) or not isinstance(t.get("posts"), list):
        return out
    seen = set()
    for i, p in enumerate(t["posts"], 1):
        if len(out["posts"]) >= MAX_POSTS:
            break
        if not isinstance(p, dict):
            continue
        title, body = _cut(p.get("title"), 60), _cut(p.get("body"), 1500, True)
        if title == "" and body == "":
            continue
        date = clean_date(p.get("date"))
        pid = re.sub(r"[^A-Za-z0-9_-]", "", _cut(p.get("id"), 24))
        if pid == "":
            pid = (date.replace("-", "") if date else "post") + "-%d" % i
        if pid in seen:
            pid = pid + "-%d" % i
        seen.add(pid)
        col = p.get("color")
        m = re.match(r"^\s*#?([0-9a-fA-F]{6})\s*$", col) if isinstance(col, str) else None
        post = {"id": pid, "title": title, "body": body, "date": date, "tag": _cut(p.get("tag"), 16),
                "color": ("#" + m.group(1).upper()) if m else ACCENT, "pinned": p.get("pinned") is True,
                "image": _cut(p.get("image"), 300)}
        link = p.get("link")
        if isinstance(link, dict):
            url, label = clean_url(link.get("url")), _cut(link.get("label"), 20)
            if url:
                post["link"] = {"label": label or "Open link", "url": url}
        out["posts"].append(post)
    return out


def sorted_posts(d):
    """Pinned first, then newest date, then file order (the order Eclipse shows)."""
    idx = list(enumerate(d["posts"]))
    idx.sort(key=lambda e: (not e[1]["pinned"], _neg(e[1]["date"]), e[0]))
    return [p for _, p in idx]


def _neg(date):
    # newest first: compare dates as strings, larger first
    return tuple(-ord(ch) for ch in date) + (1,) if date else (1,)


def new_post(d, today=None):
    today = today or datetime.date.today().isoformat()
    n = 1
    ids = {p["id"] for p in d["posts"]}
    while True:
        pid = today.replace("-", "") + "-%d" % n
        if pid not in ids:
            return {"id": pid, "title": "New post", "body": "", "date": today, "tag": "Update", "color": ACCENT,
                    "pinned": False, "image": ""}
        n += 1


def load(token=None, opener=None, warn=None):
    """(news, sha); no news.json yet = no posts and no sha."""
    code, raw = tags._open(tags._req(API + "?ref=" + tags.BRANCH, token), opener)
    if code == 401 and token:
        if warn is not None:
            warn.append(tags.TOKEN_REFUSED)
        return load(None, opener)
    if code == 404:
        return sanitize(None), None
    if code == 403:
        raise RuntimeError("GitHub refused the read (403): wait a while or save a token")
    if code != 200:
        raise RuntimeError("GitHub answered HTTP %d" % code)
    info = json.loads(raw.decode("utf-8"))
    text = base64.b64decode(info.get("content", "")).decode("utf-8")
    return sanitize(json.loads(text) if text.strip() else None), info.get("sha")


def encode(d):
    return json.dumps(sanitize(d), indent=1, ensure_ascii=False) + "\n"


def save(d, sha, token, message="Pupdates: update news", opener=None):
    if not token:
        raise RuntimeError("Saving news needs the GitHub token (Contents: read and write on %s/%s)" % (tags.OWNER, tags.REPO))
    body = {"message": message, "content": base64.b64encode(encode(d).encode("utf-8")).decode("ascii"), "branch": tags.BRANCH}
    if sha:
        body["sha"] = sha
    code, raw = tags._open(tags._req(API, token, "PUT", body), opener)
    if code in (200, 201):
        return json.loads(raw.decode("utf-8")).get("content", {}).get("sha")
    if code in (401, 403):
        raise RuntimeError("GitHub refused the token (%d): it needs Contents: read and write on %s/%s" % (code, tags.OWNER, tags.REPO))
    if code in (409, 422):
        raise RuntimeError("The news changed somewhere else since you loaded it: press Load, then make your change again")
    raise RuntimeError("GitHub answered HTTP %d" % code)
