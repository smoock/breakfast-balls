"""Build the editable woodland and portable Godot meshes with Blender in background mode.

The textures in game/assets/models/woodland can be regenerated with paint_woodland_textures.py.
Every mesh is authored at the trunk foot in a 16-metre reference frame.
"""

import json
import math
import random
import struct
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / "game/assets/models"
SOURCE = ROOT / "game/assets/source_blender"
TEXTURES = MODELS / "woodland"
UP = Vector((0, 0, 1))
TAU = math.tau


def heading(angle):
    return Vector((math.cos(angle), math.sin(angle), 0))


def surface(name, texture, foliage=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(TEXTURES / texture), check_existing=True)
    color = nodes.new("ShaderNodeVertexColor")
    color.layer_name = "CanopyTint"
    mix = nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    links.new(tex.outputs["Color"], mix.inputs[1])
    links.new(color.outputs["Color"], mix.inputs[2])
    links.new(mix.outputs[0], bsdf.inputs["Base Color"])
    if foliage:
        links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = .94
    mat.use_backface_culling = not foliage
    return mat


class TreeMesh:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.points, self.faces, self.normals = [], [], []
        self.uv, self.colors, self.slots = [], [], []

    def vertex(self, point, normal, uv, tint):
        self.points.append(tuple(point))
        self.normals.append(tuple(normal.normalized()))
        self.uv.append(uv)
        self.colors.append((*tint, 1))
        return len(self.points) - 1

    def face(self, indices, slot):
        self.faces.append(indices)
        self.slots.append(slot)

    def limb(self, path, radii, sides, brightness=1):
        """Parallel rings follow a tapered limb, with repeating longitudinal bark UVs."""
        previous_x = None
        previous_ring = []
        distance = 0
        for i, (center, radius) in enumerate(zip(path, radii)):
            axis = (path[min(i+1, len(path)-1)] - path[max(0, i-1)]).normalized()
            if previous_x is None:
                previous_x = axis.cross(UP if abs(axis.z) < .9 else Vector((0, 1, 0))).normalized()
            side = (previous_x - axis*previous_x.dot(axis)).normalized()
            ortho = axis.cross(side).normalized()
            if i:
                distance += (center-path[i-1]).length
            ring = []
            for j in range(sides + 1):
                a = TAU*j/sides
                normal = side*math.cos(a) + ortho*math.sin(a)
                ripple = 1 + .065*math.sin(3*a+.5) + .03*math.cos(5*a-.2)
                tint = brightness*(.90+.08*min(center.z/7, 1)+.025*math.sin(a*3+.2*i))
                point = center + normal*radius*ripple
                ring.append(self.vertex(point, normal, (j/sides, distance/2.6), (tint, tint, tint)))
            if i:
                for j in range(sides):
                    self.face((previous_ring[j], previous_ring[j+1], ring[j+1], ring[j]), 0)
            previous_ring = ring
            previous_x = side

    def roots(self, radius, count):
        for i in range(count):
            direction = heading((i+self.rng.uniform(-.22, .22))*TAU/count)
            self.limb([direction*radius*.38+UP*.43,
                       direction*radius*.96+UP*.13,
                       direction*radius*self.rng.uniform(1.9, 2.7)-UP*.11],
                      [radius*.47, radius*.38, radius*.055], 5)

    def spray(self, origin, axis, across, reach, width, droop, tint, center):
        """A cupped, bowed spray carries the texture on a curved surface.

        Per-vertex crown normals give adjacent sprays a continuous volume under side lighting.
        """
        axis = axis.normalized()
        across = (across-axis*axis.dot(across)).normalized()
        previous = []
        for row, t in enumerate((0, .55, 1)):
            ring = []
            for col in (-1, 0, 1):
                pos = (origin + axis*reach*t + across*width*col
                       - UP*droop*(abs(col)*(.50 + .50*t) + t*t*.65)
                       + UP*math.sin(t*math.pi)*reach*.095)
                normal = pos-center
                normal.z *= .67
                normal.z += 1.35
                normal = normal.normalized()
                value = (.72 + .24*t + .05*(1-abs(col)))
                color = tuple(max(.12, min(1.0, x*value)) for x in tint)
                ring.append(self.vertex(pos, normal, ((col+1)*.5, t), color))
            if row:
                for j in (0, 1):
                    self.face((previous[j], ring[j], ring[j+1], previous[j+1]), 1)
            previous = ring

    def finish(self, name, materials):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        for item in materials:
            mesh.materials.append(item)
        uv_layer = mesh.uv_layers.new(name="Woodland UV")
        for poly, slot in zip(mesh.polygons, self.slots):
            poly.material_index = slot
            poly.use_smooth = True
            for loop_idx in poly.loop_indices:
                uv_layer.data[loop_idx].uv = self.uv[mesh.loops[loop_idx].vertex_index]
        colors = mesh.color_attributes.new(name="CanopyTint", type="BYTE_COLOR", domain="POINT")
        for entry, color in zip(colors.data, self.colors):
            entry.color = color
        mesh.normals_split_custom_set_from_vertices(self.normals)
        return obj


