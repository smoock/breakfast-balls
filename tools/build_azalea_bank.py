"""Generate original flowering shrubs for Magnolia Pines.

Run: blender --background --factory-startup --python tools/build_azalea_bank.py
One opaque, vertex-painted surface per cultivar. The editable file keeps the
leaf and flower layers separate for further sculpting or palette changes.
"""
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

ASSETS = Path(__file__).resolve().parents[1] / "game/assets"
UP = Vector((0, 0, 1))
GOLDEN_ANGLE = pi * (3 - sqrt(5))
# Width of flower trusses is exaggerated for readability at approach distance.
CULTIVARS = [
    ("Garden pink", "azalea_bank", [
        ("ae2152", "f04684", "ff79a6"),
        ("ce275b", "ff72a1", "ffb0bd"),
        ("a42055", "f94c98", "ff99c0")]),
    ("Cardinal", "azalea_bank_crimson", [
        ("96122e", "ef2041", "ff515b"),
        ("a31b27", "ff3c45", "ff796f"),
        ("a31b33", "ef2656", "ff597a")]),
    ("Snow", "azalea_bank_white", [
        ("d89691", "ffe6e0", "fff9ef"),
        ("e3bab1", "fff5ec", "fffdfa"),
        ("dcba8f", "fff2d9", "fffff3")]),
]
# Overlapping growing tips. East, north, height, followed by three radii.
LOBE_DATA = [
    (-1.08,  .00, .43, .61, .74, .65),
    ( -.46,  .25, .60, .82, .72, .83),
    (  .31,  .12, .66, .74, .75, .88),
    ( 1.05, -.05, .44, .65, .73, .65),
    ( -.48, -.44, .35, .72, .53, .58),
    (  .45, -.46, .39, .68, .54, .58),
    (  .77,  .55, .33, .63, .50, .52),
]


def direction(angle):
    return Vector((cos(angle), sin(angle), 0))


def ratio(vector, scales):
    return Vector(tuple(a/b for a, b in zip(vector, scales)))


def axes(normal):
    u = normal.orthogonal().normalized()
    return u, normal.cross(u)


class Layer:
    def __init__(self, name):
        self.name = name
        self.vertices = []
        self.colors = []
        self.faces = []

    def add(self, vertex, color):
        self.vertices.append(vertex)
        self.colors.append(color)
        return len(self.vertices) - 1

    def make(self, material):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        for face in mesh.polygons:
            face.use_smooth = True
        tint = mesh.color_attributes.new(name="Petals and leaves", type="BYTE_COLOR", domain="POINT")
        palette = {c: [v/255 for v in bytes.fromhex(c)] + [1] for c in set(self.colors)}
        tint.data.foreach_set("color_srgb", [v for c in self.colors for v in palette[c]])
        mesh.materials.append(material)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def canopy(mesh, center, radii, rng):
    """Dark foundation graduating into the leaf tips above."""
    p = mesh.add(center - UP * radii.z, "182f1c")
    count = 9
    for n, height in enumerate([-.73, -.24, .27, .75]):
        palette = [
            ("153721", "1d3421"),
            ("17412a", "204b29", "29512a"),
            ("2f572c", "265830", "346733"),
            ("3b7338", "4d7736", "46703b"),
        ][n]
        start = len(mesh.vertices)
        for i in range(count):
            a = tau * (i + n*.39 + rng.uniform(-.16, .16)) / count
            v = direction(a)*sqrt(1-height**2) + UP*height
            mesh.add(center + radii*v*rng.uniform(.89, 1.04), rng.choice(palette))
        for i in range(count):
            a, b = start+i, start+(i+1) % count
            if n == 0:
                mesh.faces.append((p, b, a))
            else:
                mesh.faces.extend([(a-count, b-count, a), (a, b-count, b)])
    top = mesh.add(center + UP*radii.z, "59843b")
    for i in range(count):
        mesh.faces.append((start+i, start+(i+1) % count, top))


def shoot(mesh, pos, normal, outward, length, rng):
    # A dark, broad base and a pointed, lighter outer leaf.
    axis = (outward + normal*rng.uniform(.24, .92)).normalized()
    side = axis.cross(normal).normalized()*length*rng.uniform(.24, .35)
    foot = pos - normal*.025
    mid = foot + axis*length*.51
    a = mesh.add(foot, "183b23")
    b = mesh.add(mid+side, rng.choice(("396b2e", "275c32")))
    c = mesh.add(mid-side, rng.choice(("204820", "34622c")))
    d = mesh.add(foot+axis*length+UP*rng.uniform(-.07, .04), rng.choice(("578231", "759744", "508742")))
    mesh.faces.extend([(a, b, c), (c, b, d)])


