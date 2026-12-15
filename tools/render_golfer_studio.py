"""Inspect the packed golfer master and render selected studio stills in Blender."""
import argparse
from pathlib import Path
import sys

import bpy

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("--samples", type=int, default=24)
parser.add_argument("--scale", type=int, default=100)
parser.add_argument("--views", nargs="+", default=["field", "clubs"])
args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
args.output.mkdir(exist_ok=True, parents=True)

for image in bpy.data.images:
    if image.type == "IMAGE" and image.has_data and not image.packed_file:
        raise RuntimeError("Unpacked image: "+image.name)
for obj in bpy.data.objects:
    if obj.name.endswith(" / Kit"):
        assert obj.data == bpy.data.objects["PlayerKit"].data
        assert obj.modifiers["Swing deformation"].object == obj.parent

for view in args.views:
    scene = bpy.data.scenes["02   The bag" if view == "clubs" else "01   The field"]
    bpy.context.window.scene = scene
    if view.startswith("portrait"):
        index = int(view.split("-")[-1])
        name = bpy.data.objects["Face%d"%index]["player"]
        scene.camera = scene.objects["Portrait / "+name]
        scene.render.resolution_x = scene.render.resolution_y = 840
    scene.render.filepath = str((args.output / (view + ".png")).resolve())
    scene.render.resolution_percentage = args.scale
    scene.cycles.samples = args.samples
    bpy.ops.render.render(write_still=True)
