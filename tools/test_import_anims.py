import json, os, shutil, sys, tempfile, unittest, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_anims as ia

LUA = 'return{["Wave"]={{Time=0,Data={["Torso"]=CFrame.new(0,0,0,1,0,0,0,1,0,0,0,1)}},{Time=0.5,Data={["Torso"]=CFrame.new(0,1,0,1,0,0,0,1,0,0,0,1)}}}}'
BARE = '{{Time=0,Data={["Head"]=CFrame.new(1,2,3)}},{Time=1,Data={["Head"]=CFrame.new()}}}'
REC = json.dumps([{"t": 0, "d": {"Head": [0] * 12}}, {"t": 0.1, "d": {"Head": [1] * 12}}])


class ImportTest(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.inc = os.path.join(self.root, "incoming")
        os.makedirs(os.path.join(self.inc, "pack", "sub"))
        open(os.path.join(self.inc, ".gitkeep"), "w").close()

    def tearDown(self):
        shutil.rmtree(self.root)

    def put(self, rel, text):
        p = os.path.join(self.inc, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").write(text)

    def test_formats_dedupe_and_skips(self):
        self.put("pack/Wave.lua", LUA)
        self.put("pack/sub/custom_wave.json", REC)       # same animation, .lua wins
        self.put("pack/spin_move.dat", BARE)              # no name wrapper
        self.put("pack/custom_Rec_One.json", REC)
        self.put("pack/settings.json", '{"speed": 1}')   # not an animation
        self.put("pack/readme.md", "hi")
        n, log = ia.run(self.inc, self.root)
        self.assertEqual(n, 3)
        self.assertEqual(sorted(f for f in os.listdir(self.root) if f.endswith(".lua")),
                         ["Rec_One.lua", "Spin_Move.lua", "Wave.lua"])
        self.assertIn('["Wave"]', open(os.path.join(self.root, "Wave.lua")).read())
        self.assertTrue(any("settings.json" in l for l in log))
        self.assertEqual(os.listdir(self.inc), [".gitkeep"])

    def test_settings_file_named_like_animation_falls_back(self):
        self.put("a/Hop.lua", "return {speed = 1}")
        self.put("a/custom_Hop.json", REC)
        n, _ = ia.run(self.inc, self.root)
        self.assertEqual(n, 1)

    def test_zip_and_zip_slip(self):
        zp = os.path.join(self.inc, "drop.zip")
        with zipfile.ZipFile(zp, "w") as z:
            z.writestr("x/Jump.lua", LUA.replace("Wave", "Jump"))
            z.writestr("../../escape.lua", LUA)
        n, log = ia.run(self.inc, self.root)
        self.assertEqual(n, 1)
        self.assertTrue(os.path.exists(os.path.join(self.root, "Jump.lua")))
        self.assertFalse(os.path.exists(os.path.join(os.path.dirname(self.root), "escape.lua")))

    def test_replace_and_keep(self):
        open(os.path.join(self.root, "Wave.lua"), "w").write("old")
        self.put("Wave.lua", LUA)
        n, log = ia.run(self.inc, self.root, keep=True)
        self.assertTrue(log[1].startswith("replaced Wave.lua"))
        self.assertTrue(os.path.exists(os.path.join(self.inc, "Wave.lua")))


if __name__ == "__main__":
    unittest.main()
