import math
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

    def test_event_angles_are_xyz(self):
        # the event files' second angle never passes 90 degrees and the first does: X-Y-Z (ToEulerAnglesXYZ)
        x, z = ia.euler_xyz(1.7, 0, 0), ia.euler_xyz(0, 0, 0.6)
        both = ia.multiply([0, 0, 0] + x, [0, 0, 0] + z)[3:]
        for a, b in zip(ia.euler_xyz(1.7, 0, 0.6), both):
            self.assertAlmostEqual(a, b)
        n = ia.part_numbers({"CFrame": {"Orientation": [0.3, 0.5, 0.7], "Position": [1, 2, 3]}})
        self.assertEqual(n[:3], [1, 2, 3])
        self.assertAlmostEqual(n[3 + 2], math.sin(0.5))  # R02 = sin(y) only in X-Y-Z order

    def test_poses_written_as_products_keep_their_rotation(self):
        n = ia.pose_numbers("CFrame.new(1, 2, 3) * CFrame.Angles(math.rad(90), math.rad(0), math.rad(-0.0))")
        self.assertEqual([round(v, 6) for v in n], [1, 2, 3, 1, 0, 0, 0, 0, -1, 0, 1, 0])
        n = ia.pose_numbers("CFrame.Angles(0, math.rad(90), 0) * CFrame.new(0, 0, 5)")
        self.assertEqual([round(v, 6) for v in n[:3]], [5, 0, 0])
        self.assertEqual(ia.pose_numbers("CFrame.new(.5, -.25, 0)"), [".5", "-.25", "0"])
        self.assertIsNone(ia.pose_numbers("CFrame.lookAt(a, b)"))

    def test_only_the_data_block_counts(self):
        f = 'return {["A"]={{Time=0,Data={["Head"]=CFrame.new(1,0,0)}, Root=CFrame.new(9,9,9), World={["Head"]=CFrame.new(50,0,0)}},{Time=.5,Data={["Head"]=CFrame.new(2,0,0)}}}}'
        fr = ia.parse_lua(f)
        self.assertEqual([(t, d) for t, d in fr], [(0.0, [("Head", ["1", "0", "0"])]), (0.5, [("Head", ["2", "0", "0"])])])

    def test_two_animations_in_one_file_stay_apart(self):
        one = '{Time=0,Data={["Head"]=CFrame.new(%d,0,0)}},{Time=1,Data={["Head"]=CFrame.new(%d,0,0)}}'
        text = 'return {["Run"]={' + one % (1, 2) + '},["Run 2"]={' + one % (3, 4) + "}}"
        found, _ = ia.animations("x.lua", text)
        self.assertEqual([(n, [d[0][1][0] for _, d in f]) for n, f in found], [("Run", ["1", "2"]), ("Run 2", ["3", "4"])])

    def test_times(self):
        def fr(*tv):
            return [(t, [("Head", [str(v), "0", "0"])]) for t, v in tv]
        # rewound from 3 to 1 and went on: the part rewound over is cut
        self.assertEqual(ia.settle_times(fr((0, 0), (1, 1), (2, 2), (3, 3), (2, 20), (3, 30))), fr((0, 0), (1, 1), (2, 20), (3, 30)))
        self.assertEqual([round(t, 3) for t, _ in ia.settle_times(fr((0, 0), (0.1, 1), (0.1, 2), (0.14, 3)))], [0, 0.1, 0.12, 0.14])
        same = fr((0, 0), (0.1, 1), (0.1, 1), (0.14, 3))
        self.assertEqual(ia.settle_times(same), same)
        cut = fr((0, 0), (0.1, 1), (0.1, 2), (0.9, 3))  # a hold and a hard cut stay
        self.assertEqual(ia.settle_times(cut), cut)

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
