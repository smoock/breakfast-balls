"""Author the manual leader board. Run blender -b -P tools/build_augusta_board.py."""
import json
import math
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "game/assets"
CARD = json.loads((ROOT / "game/courses.json").read_text())[0]["holes"]
GREEN, WHITE, INK = "20543e", "f6f4e9", "283631"
WIDTH = 6.4
STEP = 0.34
FRONT = -0.34


def rgb(tint):
    return tuple(((v / 255 + 0.055) / 1.055) ** 2.4 for v in bytes.fromhex(tint)) + (1,)


def box(x0, x1, y0, y1, z0, z1):
    base = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)]
    top = [(x, y, z1) for x, y, _ in base]
    yield base[::-1]
    yield top
    for i in range(4):
        yield [base[i-1], base[i], top[i], top[i-1]]


def mesh(name, faces, color):
    vertices, indices = [], []
    for face in faces:
        indices.append(range(len(vertices), len(vertices) + len(face)))
        vertices.extend(face)
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], indices)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    paint(obj, color)


def paint(obj, tint):
    obj.data.materials.append(finish)
    colors = obj.data.color_attributes.new(name="Finish", type="BYTE_COLOR", domain="POINT")
    colors.data.foreach_set("color", list(rgb(tint)) * len(obj.data.vertices))


def structure():
    steel = list(box(-WIDTH, WIDTH, -.44, .68, 3.25, 3.9))
    steel.extend(box(-WIDTH, WIDTH, -.50, .71, 3.79, 3.88))
    for k in range(16):
        a, b = math.tau * k / 16, math.tau * (k+1) / 16
        steel.append([(.36 * math.cos(t), .36 * math.sin(t), z)
                      for t, z in [(a, -2), (b, -2), (b, 3.28), (a, 3.28)]])
    # Rear gallery, access ladder and two braces.
    for side in (-1, 1):
        x = side * 5.45
        steel.extend(box(x-.025, x+.025, .59, .66, 3.86, 4.82))
        steel.extend(box(min(0, x), max(0, x), .59, .66, 4.79, 4.86))
    for x in (4.9, 5.48):
        steel.extend(box(x-.04, x+.04, .72, .8, -1, 3.87))
    for k in range(14):
        z = k * .27
        steel.extend(box(4.9, 5.48, .73, .79, z, z+.055))
    mesh("Column, access ladder and gallery", steel, GREEN)
    mesh("Shade underneath gallery", box(-WIDTH, WIDTH, -.42, .67, 3.21, 3.26), "12362a")
    panels = list(box(-4.15, 4.15, FRONT, 0, 3.90, 7.98))
    for edge in (-4.15, 4.15):
        panels.extend(box(edge-.053, edge+.053, FRONT-.035, .07, 3.9, 8.035))
    for left, right in [(-WIDTH, -4.15), (4.15, WIDTH)]:
        panels.extend(box(left, right, FRONT, 0, 3.9, 5.93))
    for k in range(24):
        a, b = 4.15*(k/12-1), 4.15*((k+1)/12-1)
        top_a, top_b = 8.39 - .023*a*a, 8.39 - .023*b*b
        panels.extend([[(a, FRONT, 7.98), (b, FRONT, 7.98), (b, FRONT, top_b), (a, FRONT, top_a)],
                       [(b, 0, 7.98), (a, 0, 7.98), (a, 0, top_a), (b, 0, top_b)],
                       [(a, FRONT, top_a), (b, FRONT, top_b), (b, 0, top_b), (a, 0, top_a)]])
    mesh("White panels and arched head", panels, WHITE)


def grid():
    lines = []

    def line(l, r, lo, hi):
        lines.append([(l, FRONT-.008, lo), (r, FRONT-.008, lo), (r, FRONT-.008, hi), (l, FRONT-.008, hi)])

    for i in range(19):
        x = 4.04 - (18-i) * STEP
        w = .017 if i in (0, 9, 18) else .009
        line(x-w, x+w, 3.9, 7.98)
    line(-3.71, -3.68, 3.9, 7.98)
    for i in range(13):
        z = 7.98 - i * STEP
        w = .016 if i in (0, 2, 7) else .01
        line(-4.1, 4.05, z-w, z+w)
        if i >= 8:
            line(-6.31, -4.2, z-.008, z+.008)
            line(4.2, 6.31, z-.008, z+.008)
    mesh("Eighteen columns and ten score rails", lines, INK)


def label(value, x, z, size):
    text = bpy.data.curves.new(value, type="FONT")
    text.body, text.font = value, font
    text.size, text.align_x, text.align_y = size, "CENTER", "CENTER"
    text.resolution_u = 2
    obj = bpy.data.objects.new(value, text)
    bpy.context.collection.objects.link(obj)
    obj.location = (x, FRONT-.018, z)
    obj.rotation_euler.x = math.pi / 2


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
finish = bpy.data.materials.new("Enamel and type")
finish.use_nodes = True
colors = finish.node_tree.nodes.new("ShaderNodeVertexColor")
colors.layer_name = "Finish"
shader = finish.node_tree.nodes.get("Principled BSDF")
finish.node_tree.links.new(colors.outputs["Color"], shader.inputs["Base Color"])
font = bpy.data.fonts.load(str(ASSETS / "fonts/NotoSans-Bold-Latin.ttf"))
font.pack()
structure()
grid()
label("LEADERS", 0, 8.17, .42)
for row, heading in enumerate(("HOLE", "PAR")):
    z = 7.81 - row * STEP
    label(heading, -2.90, z, .31)
    for index, hole in enumerate(CARD):
        label(str(index+1 if row == 0 else hole[1]), 4.04 - (17.5-index) * STEP, z, .245)
bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS / "source_blender/augusta_board.blend"), compress=True)
# Leave live lettering editable in the source. Export one static painted mesh.
bpy.ops.object.select_all(action="DESELECT")
for obj in bpy.context.scene.objects:
    if obj.type == "FONT":
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
bpy.ops.object.convert(target="MESH")
for obj in bpy.context.selected_objects:
    paint(obj, INK)
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = bpy.data.objects["Column, access ladder and gallery"]
bpy.ops.object.join()
bpy.context.object.name = "Manual leader board"
bpy.ops.export_scene.gltf(filepath=str(ASSETS / "models/augusta_board.glb"),
                          use_selection=True, export_format="GLB", export_animations=False,
                          export_texcoords=False, export_vertex_color="MATERIAL")
