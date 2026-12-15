"""blender -b -P tools/build_bengal_head.py — create the mascot on the golfer's HeadPivot."""
from math import cos, sin, pi, exp
from pathlib import Path

import bpy

assets = Path(__file__).resolve().parents[1] / "game/assets"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

# One vertex-painted surface in game. Keep the pieces separate in the editable file.
mat = bpy.data.materials.new("Bengal")
mat.use_nodes = True
shader = mat.node_tree.nodes["Principled BSDF"]
shader.inputs["Roughness"].default_value = .78
paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
paint.layer_name = "Tint"
mat.node_tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])


def rgb(code):
    return tuple(((int(code[i:i+2], 16) / 255 + .055) / 1.055)**2.4 for i in (0, 2, 4)) + (1,)


orange, cream, ink, gold, green = map(rgb, ("df812d", "fff1cf", "2b2120", "e8b155", "194733"))


def wrap(name, rings, tint, closed=True):
    """Sweep horizontal rings in game-space millimetres, front at -Z."""
    n = len(rings[0])
    indices = {}
    # Collapse the poles to single vertices.
    points = [(round(x/1000, 7), round(-z/1000, 7), round(y/1000, 7))
              for row in rings for x, y, z in row]
    ids = [indices.setdefault(p, len(indices)) for p in points]
    faces = []
    colors = []
    for i in range(len(rings) - 1):
        for j in range(n if closed else n - 1):
            a, b = i * n + j, i * n + (j + 1) % n
            faces.append(tuple(dict.fromkeys(ids[k] for k in (a, a + n, b + n, b))))
            colors.append(tint(i, j) if callable(tint) else tint)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(list(indices), [], faces)
    assert not mesh.validate(), f"Invalid faces in {name}"
    mesh.materials.append(mat)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    attr = mesh.color_attributes.new(name="Tint", type="BYTE_COLOR", domain="CORNER")
    for poly, rgba in zip(mesh.polygons, colors):
        for loop in poly.loop_indices:
            attr.data[loop].color = rgba
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def oval(name, center, radii, tint, tilt=0, yaw=0, n=12, steps=7):
    def point(a, t):
        x, y, z = radii[0]*sin(a)*cos(t), radii[1]*sin(t), -radii[2]*cos(a)*cos(t)
        x, y = x*cos(tilt)-y*sin(tilt), x*sin(tilt)+y*cos(tilt)
        return center[0]+x*cos(yaw)-z*sin(yaw), center[1]+y, center[2]+x*sin(yaw)+z*cos(yaw)
    return wrap(name, [[point(2*pi*j/n, pi*(i/steps-.5)) for j in range(n)]
                       for i in range(steps+1)], tint)


# Place edges along the markings to keep stripes crisp without a texture or decal.
angles = [2*pi*j/56 for j in range(56)]
profile = [(-162, 0, 0, -36), (-150, 72, 91, -22), (-125, 110, 122, -10),
           (-83, 155, 144, 0), (-37, 158, 151, 2), (4, 157, 150, 3),
           (64, 150, 145, 6), (111, 141, 132, 9), (142, 122, 116, 12),
           (172, 93, 90, 12), (188, 58, 56, 12), (196, 0, 0, 12)]


def skull(a, y, row):
    for lo, hi in zip(profile, profile[1:]):
        if y <= hi[0]:
            t = (y - lo[0]) / (hi[0] - lo[0])
            w, d, z = [x + (u-x)*t for x, u in zip(lo[1:], hi[1:])]
            ruff = {4: 19, 6: 30, 9: 21}.get(row, 0)*exp(-((abs(sin(a))-1)/.18)**2)
            return (w+ruff)*sin(a), y, z-d*cos(a)


def stripes(a):
    # Vary stripe length at the temple, then turn upwards towards the nape.
    side = abs(sin(a))

    def band(y, width, taper):
        w = width*max(.04, min(1, taper*4))
        return y-w, y+w

    return [-162, -149, -130, *band(-106+7*cos(6*a), 9+3*cos(4*a), .58-cos(a)),
            -80+4*cos(5*a), *band(-55+8*cos(5*a), 11+3*cos(9*a), .83-cos(a)),
            -28+5*cos(6*a), *band(-2+12*cos(6*a), 12+3*cos(9*a), .73-cos(a)),
            35, 67, 95, 121, *band(139+5*cos(6*a), 9, .83-side),
            *band(169+5*cos(8*a), 8, .69-side), 188, 196]