def pine():
    tree = TreeMesh(8021)
    rng = tree.rng
    def trunk(z):
        return Vector((.22*math.sin(z*.28), .13*math.sin(z*.4), z))
    tree.limb([trunk(z) for z in (-.12, .34, 3.2, 6.7, 10.5, 14.1, 15.95)],
              [.63, .47, .36, .28, .18, .083, .016], 10)
    tree.roots(.58, 6)
    for i in range(7):
        z = rng.uniform(2.8, 7.1)
        a = i*2.4
        r = rng.uniform(.5, 1.4)
        d = heading(a)
        p = trunk(z)
        tree.limb([p, p+d*r*.63-UP*.18, p+d*r+UP*rng.uniform(-.35, .35)], [.107, .077, .024], 5)
    # Long, skirted lower boughs give way to shorter, lifted top growth.
    for tier in range(11):
        t = tier/10
        z = 5.15 + 9.88*t
        count = 8 if tier < 7 else (7 if tier < 9 else 5)
        layer_reach = 4.6*(1-t)**.72 + .44
        for branch in range(count):
            angle = TAU*branch/count + tier*2.15 + rng.uniform(-.19, .19)
            d, side = heading(angle), heading(angle+math.pi/2)
            p = trunk(z+rng.uniform(-.34, .32)*(1-.55*t))
            length = layer_reach*rng.uniform(.72, 1.14)
            sag = (.86+.30*math.sin(branch))*((1-t)**.75)
            mid = p+d*length*.50-UP*sag*.51
            end = p+d*length + UP*(.13+.85*t - sag*.44)
            if tier < 7:
                tree.limb([p, mid, end-d*.16], [.117*(1-t)**.65+.016, .056, .014], 4)
            color = rng.uniform(.73, 1.00)
            tint = (color*(.89+.11*t), color, color*.93)
            axis = (end-p).normalized()
            bank = side + UP*rng.uniform(-.32, .32)
            tree.spray(p+d*length*.07, axis, bank, length*.99,
                       length*rng.uniform(.32, .46), .54+.18*(1-t), tint, trunk(z-.82))
            # Off-axis sprays interrupt the radial tiers and carry foliage into the lower gaps.
            if tier < 9:
                sign = -1 if branch % 2 else 1
                fork = heading(angle + sign*rng.uniform(.45, .82)) - UP*rng.uniform(.16, .48)
                tree.spray(mid, fork, heading(angle+math.pi/2+.45*sign), length*.63,
                           length*.22, .37, tint, trunk(z-.75))
    for i in range(4):
        d = heading(i*TAU/4)
        tree.spray(trunk(14.25), d*.24+UP, heading(i*TAU/4+math.pi/2), 1.74, .42, .23,
                   (.87, .99, .94), trunk(14.55))
    return tree


