# The golfers and the bag

[Open the editable Blender master](../game/assets/source_blender/golfer_tailoring.blend) · [Compare the original and revised game models](../screenshots/golfer-review/comparison.jpg) · [See the normal playing camera](../screenshots/golfer-review/tee.jpg)

![The eight golfers in the Blender studio](../screenshots/golfer-review/portraits.jpg)

## Inspect the models

- **01   The field** opens on [the lineup](../screenshots/golfer-review/field.jpg). Select a camera named `Portrait / …` in the Outliner and use **View → Cameras → Set Active Object as Camera** for a closer look. Each player collection contains a posed armature, head, cap, wardrobe, hands and equipment. The individual armatures are hidden in the viewport so their controls stay out of the way. Re-enable one in the Outliner for pose editing.
- **02   The bag** frames [all fourteen clubheads](../screenshots/golfer-review/clubs.jpg). Switch to the **Lengths** camera to see the complete clubs beside the display. The detail views use a mask on the shared handle to show only the ferrule.
- [On the tee](../screenshots/golfer-review/on-course.jpg), the game uses the same meshes with Godot's Compatibility renderer and the current course lighting. The [clubhouse](../screenshots/golfer-review/clubhouse.jpg) and [phone selector](../screenshots/golfer-review/phone.jpg) use circular crops from the same artwork as the face materials.

The characters are original interpretations for the game's parody roster. The [portrait notes](portrait-prompts.md) record the visual inspirations and exact generation prompt. The cream six-panel cap, stitched sunrise, pressed polo collars and saddle shoes keep the group recognizable as one tour. The sculpted jaw, nose and cheek profiles, haircuts, fit and stance vary across the roster. Bubba Waffles has a left-handed stance and a rose-colored shaft. The lettering remains readable on either side of the ball.

## Edit in Blender

The file was built with Blender 5.2.1 LTS. The mesh data on the posed players and displayed clubs links back to the hidden **Rest meshes** collection. **Edit Mode** changes the linked geometry. An edit to the shared sleeve, for example, changes all eight polos. Individual heads and clubheads are separate meshes. Moving a display object in Object Mode reframes the studio only. Preserve the original object names, armature, vertex groups, UVs, `Tint` attributes and object properties on the export sources.

Save the edited file, then run these commands from the project root. Substitute the paths to Blender and Godot 4.7.2 if they are outside your shell's search path. The exporter reads the saved rest meshes and leaves the display poses, balls, tees, studio and lights out of the GLB.

```sh
blender --background --factory-startup game/assets/source_blender/golfer_tailoring.blend \
  --python-exit-code 1 --python tools/export_golfer_assets.py
godot --headless --path . --editor --import
godot --headless --path . --script res://tests/golfer_asset_tests.gd
```

For an independent export check, append `-- --output /tmp/tour-golfer-check.glb` to the Blender command. An unmodified master exported on the build machine produced a byte-identical copy of [the shipping GLB](../game/assets/models/tour_golfer.glb).

## Rebuild from the modeling scripts

**Rebuilding replaces generated assets and will overwrite hand edits.** Preserve a copy of any Blender edits first. The first command rebuilds just the GLB. Godot then measures the address pose for each golfer on a level fitting surface. The second Blender run also writes the staged master.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/build_golfer_assets.py
godot --headless --path . --editor --import
godot --headless --path . --script res://tests/golfer_visual_qa.gd -- \
  --studio --output=/tmp/breakfast-fittings
blender --background --factory-startup --python-exit-code 1 --python tools/build_golfer_assets.py -- \
  --fittings /tmp/breakfast-fittings/fittings.json
```

| Change | Source |
| --- | --- |
| Faces, landmark registration, hair, fit and handedness | [golfer_heads.py](../tools/golfer_heads.py) |
| Shared topology, rig coordinates and packed materials | [golfer_mesh.py](../tools/golfer_mesh.py) |
| Shirt, belt, trousers and armhole weights | [build_golfer_assets.py](../tools/build_golfer_assets.py) |
| Hands, lead glove, shoes, collar and neck | [golfer_kit.py](../tools/golfer_kit.py) |
| Head profiles, milled faces, grips and enamel numbering | [golfer_clubs.py](../tools/golfer_clubs.py) and [golfer_marks.py](../tools/golfer_marks.py) |
| Linked models, cameras, dyes and lighting | [golfer_studio.py](../tools/golfer_studio.py) |
| Runtime materials, shaft, club selection and pose | [character.gd](../game/character.gd) and [main.gd](../game/main.gd) |

The master packs the artwork, fabric, skin grain, number strip, ball normal map and display font. Godot takes the face texture from [the shared roster sheet](../game/assets/portraits/tour-roster.png) so the GLB contains no second copy. Keep the sheet and its import settings with the project. The UV landmarks are specific to the current sheet. The alpha channel of the face mesh's vertex colors controls the transition to skin and beard tones.

## Render and verify

```sh
blender --background --factory-startup game/assets/source_blender/golfer_tailoring.blend \
  --python-exit-code 1 --python tools/render_golfer_studio.py -- \
  --output /tmp/breakfast-studio --samples 32 --views field clubs \
  portrait-0 portrait-1 portrait-2 portrait-3 portrait-4 portrait-5 portrait-6 portrait-7
godot --path . --disable-vsync --resolution 1280x800 --script res://tests/golfer_visual_qa.gd -- \
  --output=/tmp/breakfast-golfers
python3 tools/verify_cloud.py --build-web --web-output test-results/golfer-finish/web
```

The full visual review captures 92 views, including both sides of every club, the setup and finish, wrist close-ups and the roster from four angles. Add `--quick` after the output argument for a smaller sample. The headless asset test checks the imported triangle surfaces against the ball, grip orientation, wrist motion, handedness and the active equipment across all 112 player and club combinations. The display loft accommodates the enlarged ball. Shot distances and flight calculations use the existing game data.

### Local measurements

The same Godot 4.7.2 Compatibility build ran at 1280 × 800 on an Apple M1 with VSync disabled. Each view used 30 warm-up frames and 120 measured frames. The reported runs used the same camera positions. Small differences between runs are expected.

| View | Original median | Revised median | Revised 95th percentile | Original → revised draw calls |
| --- | ---: | ---: | ---: | ---: |
| Opening tee | 9.14 ms | 9.35 ms | 11.68 ms | 488 → 502 |
| Fixed comparison tee | 9.36 ms | 9.35 ms | 11.82 ms | 510 → 525 |
| Putting | 10.65 ms | 10.64 ms | 12.63 ms | 436 → 454 |

The GLB grew from 2.11 MiB to 5.49 MiB. The full browser bundle measured 53.6 MiB before compression and an estimated 25.0 MiB with gzip. Chromium touch tests used an emulated phone viewport on the Mac. Those runs establish layout and input behavior only. They do not measure a physical phone's performance.
