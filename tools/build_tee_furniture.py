"""Author the Magnolia Pines tee furnishings with Blender in background mode."""
from math import atan2, cos, radians, sin
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "game/assets"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0


def finish(name, hex_color, roughness, metallic=0.0):
    color = tuple(int(hex_color[i:i+2], 16) / 255 for i in (0, 2, 4))
    rgba = tuple(((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in color) + (1,)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = rgba
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = rgba
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


walnut = finish("Oiled black walnut", "705139", .66)
bronze = finish("Satin aged brass", "c39b5c", .35, .47)
enamel = finish("Magnolia green enamel", "183e35", .37, .06)
ivory = finish("Warm ivory enamel", "eddcb5", .42)
foot = finish("Patinated bronze", "404941", .63, .32)


def bevel(obj, width):
    mod = obj.modifiers.new("Rounded edge", "BEVEL")
    mod.width = width
    mod.segments = 3
    obj.modifiers.new("Weighted face normals", "WEIGHTED_NORMAL")


def box(name, dims, loc, mat, edge, tilt=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_euler.x = tilt
    obj.data.materials.append(mat)
    bevel(obj, edge)
    return obj


def disk(name, radius, depth, loc, tilt, mat):
    bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=radius, depth=depth, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler.x = tilt
    obj.data.materials.append(mat)
    bevel(obj, min(depth * .28, radius * .12))
    return obj


def assemble(name, parts, offset):
    # Keep editable component objects in the .blend; bake a single mesh for the GLB.
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    for obj in parts:
        for owner in list(obj.users_collection):
            owner.objects.unlink(obj)
        collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    copies = []
    for obj in parts:
        clone = obj.copy()
        clone.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(clone)
        clone.select_set(True)
        copies.append(clone)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    joined.name = name
    bpy.ops.export_scene.gltf(filepath=str(ASSETS / "models" / (name + ".glb")),
                              export_format="GLB", export_yup=True, use_selection=True,
                              export_animations=False, export_texcoords=False)
    bpy.data.objects.remove(joined, do_unlink=True)
    for obj in parts:
        obj.location.x += offset


parts = []
# A sloped hardwood wedge keeps the championship markers distinct from the ball.
front, back = -.16, .16
verts = [(x, y, z) for x in (-.32, .32) for y, z in
         ((front, .01), (back, .01), (back, .32), (front, .14))]
faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)]
mesh = bpy.data.meshes.new("Solid walnut block")
mesh.from_pydata(verts, [], faces)
mesh.update()
base = bpy.data.objects.new("Chamfered wedge", mesh)
bpy.context.scene.collection.objects.link(base)
base.data.materials.append(walnut)
bevel(base, .022)
parts.append(base)
tilt = atan2(.18, back - front)
normal = Vector((0, -sin(tilt), cos(tilt)))
top = Vector((0, 0, .23))
parts.append(box("Brass surround", (.585, .306, .012), top + .006*normal, bronze, .005, tilt))
parts.append(box("Enamel field", (.566, .286, .009), top + .015*normal, enamel, .004, tilt))
parts.append(disk("Brass medallion", .106, .010, top + .021*normal, tilt, bronze))
parts.append(disk("Ivory enamel center", .085, .009, top + .028*normal, tilt, ivory))
for x in (-.238, .238):
    parts.append(disk("Countersunk fastener", .012, .004, top + Vector((x,0,0)) + .021*normal, tilt, bronze))
assemble("tee_marker", parts, 1.3)

parts = []
for x in (-.64, .64):
    parts.append(box("Timber post", (.105, .11, 1.51), (x, .065, .68), walnut, .012))
    parts.append(box("Cast foot", (.118, .122, .225), (x, .065, .085), foot, .008))
    parts.append(box("Post cap", (.135, .14, .042), (x, .065, 1.43), bronze, .009))
parts.append(box("Club sign", (1.6, .115, .73), (0, 0, 1.03), walnut, .039))
parts.append(box("Gilt frame", (1.512, .027, .645), (0, -.063, 1.03), bronze, .012))
parts.append(box("Inset panel", (1.484, .015, .622), (0, -.079, 1.03), enamel, .007))
for x in (-.678, .678):
    for z in (.79, 1.27):
        parts.append(disk("Brass screw", .014, .005, (x,-.089,z), radians(90), bronze))
assemble("tee_sign", parts, 0)
bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS / "source_blender/tee_furniture.blend"), compress=True)
