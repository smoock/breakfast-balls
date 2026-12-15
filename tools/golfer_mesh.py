"""Construction utilities shared by the Blender golfer, wardrobe and equipment."""
import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
ANGLES = math.tau
sin, cos, exp = math.sin, math.cos, math.exp


def linear(value):
    value /= 255
    return value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def color(hexcode):
    return tuple(linear(int(hexcode[i:i + 2], 16)) for i in (0, 2, 4))


def shade(rgb, value):
    return tuple(min(1, c * value) for c in rgb)


def blend(a, b, factor):
    return tuple(x + (y - x) * factor for x, y in zip(a, b))


def smooth(t):
    t = min(1, max(0, t))
    return t * t * (3 - 2 * t)


def spline(profile, value):
    """Nonuniform cubic Hermite section through a list of measured profiles."""
    if value <= profile[0][0]:
        return profile[0][1:]
    for i in range(len(profile)-1):
        a, b = profile[i:i+2]
        if value > b[0]:
            continue
        c, d = profile[max(0, i-1)], profile[min(len(profile)-1, i+2)]
        size = b[0]-a[0]
        t = (value-a[0])/size
        return tuple(x + (y-x)*smooth(t) + size*t*(1-t)*(
            (1-t)*(y-v)/(b[0]-c[0]) - t*(w-x)/(d[0]-a[0]))
            for x, y, v, w in zip(a[1:], b[1:], c[1:], d[1:]))
    return profile[-1][1:]


def mm(p):
    return tuple(v*.001 for v in p)


def blender(p):
    return (p[0], -p[2], p[1])