def coat(i, j):
    a = (j+.5)*2*pi/len(angles)
    if i in (3, 6, 9) and cos(a) < {3: .58, 6: .83, 9: .73}[i]:
        return ink
    if i < 3 or (i <= 6 and cos(a) > -.18) or (i < 9 and -.03 < cos(a) < .82):
        return cream
    if i in (15, 17) and abs(sin(a)) < (.83 if i == 15 else .69):
        return ink
    return orange


head = wrap("BengalHead", [[skull(a, y, i) for a, y in zip(angles, row)]
                           for i, row in enumerate(zip(*(stripes(a) for a in angles)))], coat)

for s in (-1, 1):
    # Dark-backed rounded ears with the pale Bengal spots visible at address.
    oval("Ear", (s*124, 153, 33), (55, 65, 29), ink, -s*.52, s*.38, 18, 9)
    oval("Ear lining", (s*130, 154, 22), (43, 49, 23), orange, -s*.52, s*.38)
    oval("Ear fluff", (s*134, 152, 17), (33, 37, 22), cream, -s*.52, s*.38)
    oval("Ear spot", (s*118, 168, 54), (28, 27, 9), cream, -s*.52, s*.38)
    oval("Brow", (s*65, 32, -128), (54, 20, 19), cream, s*.26, s*.39)
    oval("Arch", (s*60, 32, -142), (49, 8, 10), ink, s*.30, s*.36)
    oval("Lid", (s*63, 10, -133), (40, 25, 17), ink, s*.16, s*.4, 16)
    oval("Eye", (s*64, 10, -138), (32, 19, 15), cream, s*.16, s*.4)
    oval("Iris", (s*61, 10, -145), (21, 19, 11), gold, 0, s*.4)
    oval("Pupil", (s*59, 12, -151), (13, 15, 9), ink, 0, s*.4)
    oval("Glint", (s*59+5, 19, -160), (5, 5, 4), cream, n=8, steps=4)

oval("Bridge", (0, -27, -140), (39, 69, 39), orange, n=18, steps=10)
oval("Chin", (0, -118, -128), (78, 48, 54), cream, n=18, steps=9)
for s in (-1, 1):
    oval("Smile", (s*39, -92, -157), (60, 29, 33), ink, s*.32)
    oval("Muzzle", (s*42, -74, -160), (56, 40, 49), cream, s*.12, s*.17, 18, 9)
    for x, y, z in [(45, -78, -208), (60, -67, -208), (66, -81, -204)]:
        oval("Freckle", (s*x, y, z), (3.5, 3.5, 3), ink, n=7, steps=4)

wrap("Nose", [[(w*sin(a*pi/8), y, z-d*cos(a*pi/8)) for a in range(16)]
              for y, w, d, z in [(-72, 0, 0, -203), (-65, 19, 14, -201), (-50, 37, 22, -195),
                                  (-38, 35, 20, -191), (-34, 0, 0, -184)]],
     lambda i, j: ink if i < 2 else rgb("a95536"))

# Bound green band and contoured visor bill. The magnolia echoes the polo embroidery.
wrap("Band", [[(w*sin(a), y-10*(1-cos(a)), 6-d*cos(a)) for a in angles]
              for y, w, d in [(62, 143, 141), (62, 157, 153), (67, 158, 154), (112, 152, 149),
                              (117, 151, 148), (117, 137, 136)]],
     lambda i, j: green if i == 2 else gold)
for s in (-1, 1):
    oval("Leaf", (s*26, 85, -145), (14, 5, 3), rgb("93a64b"), -s*.3, s*.22, n=8, steps=4)
for k in range(5):
    a = k*2*pi/5
    oval("Magnolia", (10*sin(a), 89+10*cos(a), -146), (6, 10, 3), cream, -a, n=8, steps=4)
oval("Pollen", (0, 89, -150), (6, 6, 3), gold, n=8, steps=4)


def bill(a, lift):
    x, z = 153*sin(a), -116-119*cos(a)
    return x, 68-27*(x/153)**2+lift, z


wrap("Bill", [[bill(a, h) for a in angles] for h in (-6, -3, 2)],
     lambda i, j: gold if i == 0 else cream)
for h, tint, direction in [(-6, green, -1), (2, cream, 1)]:
    span = [(a-pi/2)*direction for a in angles[:len(angles)//2+1]]
    wrap("Visor", [[bill(a, h) for a in span], [bill(pi-a, h) for a in span]], tint, closed=False)

bpy.context.view_layer.objects.active = head
bpy.ops.wm.save_as_mainfile(filepath=str(assets / "source_blender/bengal_head.blend"), compress=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.join()
model = assets / "models/bengal_head.glb"
bpy.ops.export_scene.gltf(filepath=str(model), export_format="GLB", export_animations=False,
                          export_yup=True, export_texcoords=False)
print("Exported", model, model.stat().st_size, "bytes")