def mature_pine():
    tree = TreeMesh(412)
    rng = tree.rng
    # Exposed leaders on an older pine reach sideways toward canopy openings.
    def spine(z):
        return Vector((.025*z+.28*math.sin(.49*z), -.018*z+.22*math.sin(.36*z), z))
    tree.limb([spine(z) for z in (-.13, .37, 3.15, 6.30, 8.95, 11.6, 13.8, 15.6)],
              [.72, .54, .41, .32, .24, .17, .10, .035], 10)
    tree.roots(.65, 6)
    for i in range(12):
        t = i/11
        angle = i*2.39996 + rng.uniform(-.54, .50)
        d, side = heading(angle), heading(angle+math.pi/2)
        base = spine(5.2 + 8.4*t + rng.uniform(-.43, .40))
        reach = (4.8*(1-t)**.61+.52)*rng.uniform(.77, 1.14)
        elbow = base+d*reach*.44+side*rng.uniform(-.55, .55)+UP*rng.uniform(-.25, .40)
        knot = base+d*reach*.80+UP*(1.7-.9*t)
        tree.limb([base, elbow, knot], [.23-.13*t, .165-.095*t, .08-.046*t], 6)
        for branch in range(3):
            axis = heading(angle + (branch-1)*.86 + rng.uniform(-.37, .30))
            shoot = knot+axis*(.7+.50*(1-t))+UP*rng.uniform(.20, .86)
            tree.limb([elbow.lerp(knot, .83), shoot], [.072-.033*t, .026], 4)
            for frond in range(5):
                fork_angle = angle + (branch-1)*.85 + (frond-2)*.93 + rng.uniform(-.24, .24)
                outward = heading(fork_angle)
                direction = outward + UP*rng.uniform(.02, .93)
                across = heading(fork_angle+math.pi/2) + UP*rng.uniform(-.46, .48)
                amount = rng.uniform(1.79, 2.34)*(1-.27*t)
                tint = rng.uniform(.76, 1)
                center = base+d*reach*.47+UP*1.32
                tree.spray(shoot-outward*.25+UP*rng.uniform(-.22, .35),
                           direction, across, amount, amount*rng.uniform(.34, .54), rng.uniform(.36, .71),
                           (tint*.93, tint, tint*.94), center)
    height = max(p[2] for p in tree.points)
    tree.points = [(x, y, z*16/height) for x, y, z in tree.points]
    return tree


def deciduous(birch=False):
    tree = TreeMesh(754 if birch else 1245)
    rng = tree.rng
    radius = .34 if birch else .58
    tree.roots(radius, 5 if birch else 7)
    def spine(z):
        return Vector((.036*z+.19*math.sin(z*.45), -.024*z+.18*math.sin(z*.51), z))
    tree.limb([spine(z) for z in (-.12, .36, 2.8, 5.2, 8.4, 11.5, 14.15)],
              [radius*1.4, radius, radius*.87, radius*.74, radius*.50, radius*.27, radius*.07], 10)
    tiers = 12 if birch else 14
    for i in range(tiers):
        t = i/(tiers-1)
        angle = i*2.39996 + rng.uniform(-.24, .24)
        d, side = heading(angle), heading(angle+math.pi*.5)
        reach = ((2.3 if birch else 3.55)*(1-t)**.56 + .53) * rng.uniform(.84, 1.13)
        base = spine((3.7 if birch else 4.25) + 8.9*t)
        fork = base+d*reach*.40+side*rng.uniform(-.42, .42)+UP*(1.6-.40*t)
        hand = base+d*reach + side*rng.uniform(-.40, .40)+UP*((3.6 if birch else 3.0)-1.2*t)
        limb = (.17 if birch else .26)*(1-.64*t)
        tree.limb([base, fork, hand], [limb, limb*.69, limb*.22], 6)
        for j, turn in enumerate((-.85, -.17, .65)):
            outward = heading(angle+turn+rng.uniform(-.30, .30))
            joint = fork.lerp(hand, .40+.22*j)
            up = (1.26 if birch else 1.45) + rng.uniform(-.1, .72)
            spread = reach*.32+rng.uniform(.17, .65)
            tip = joint+outward*spread+UP*up
            tree.limb([joint, joint.lerp(tip, .52)+outward*.18, tip],
                      [limb*.35, limb*.24, .019], 4)
            bloom = rng.uniform(1.72, 2.37) if birch else rng.uniform(2.32, 2.94)
            if t > .82:
                bloom *= .85
            tree_center = Vector((.22, .13, 9.7 if birch else 10))
            for lobe in range(4 if not birch else 3):
                fan = angle + turn + (lobe-1.25)*1.47 + rng.uniform(-.32, .32)
                out = heading(fan)
                rise = rng.uniform(.02, .90) if lobe % 2 == 0 else rng.uniform(.6, 1.32)
                start = tip - out*.13 - UP*.35
                length = bloom*rng.uniform(.79, 1.17)
                color = rng.uniform(.73, 1) + .05*t
                tint = (color*(1.0 if birch else .96), color, color*(.77 if birch else .89))
                upturned = out + UP*rise
                bank = heading(fan+math.pi*.5) + UP*rng.uniform(-.63, .63)
                tree.spray(start, upturned, bank, length, length*(.42 if birch else .52),
                           rng.uniform(.55, .94) if birch else rng.uniform(.42, .73), tint, tree_center)
    # Fit the highest leaf to the same height the game uses for the crown collision envelope.
    height = max(p[2] for p in tree.points)
    tree.points = [(x, y, z*16/height) for x, y, z in tree.points]
    return tree


