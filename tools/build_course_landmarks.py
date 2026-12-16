"""Author lightweight course landmarks. Run Blender -b -P tools/build_course_landmarks.py."""

import math
import sys
from itertools import pairwise
from pathlib import Path
from random import Random

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_stone_bridge import ASSETS, Assembly


# The fronts face Blender -Y, Godot +Z. Keep deep foundations for sloped sites.
def box(part, x, y, z, w, d, h, paint):
    lo, hi = z, z + h
    a, b = x - w / 2, x + w / 2
    c, e = y - d / 2, y + d / 2
    ring = [(a, c), (b, c), (b, e), (a, e)]
    part.face([(u, v, hi) for u, v in ring], paint)
    for p, q in zip(ring, ring[1:] + ring[:1]):
        part.face([(*p, lo), (*q, lo), (*q, hi), (*p, hi)], paint)


def spire(part, x, y, z, rings, paint, count=12):
    for (r1, z1), (r2, z2) in pairwise(rings):

        def point(i, r, h):
            a = math.tau * i / count
            return (x + math.cos(a) * r, y + math.sin(a) * r, z + h)

        for i in range(count):
            part.face(
                [point(i, r1, z1), point(i + 1, r1, z1), point(i + 1, r2, z2), point(i, r2, z2)], paint
            )


def building(asset, kind, w, d, floors, stone, roof):
    part = Assembly(asset)
    eave = floors * 3.25 + 1.0
    x, y = w / 2, d / 2
    trim = "f2e1c5" if stone != "a65942" else "d7906c"
    box(part, 0, 0, -4, w, d, eave + 4, stone)
    for z in [0.65, eave - 0.5, eave]:
        box(part, 0, 0, z, w + 0.64, d + 0.64, 0.28, trim)
    # Hipped roof with masonry chimneys and deep lintelled windows.
    base = [(-x, -y), (x, -y), (x, y), (-x, y)]
    top = [(a * 0.92, b * 0.38) for a, b in base]
    for i in range(4):
        part.face(
            [
                (*base[i - 1], eave + 0.26),
                (*base[i], eave + 0.26),
                (*top[i], eave + 3.3),
                (*top[i - 1], eave + 3.3),
            ],
            roof,
        )
    part.face([(*p, eave + 3.3) for p in top], roof)
    for s in [-1, 1]:
        box(part, s * x * 0.74, 0, eave + 2.65, 1.35, 1.7, 2.6, stone)
        box(part, s * x * 0.74, 0, eave + 5.18, 1.62, 1.96, 0.28, trim)
    rng = Random(w)
    for sx, sy, count in [
        (0, -1, round(w / 3.1)),
        (-1, 0, round(d / 3.3)),
        (1, 0, round(d / 3.3)),
        (0, 1, round(w / 3.1)),
    ]:
        for row in range(floors):
            for col in range(count):
                offset = ((col + 0.5) / count - 0.5) * (w if sy else d)
                xx, yy = (offset, sy * y) if sy else (sx * x, offset)
                z = 1.35 + row * 3.25
                glass = rng.choice(["42606a", "425665", "29414f", "506874"])
                box(part, xx, yy, z, 1.7 if sy else 0.2, 0.2 if sy else 1.7, 2.18, trim)
                box(
                    part,
                    xx + sx * 0.14,
                    yy + sy * 0.14,
                    z + 0.14,
                    1.35 if sy else 0.12,
                    0.12 if sy else 1.35,
                    1.82,
                    glass,
                )
                box(
                    part,
                    xx + sx * 0.21,
                    yy + sy * 0.21,
                    z + 1.33,
                    1.37 if sy else 0.06,
                    0.06 if sy else 1.37,
                    0.09,
                    "eee5d7",
                )
    if kind == "grand":
        for sign in [-1, 1]:
            # Rounded sandstone bays and copper cupolas above the slate roof.
            a = (x - 1.4) * sign
            spire(
                part, a, -y + 0.5, 0, [(2.6, -2), (2.6, eave), (2.9, eave + 0.5), (2.9, eave + 1)], stone
            )
            spire(
                part,
                a,
                -y + 0.5,
                eave + 1,
                [(3, 0), (2, 2.8), (1.8, 3), (1.8, 5), (0.45, 7), (0.1, 9)],
                roof,
            )
            for level in range(floors):
                z = 1 + level * 3.25
                spire(part, a, -y + 0.5, z, [(2.7, 0), (2.7, 0.17)], trim)
                for i in range(-2, 3):
                    g = i * math.pi / 6
                    px, py = a + math.sin(g) * 2.56, -y + 0.5 - math.cos(g) * 2.56
                    box(part, px, py, z + 0.4, 0.68, 0.32, 1.96, "343f42")
        for i in range(-3, 4):
            box(part, i * 3.8, -y + 0.95, eave + 0.22, 2.1, 2.3, 1.8, stone)
            box(part, i * 3.8, -y - 0.24, eave + 0.45, 1.24, 0.12, 1.25, "283e45")
            spire(part, i * 3.8, -y + 1, eave + 2, [(1.66, 0), (0.16, 1.4)], roof, 4)
    elif kind == "club":
        for a in [-x + 3, 0, x - 3]:
            box(part, a, -y - 1, 0, 6, 2.8, 6.65, stone)
            for i in [-1.9, 0, 1.9]:
                box(part, a + i, -y - 2.46, 1, 1.35, 0.08, 4.9, "465a62")
            box(part, a, -y - 1, 6.6, 6.5, 3.15, 0.5, trim)
            spire(part, a, -y - 1, 7.1, [(3.45, 0), (2.4, 2.2)], roof, 8)
        for i in range(-7, 8):
            box(part, 2 * i, -y - 3, -0.1, 0.24, 0.28, 1.48, trim)
        box(part, 0, -y - 3, 1.28, 29, 0.3, 0.22, trim)
        spire(part, 0, 0, eave + 3.3, [(0.12, 0), (0.07, 6)], "f4ebdc", 6)
    return part


