# Millennium Falcon

Use `space load`, then `falcon` or the FALCON button to dock. The starboard hatch opens on approach from either side. The switch beside the opening also accepts E or a tap. `falcon textures` toggles surface maps and panel details.

[Exterior](Falcon.png) · [Deck](Falcon-deck.png) · [Flight deck](Falcon-cockpit.png) · [Lounge](Falcon-lounge.png)

- [Falcon.glb](Falcon.glb) is the self-contained model. Eclipse embeds its Roblox assembly and seven PNGs as small Base64 blocks. Its animation shows both hatch leaves in motion. One model unit corresponds to one stud.
- [Falcon.blend](Falcon.blend) is the editable Blender 4.3 scene with packed textures, named camera views and a hatch animation. Frame 0 is closed. Frame 36 is open.
- The game uses Roblox parts and native materials. When the client supports local image files, it applies the seven embedded PNG maps to selected faces. The preview renders use Blender lighting and glTF UVs.

## Rebuilding

The geometry and surfaces are authored in `tools/falcon/model.py` and `tools/falcon/surfaces.py`. From the repository root with NumPy, SciPy and Pillow installed, run

```sh
python3 tools/falcon/export.py --embed
python3 tools/falcon/verify.py
lua5.4 tools/test_station.lua Eclipse.lua
blender -b -t 2 --python-exit-code 1 -P tools/preview_falcon.py -- "$PWD/docs/space/Falcon.glb" "$PWD/docs/space/Falcon" 16
```

The first binary buffer view contains the Roblox assembly data, including colliders, light ranges and texture faces. Generic glTF editors can discard this view when exporting. Make gameplay changes in the authoring code and regenerate both files together. Changes to the boarding pad, passage or hatch dimensions also require updating the local interaction bounds in Eclipse and the walkway tests.