def export(obj, filename):
    # glTF permits relative image URIs in a GLB. One texture per species can be shared
    # across meshes; Godot's normal image importer then creates filtered mipmaps.
    with tempfile.TemporaryDirectory() as scratch:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        target = Path(scratch) / "tree.gltf"
        bpy.ops.export_scene.gltf(filepath=str(target), use_selection=True, export_format="GLTF_SEPARATE",
                                  export_yup=True, export_vertex_color="ACTIVE", export_tangents=False)
        scene = json.loads(target.read_text())
        for mat in scene["materials"]:
            if "Foliage" in mat["name"]:
                mat.update(alphaMode="MASK", alphaCutoff=.29, doubleSided=True)
        for image in scene["images"]:
            filename_png = Path(image["uri"]).name
            if not (TEXTURES / filename_png).is_file():
                raise RuntimeError(f"Missing authored texture {filename_png}")
            image["uri"] = "woodland/" + filename_png
        binary = (target.parent / scene["buffers"][0].pop("uri")).read_bytes()
        binary += b"\0" * (-len(binary) % 4)
        header = json.dumps(scene, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        glb = (struct.pack("<4sII", b"glTF", 2, 28+len(header)+len(binary))
               + struct.pack("<I4s", len(header), b"JSON") + header
               + struct.pack("<I4s", len(binary), b"BIN\0") + binary)
        (MODELS / filename).write_bytes(glb)
        triangles = sum(scene["accessors"][prim["indices"]]["count"]//3
                        for mesh in scene["meshes"] for prim in mesh["primitives"])
        print(f"WOODLAND_EXPORT {filename}: {triangles} triangles, {len(glb)} bytes")


def bake_tree_line(assets):
    """Render one side-lit elevation per species for the course's two far tree belts."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 6
    scene.cycles.use_denoising = False
    scene.cycles.transparent_max_bounces = 12
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = 1536, 384
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("Open shade")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes.get("Background")
    sky.inputs[0].default_value = (.73, .83, 1, 1)
    sky.inputs[1].default_value = .65
    bpy.ops.object.light_add(type="SUN")
    sun = bpy.context.object
    sun.rotation_euler = Vector((.58, .43, -.78)).to_track_quat("-Z", "Y").to_euler()
    sun.data.energy = 2.2
    sun.data.color = (1.0, .90, .72)
    sun.data.angle = math.radians(3)
    bpy.ops.object.camera_add(location=(0, -65, 8.45))
    camera = bpy.context.object
    camera.rotation_euler = Vector((0, 1, 0)).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 18 * len(assets)
    scene.camera = camera
    for i, obj in enumerate(assets):
        obj.location.x = (i-(len(assets)-1)/2) * 18
        obj.rotation_euler.z = (.36, 1.12, 2.7, .64)[i]
    scene.render.filepath = str(TEXTURES / "WoodlandEdge.png")
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
wood = surface("Furrowed bark", "FurrowedBark.png")
silver = surface("Silver birch bark", "SilverBark.png")
needles = surface("Foliage | white pine boughs", "PineBough.png", True)
leaves = surface("Foliage | summer leaf sprays", "OakSpray.png", True)

conifer = pine().finish("White pine", (wood, needles))
export(conifer, "tree_pine_a.glb")
old_pine = mature_pine().finish("Mature white pine", (wood, needles))
export(old_pine, "tree_mature_pine.glb")
old_pine.location.x = -15
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "pine_tree.blend"), compress=True)

oak = deciduous().finish("Parkland oak", (wood, leaves))
export(oak, "tree_broadleaf_a.glb")
birch = deciduous(True).finish("Silver birch", (silver, leaves))
export(birch, "tree_birch.glb")
conifer.location.x = -30
birch.location.x = 15
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "visual_v2_trees.blend"), compress=True)

bake_tree_line([conifer, oak, birch, old_pine])