def hipped(part, x, y, w, d, z, h, roof, trim):
    box(part, x, y, z - 0.37, w + 0.6, d + 0.6, 0.4, trim)
    base = [(x + a * w * 0.5, y + b * d * 0.5, z) for a, b in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
    ridge = [(x + (a - x) * 0.78, y + (b - y) * 0.04, z + h) for a, b, _ in base]
    part.face(ridge, roof)
    for i in range(4):
        part.face([base[i - 1], base[i], ridge[i], ridge[i - 1]], roof)


def portico(part, x, y, w, height, columns, stone, arches=False):
    """Shaded colonnade facing the lawn."""
    bay = w / columns
    for i in range(columns + 1):
        at = x - w / 2 + i * bay
        for z, rise, width in [(-1, 1.7, 0.75), (0.65, height - 0.89, 0.46), (height - 0.3, 0.32, 0.68)]:
            box(part, at, y, z, width, width, rise, stone)
        if arches and i < columns:
            for j in range(10):
                a, b = j * math.pi / 10, (j + 1) * math.pi / 10

                def infill(t, at=at):
                    return (
                        at + bay * 0.5 - math.cos(t) * (bay * 0.5 - 0.22),
                        y - 0.1,
                        height - 0.18 - (1 - math.sin(t)) * bay * 0.48,
                    )

                p, q = infill(a), infill(b)
                part.face([p, q, (q[0], q[1], height), (p[0], p[1], height)], stone)
    box(part, x, y, height, w + 0.95, 0.65, 0.44, stone)


def clubhouse(site):
    """The finishing-hole facades share a modular porch, with local rooflines."""
    part = Assembly("club_" + site)
    # Plaster, trim, roof, main width, number of storeys
    wall, wood, roof, width, floors = {
        "pinehurst": ("e2ddce", "fff6df", "ae5137", 76, 1),
        "sawgrass": ("c8aa83", "e6d2b0", "873e30", 73, 2),
        "pebble": ("d9c9b0", "eee2c5", "946144", 62, 2),
        "torrey": ("ab9472", "584335", "52524b", 47, 2),
    }[site]
    rise = 4.15
    eaves = 0.8 + rise * floors
    box(part, 0, 0, -6, width, 18, eaves + 6, wall)
    # A dark recess carries the glass and the arcade's shadows.
    box(part, 0, -9.08, 0.35, width - 0.5, 0.3, eaves - 0.72, "483e36")
    hipped(part, 0, 0, width + 2, 20, eaves, 5.1 if site == "pinehurst" else 4, roof, wood)
    for side in [-1, 1]:
        wing = side * width * 0.5
        box(part, wing, 0, -6, 18, 16, 6 + eaves * 0.79, wall)
        hipped(part, wing, 0, 19, 18, eaves * 0.79, 3.3, roof, wood)
        for i in range(-2, 3):
            box(part, wing + i * 3.35, -8.1, 0.88, 2.4, 0.26, 2.72, wood)
            box(part, wing + i * 3.35, -8.28, 1.02, 2.09, 0.2, 2.41, "394a49")
    count = int(width / 3.8)
    for floor in range(floors):
        z = 0.65 + floor * rise
        for i in range(count):
            x = ((i + 0.5) / count - 0.5) * width
            box(part, x, -9.25, z, 3.14, 0.32, 3.34, wood)
            box(part, x, -9.45, z + 0.1, 2.80, 0.18, 3.06, "304449" if i % 4 else "455853")
            box(part, x, -9.61, z + 0.08, 0.09, 0.17, 3.1, wood)
            box(part, x, -9.61, z + 2.57, 2.97, 0.17, 0.08, wood)
    portico(part, 0, -13, width, 4.16, count, wood, site == "sawgrass")
    box(part, 0, -11, -3, width + 1, 5.5, 3.35, "978668")
    box(part, 0, -11, 4.14, width + 0.9, 5.1, 0.5, wood)
    if site == "pinehurst":
        hipped(part, 0, -11, width + 2, 6, 4.79, 1.73, roof, wood)
        for side in [-1, 1]:
            # White porch gables and the red tiled roof behind the 18th.
            x = side * 22
            portico(part, x, -15, 13, 5.05, 4, wood)
            part.face([(x - 7.3, -15.3, 5.4), (x + 7.3, -15.3, 5.4), (x, -15.3, 8.8)], wood)
            part.face([(x - 7.7, -15.4, 5.4), (x, -15.4, 8.9), (x, -3, 8.9), (x - 7.7, -3, 5.4)], roof)
            part.face([(x, -15.4, 8.9), (x + 7.7, -15.4, 5.4), (x + 7.7, -3, 5.4), (x, -3, 8.9)], roof)
        box(part, 0, 0, 9.5, 3.4, 3.4, 3, wood)
        spire(part, 0, 0, 12.4, [(2.83, 0), (0.06, 2.7)], roof, 4)
        spire(part, 0, 0, 14.9, [(0.1, 0), (0.045, 2.5)], wood, 6)
    else:
        # Second-floor viewing terrace.
        box(part, 0, -13.15, 5.53, width + 0.72, 0.25, 0.24, wood)
        for i in range(count * 3):
            x = (i / (count * 3 - 1) - 0.5) * width
            box(part, x, -13.12, 4.63, 0.115, 0.16, 0.92, wood)
        for side in [-1, 1]:
            x = side * width * 0.31
            box(part, x, -10, -0.6, 7, 9, eaves + 1.0, wall)
            hipped(part, x, -10, 8, 10, eaves + 0.4, 2.1, roof, wood)
            for floor in range(floors):
                for dx in [-1.51, 1.51]:
                    box(part, x + dx, -14.6, 0.74 + floor * rise, 2.4, 0.18, 3.07, wood)
                    box(part, x + dx, -14.75, 0.9 + floor * rise, 2.1, 0.15, 2.75, "394849")
        if site == "sawgrass":
            for x in [-22, 22]:
                box(part, x, 0, 8, 5, 5, 4, wall)
                for a in [-1, 1]:
                    for b in [-1, 1]:
                        box(part, x + a * 2, b * 2, 12, 0.79, 0.79, 3.4, wood)
                hipped(part, x, 0, 5.8, 5.8, 15.5, 2.25, roof, wood)
        if site == "torrey":
            hipped(part, 0, -11.9, width + 1, 6, 8.57, 2.3, roof, wood)
            for x in [-9, 9]:
                box(part, x, -4, 8, 2, 3, 6, "665444")
    return part


def railway():
    part = Assembly("links_shed")
    box(part, 0, 0, -3.1, 25, 9, 6.6, "423a32")
    hipped(part, 0, 0, 26, 10, 3.6, 1.7, "6c7874", "453d32")
    for i in range(-12, 13):
        box(part, i, -4.51, 0.01, 0.09, 0.16, 3.4, "635043")
    box(part, 0, -4.64, 1.16, 17.9, 0.22, 1.67, "49382c")
    for z in [1.17, 2.72]:
        box(part, 0, -4.79, z, 18, 0.08, 0.09, "c8b287")
    return part


def rock():
    p = Assembly("shore_rock")
    rng = Random(49)
    rings = []
    for scale, z in [(1.25, -0.48), (1, 0.38), (0.62, 0.84), (0.03, 0.93)]:
        ring = []
        for j in range(9):
            angle = j * math.tau / 9
            r = scale * rng.uniform(0.82, 1.13)
            ring.append((r * math.cos(angle), r * 0.78 * math.sin(angle), z + rng.uniform(-0.1, 0.1)))
        rings.append(ring)
    for layer in range(3):
        a, b = rings[layer : layer + 2]
        for i in range(9):
            tint = rng.choice(
                ["5b5148", "655d50", "4d4b47", "615751"] if layer < 2 else ["8a7d6b", "766c5e"]
            )
            p.face([a[i - 1], a[i], b[i - 1]], tint)
            p.face([a[i], b[i], b[i - 1]], tint)
    p.face(rings[-1], "74675a")
    return p


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    mat = bpy.data.materials.new("Sunlit masonry")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.92
    color = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Finish"
    mat.node_tree.links.new(color.outputs["Color"], bsdf.inputs["Base Color"])
    assemblies = [
        building("links_grand", "grand", 36, 16, 5, "a65942", "42434a"),
        building("links_club", "club", 33, 18, 2, "cebfa7", "54575c"),
        building("links_terrace", "terrace", 18, 14, 3, "b6a896", "4a525c"),
        building("links_inn", "terrace", 40, 18, 4, "bc9e76", "52565b"),
        railway(),
        *(clubhouse(site) for site in ["pinehurst", "sawgrass", "pebble", "torrey"]),
        rock(),
    ]
    for i, part in enumerate(assemblies):
        obj = part.mesh(mat)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=str(ASSETS / "models" / (part.name + ".glb")),
            use_selection=True,
            export_format="GLB",
            export_animations=False,
            export_yup=True,
            export_texcoords=False,
            export_vertex_color="MATERIAL",
        )
        obj.select_set(False)
        obj.location.x = 105 * i
        print(part.name, len(obj.data.vertices), "vertices")
    bpy.ops.wm.save_as_mainfile(
        filepath=str(ASSETS / "source_blender/course_landmarks.blend"), compress=True
    )


if __name__ == "__main__":
    main()