def floret(mesh, pos, normal, radius, palette, rng):
    # Ruffled five-lobed funnel with a recessed throat and bright rolled rim.
    u, v = axes(normal)
    throat, body, rim = palette
    center = mesh.add(pos, throat)
    phase = rng.uniform(0, tau)
    for i in range(10):
        a = phase + tau*i/10 + rng.uniform(-.075, .075)
        length = rng.uniform(.85, 1.13) if i % 2 else rng.uniform(.60, .84)
        lift = rng.uniform(.23, .43) if i % 2 else rng.uniform(.43, .63)
        mesh.add(pos+radius*(length*(cos(a)*u+sin(a)*v) + lift*normal), rim if i % 2 else body)
    for i in range(10):
        mesh.faces.append((center, center+1+i, center+1+(i+1) % 10))


def cultivar(name, palettes, seed):
    rng = Random(seed)
    foundation = Layer(name + " • foliage")
    buds = Layer(name + " • trusses")
    lobes = [(Vector(values[:3]), Vector(values[3:])*rng.uniform(.95, 1.03)) for values in LOBE_DATA]
    sites = []
    for center, radii in lobes:
        canopy(foundation, center, radii, rng)
        # Keep only exposed growing tips. Intersections between lobes need
        # neither flowers nor individual leaves.
        for i in range(70):
            z = 1 - 1.58*(i+.5)/70
            sphere = direction(i*GOLDEN_ANGLE + rng.uniform(-.2,.2))*sqrt(1-z*z) + UP*z
            pos = center + radii*sphere
            if pos.z < .16 or any(ratio(pos-other, scale).length < .99 for other, scale in lobes if other is not center):
                continue
            normal = ratio(sphere, radii).normalized()
            sites.append((pos, normal))
    rng.shuffle(sites)
    heads = []
    for pos, normal in sites:
        u, v = axes(normal)
        heading = rng.uniform(0, tau)
        radial = cos(heading)*u + sin(heading)*v
        if rng.random() < .76:
            shoot(foundation, pos, normal, radial, rng.uniform(.19,.27), rng)
        if len(heads) >= 68 or pos.z < .32 or normal.z < -.29:
            continue
        if any((pos-prior).length < .288 for prior in heads):
            continue
        heads.append(pos)
        for i in range(4):
            a = heading + i*GOLDEN_ANGLE
            shoot(foundation, pos, normal, cos(a)*u+sin(a)*v, rng.uniform(.18,.28), rng)
        size = rng.uniform(.124,.168)
        mid = pos + normal*rng.uniform(-.024,.022)
        color = rng.choice(palettes)
        for j in range(3):
            a = heading + tau*j/3
            offset = cos(a)*u + sin(a)*v
            outward = (normal + UP*.27 + offset*.62).normalized()
            floret(buds, mid+offset*size*.72, outward, size, color, rng)
        if rng.random() < .48:
            floret(buds, mid+normal*size*.47, normal, size*.76, rng.choice(palettes), rng)
    return foundation, buds


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    mat = bpy.data.materials.new("Evergreen azalea")
    mat.use_nodes = True
    paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "Petals and leaves"
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = .84
    mat.node_tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])
    groups = []
    for index, (name, filename, palette) in enumerate(CULTIVARS):
        obj = [layer.make(mat) for layer in cultivar(name, palette, 1731+index)]
        for part in obj:
            part.location.x = (index-1)*4.2
        groups.append((filename, obj))
    bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS / "source_blender/azalea_bank.blend"), compress=True)
    for filename, parts in groups:
        bpy.ops.object.select_all(action="DESELECT")
        for part in parts:
            part.location.x = 0
            part.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        print(filename, len(parts[0].data.polygons), "triangles", tuple(parts[0].dimensions))
        bpy.ops.export_scene.gltf(filepath=str(ASSETS/"models"/(filename+".glb")), export_format="GLB",
                                  use_selection=True, export_vertex_color="MATERIAL",
                                  export_texcoords=False, export_animations=False, export_yup=True)


if __name__ == "__main__":
    main()
