"""Export the linked Blender rest meshes, leaving the studio and its poses behind."""
import argparse
from pathlib import Path
import sys

import bpy

TARGET = Path(__file__).resolve().parents[1] / "game/assets/models/tour_golfer.glb"


def export_golfer(model=TARGET):
    # The game supplies the face texture from its existing HUD resource.
    # Both the embedded material graph and the model stay editable in Blender.
    tree = bpy.data.materials["Complexion"].node_tree
    target = tree.nodes.get("Principled BSDF").inputs["Base Color"]
    source = target.links[0].from_socket
    scene = bpy.context.scene
    old_name = scene.name
    scene.name = "Scene"
    tree.links.remove(target.links[0])
    try:
        result = bpy.ops.export_scene.gltf(
            filepath=str(model), export_format="GLB", export_yup=True,
            use_selection=True, use_active_scene=True, export_extras=True, export_vertex_color="ACTIVE",
            export_animations=False, export_leaf_bone=False)
        if "FINISHED" not in result:
            raise RuntimeError("Could not export golfer asset")
    finally:
        scene.name = old_name
        tree.links.new(source,target)
    print("Exported", model, model.stat().st_size, "bytes")


def export_master(model):
    bpy.context.window.scene = bpy.data.scenes["01   The field"]
    source = next(c for c in bpy.context.scene.collection.children if c.name.startswith("03   Rest meshes"))
    source.hide_viewport = False
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in source.objects:
        if obj.name in ("Shaft", "Rose shaft", "Dimpled ball", "Birch tee"):
            continue
        obj.hide_set(False)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = source.objects["GolferRig"]
    export_golfer(model)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=TARGET)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    export_master(args.output.resolve())