def material(name, roughness, metallic=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes = m.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    vc = nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Tint"
    m.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    return m


materials = {}


def detail_texture(slot, title, rgba, *, clamp=False):
    """Packed RGB multiplied by Tint. The glTF exporter preserves both inputs."""
    height, width, _ = rgba.shape
    image = bpy.data.images.new(title, width=width, height=height, alpha=False)
    image.pixels.foreach_set(rgba.reshape(-1))
    image.pack()
    tree = materials[slot].node_tree
    vertex = next(n for n in tree.nodes if n.type == "VERTEX_COLOR")
    vertex.location = (-555,-100)
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.location = (-645,260)
    tex.image = image
    if clamp:
        tex.extension = "EXTEND"
    mix = tree.nodes.new("ShaderNodeMixRGB")
    mix.location = (-240,150)
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    tree.links.new(tex.outputs["Color"], mix.inputs[1])
    tree.links.new(vertex.outputs["Color"], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.get("Principled BSDF").inputs["Base Color"])


def make_materials():
    for name, roughness, metallic in [
        ("Polo", .82, 0), ("Skin", .63, 0), ("Complexion", .65, 0),
        ("Hair", .78, 0), ("Haberdashery", .75, 0), ("Tailoring", .84, 0),
        ("Hardware", .29, .58), ("Enamel", .21, .25), ("Grip", .84, 0),
    ]:
        materials[name] = material(name, roughness, metallic)


white = (1, 1, 1)
trousers = (.92,.92,.92)
leather = color("403328")
ivory = color("f3efdf")
sole = color("393b39")
bones = {"Pelvis": (0, 1.08, .035), "SwingTorso": (0, 1.12, 0), "Head": (0, 2.04, -.16)}
for s in (-1, 1):
    for part, p in (("Thigh", (s*.158, 1.15, .035)), ("Shin", (s*.158, .64, .035)),
                    ("Shoe", (s*.158, .075, -.065)), ("Upper", (s*.28, 1.72, -.06)),
                    ("Fore", (s*.28, 1.29, -.06)), ("Hand", (s*.28, .89, -.06))):
        bones[part + str(s)] = p


def group(name):
    return {name: 1.0}


def joint(a, b, t):
    t = smooth(t)
    return {a: 1 - t, b: t}


class Geometry:
    """Closed ring surfaces, sheets and swept paths, all in game-space metres."""
    def __init__(self, name):
        self.name = name
        self.uvs = {}
        self.verts, self.faces, self.colors, self.groups, self.slots = [], [], [], [], []

    def vert(self, p, col, weights):
        self.verts.append(blender(p))
        self.colors.append((*col, 1))
        self.groups.append(weights)
        return len(self.verts) - 1

    def face(self, indices, mat):
        self.faces.append(indices)
        self.slots.append(mat)

    def surface(self, rows, mat, wrap=True, cap=True):
        for lower, upper in zip(rows, rows[1:]):
            for j in range(len(lower) if wrap else len(lower)-1):
                k = (j+1) % len(lower)
                self.face((lower[j], upper[j], upper[k], lower[k]), mat)
        if wrap and cap:
            self.face(tuple(rows[0]), mat)
            self.face(tuple(reversed(rows[-1])), mat)

    def rings(self, profile, mat, col, weights=None, seg=32, shape=None, tint=None, cap=True):
        rows = []
        for i, (y, x, z, rx, rz) in enumerate(profile):
            row = []
            for j in range(seg):
                a = ANGLES * j / seg
                p = (x + rx * sin(a), y, z - rz * cos(a))
                if shape:
                    p = shape(i, a, p)
                wc = weights(p) if callable(weights) else weights
                rgb = tint(i, a, p) if tint else col
                row.append(self.vert(p, rgb, wc))
            rows.append(row)
        self.surface(rows, mat, cap=cap)

    def oval(self, center, radii, mat, col, weights=None, seg=16, count=8):
        x, y, z = center
        rx, ry, rz = radii
        rows = []
        for i in range(count+1):
            a = math.pi * (.001 + .998*i/count)
            rows.append((y-ry*cos(a), x, z, rx*sin(a), rz*sin(a)))
        self.rings(rows, mat, col, weights, seg)

    def tube(self, points, radii, mat, col, weights=None, sides=7, aspect=1):
        rows = []
        for i, p in enumerate(points):
            direction = (Vector(points[min(len(points)-1, i+1)]) - Vector(points[max(0, i-1)])).normalized()
            # Transport one frame along the path. Choosing a new reference at
            # every sample can twist the connecting faces through 180 degrees.
            if i == 0:
                u = direction.orthogonal().normalized()
            else:
                u = (u - direction * u.dot(direction)).normalized()
                if u.length < .5:
                    u = direction.orthogonal().normalized()
            v = direction.cross(u)
            row = []
            for j in range(sides):
                a = ANGLES*j/sides
                pt = Vector(p) + radii[i]*(u*cos(a) + aspect*v*sin(a))
                row.append(self.vert(pt, col, weights(pt) if callable(weights) else weights))
            rows.append(row)
        self.surface(rows[::-1], mat, cap=points[0] != points[-1])

    def finish(self, rig=None):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        if mesh.validate():
            raise ValueError("Invalid geometry in " + self.name)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        used = list(dict.fromkeys(self.slots))
        for slot in used:
            mesh.materials.append(materials[slot])
        for poly, slot in zip(mesh.polygons, self.slots):
            poly.material_index = used.index(slot)
            poly.use_smooth = True
        vc = mesh.color_attributes.new(name="Tint", type="FLOAT_COLOR", domain="POINT")
        vc.data.foreach_set("color", [c for rgba in self.colors for c in rgba])
        mesh.color_attributes.active_color = vc
        if "Polo" in used:
            uv = mesh.uv_layers.new(name="Cloth weave")
            for loop in mesh.loops:
                x,bz,y = self.verts[loop.vertex_index]
                # Slightly diagonal projection keeps the weave continuous at tailoring seams.
                uv.data[loop.index].uv = ((x+.52*bz)/.112, y/.112)
        if self.uvs:
            uv = mesh.uv_layers.new(name="Portrait" if "Complexion" in used else "Badge")
            for loop in mesh.loops:
                uv.data[loop.index].uv = self.uvs.get(loop.vertex_index, (0, 0))
        if rig:
            obj.parent = rig
            groups = {name: obj.vertex_groups.new(name=name) for name in bones}
            for idx, weights in enumerate(self.groups):
                for name, w in weights.items():
                    if w > 0:
                        groups[name].add([idx], w, "REPLACE")
            mod = obj.modifiers.new("Swing deformation", "ARMATURE")
            mod.object = rig
        return obj
