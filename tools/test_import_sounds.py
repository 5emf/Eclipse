"""Tests for tools/import_sounds.py: python -m unittest tools/test_import_sounds.py (needs ffmpeg)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_sounds as I  # noqa: E402


def tone(path, seconds=0.3, freq=440):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"sine=frequency={freq}:duration={seconds}",
                    "-metadata", "title=SECRET_TAG", path], check=True)


@unittest.skipUnless(shutil.which("ffmpeg"), "ffmpeg not installed")
class ImportSounds(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.inc = os.path.join(self.root, I.INCOMING)
        os.makedirs(self.inc)
        open(os.path.join(self.inc, ".gitkeep"), "w").close()

    def tearDown(self):
        shutil.rmtree(self.root)

    def test_names(self):
        self.assertEqual(I.kind_of("Menu_Move.wav"), "move")
        self.assertEqual(I.kind_of("cdadd2d4-Information.wav"), "info")
        self.assertEqual(I.kind_of("f4cc3889-Menu_Previous.wav"), "prev")
        self.assertEqual(I.kind_of("menu next.MP3"), "next")
        self.assertEqual(I.kind_of("error_buzz.ogg"), "denied")
        self.assertIsNone(I.kind_of("Menu_Move.txt"))
        self.assertIsNone(I.kind_of("music.wav"))

    def test_import_converts_lists_and_empties(self):
        tone(os.path.join(self.inc, "Menu_Move.wav"))
        os.makedirs(os.path.join(self.inc, "sub"))
        tone(os.path.join(self.inc, "sub", "abc-Information.mp3"), freq=660)
        open(os.path.join(self.inc, "notes.txt"), "w").write("hi")
        manifest, log = I.run(self.root)
        s = manifest["sounds"]
        self.assertEqual(set(s), {"move", "info"})
        for k in s:
            p = os.path.join(self.root, s[k]["file"])
            self.assertTrue(os.path.isfile(p) and p.endswith(".ogg"))
            self.assertRegex(os.path.basename(p), r"^(Menu_Move|Information)_[0-9a-f]{8}\.ogg$")
            with open(p, "rb") as f:
                data = f.read()
            self.assertTrue(data.startswith(b"OggS"))
            self.assertNotIn(b"SECRET_TAG", data, "metadata is dropped")
        self.assertEqual(sorted(os.listdir(self.inc)), [".gitkeep"], "drop folder emptied")
        with open(os.path.join(self.root, I.MANIFEST)) as f:
            self.assertEqual(json.load(f)["sounds"], s)
        self.assertTrue(any("skipped notes.txt" in line for line in log))
        # a new drop of one sound replaces only that file; the others stay
        old = s["move"]["file"]
        tone(os.path.join(self.inc, "Menu_Move.ogg"), freq=880)
        manifest2, _ = I.run(self.root)
        self.assertNotEqual(manifest2["sounds"]["move"]["file"], old)
        self.assertFalse(os.path.exists(os.path.join(self.root, old)), "the old file of that sound is removed")
        self.assertEqual(manifest2["sounds"]["info"], s["info"])

    def test_broken_file_is_logged(self):
        open(os.path.join(self.inc, "Menu_Open.wav"), "wb").write(b"not audio at all" * 10)
        manifest, log = I.run(self.root)
        self.assertNotIn("open", manifest["sounds"])
        self.assertTrue(any(line.startswith("failed Menu_Open.wav") for line in log))


if __name__ == "__main__":
    unittest.main()
