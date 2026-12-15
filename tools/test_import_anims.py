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

    def test_formats_numbered_duplicates_and_skips(self):
        self.put("pack/Wave.lua", LUA)
        self.put("pack/sub/custom_wave.json", REC)       # same name, other keyframes: kept as "Wave 2"
        self.put("pack/sub/custom_Wave.dat", LUA)         # exactly the .lua's keyframes: left out
        self.put("pack/spin_move.dat", BARE)              # no name wrapper
        self.put("pack/custom_Rec_One.json", REC)
        self.put("pack/settings.json", '{"speed": 1}')   # not an animation
        self.put("pack/readme.md", "hi")
        n, log = ia.run(self.inc, self.root)
        self.assertEqual(n, 4)
        self.assertEqual(sorted(f for f in os.listdir(self.root) if f.endswith(".lua")),
                         ["Rec_One.lua", "Spin_Move.lua", "Wave.lua", "Wave_2.lua"])
        self.assertIn('["Wave 2"]', open(os.path.join(self.root, "Wave_2.lua")).read())
        self.assertIn("Time=.1", open(os.path.join(self.root, "Wave_2.lua")).read())  # the .json one
        self.assertTrue(any(l.startswith("same ") and "custom_Wave.dat" in l for l in log))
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


class JsonTest(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.inc = os.path.join(self.root, "incoming")
        os.makedirs(self.inc)

    def tearDown(self):
        shutil.rmtree(self.root)

    def put(self, rel, obj):
        open(os.path.join(self.inc, rel), "w").write(obj if isinstance(obj, str) else json.dumps(obj))

    def test_orientation_matches_roblox(self):
        import math
        r = ia.from_orientation(0, math.pi / 2, 0)  # quarter turn about Y: x -> -z
        self.assertAlmostEqual(r[2], 1)
        self.assertAlmostEqual(r[6], -1)
        r = ia.from_orientation(0.3, 0.5, 0.7)
        rows = [r[0:3], r[3:6], r[6:9]]
        for i in range(3):  # a rotation: orthonormal rows
            self.assertAlmostEqual(sum(x * x for x in rows[i]), 1)

    def test_event_files_poses_orientation(self):
        ev = [{"Time": t, "Poses": {"Head": {"CFrame": {"Orientation": [0, 0.5 * t, 0], "Position": [0, 0, 0]}}}} for t in (0, 1, 2)]
        self.put("custom_Party_Event.dat", ev)  # JSON inside a .dat
        n, log = ia.run(self.inc, self.root)
        self.assertEqual(n, 1)
        text = open(os.path.join(self.root, "Party_Event.lua")).read()
        self.assertIn("Time=2", text)
        self.assertEqual(text.count("CFrame.new("), 3)

    def test_animations_hidden_inside_a_bigger_json(self):
        fr = [{"Time": 0, "Data": {"Head": [0] * 12}}, {"Time": 1, "Data": {"Head": [1] * 12}}]
        self.put("pack.json", {"settings": {"speed": 1}, "anims": {"Spin Hop": fr, "Big Wave": {"frames": fr[::-1] + [{"Time": 2, "Data": {"Head": "CFrame.new(1,2,3)"}}]}}})
        n, log = ia.run(self.inc, self.root)
        self.assertEqual(n, 2)
        files = sorted(f for f in os.listdir(self.root) if f.endswith(".lua"))
        self.assertEqual(files, ["Frames.lua", "Spin_Hop.lua"])  # each named after the key it sat under

    def test_split_recording_is_joined(self):
        part = lambda a, b: [{"Time": t, "Data": {"Head": [t] * 12}} for t in range(a, b)]
        self.put("Rec_9_part1.json", part(0, 3))
        self.put("Rec_9_part2.json", part(3, 5))
        self.put("Rec_9_manifest.json", {"type": "recorded_cache", "stamp": "9", "parts": ["ReanimData/Rec_9_part1.json", "ReanimData/Rec_9_part2.json"]})
        n, log = ia.run(self.inc, self.root)
        self.assertEqual(n, 1, log)
        text = open(os.path.join(self.root, "Recorded_9.lua")).read()
        self.assertEqual(text.count("{Time="), 5)


if __name__ == "__main__":
    unittest.main()
