"""Static Blender fitting room. All player and club meshes link to export data."""
import json
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

from golfer_clubs import CLUBS, RADIUS
from golfer_heads import FITTINGS, ROSTER
from golfer_mesh import Geometry, ROOT, color, materials

TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def frame(matrix):
    return TO_BLENDER @ Matrix(matrix) @ TO_BLENDER.transposed()


def group(parent, name):
    folder = bpy.data.collections.new(name)
    parent.children.link(folder)
    return folder


def duplicate(collection, source, name, parent=None):
    """Keep editable meshes linked, allowing separate poses and dyes."""
    obj = source.copy()
    collection.objects.link(obj)
    obj.parent = parent
    obj.name = name
    return obj


def create(collection, name, data=None, parent=None):
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.parent = parent
    return obj


def paint(name, hexcode, roughness=.75, metallic=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color(hexcode), 1)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = m.diffuse_color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return m


def dye(body, name, palette):
    for slot in body.material_slots:
        label = slot.material.name
        if label not in palette:
            continue
        m = slot.material.copy()
        m.name = name + " / " + label
        m.diffuse_color = (*color(palette[label].strip("#")), 1)
        tree = m.node_tree
        bsdf = tree.nodes.get("Principled BSDF")
        dst = bsdf.inputs["Base Color"]
        source = dst.links[0].from_socket
        for node in tree.nodes:
            if node.type not in ("BSDF_PRINCIPLED", "OUTPUT_MATERIAL"):
                node.location.x -= 240
        mix = tree.nodes.new("ShaderNodeMixRGB")
        mix.label = "Player dye"
        mix.location = (-230, 230)
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1
        mix.inputs[2].default_value = m.diffuse_color
        tree.links.new(source, mix.inputs[1])
        tree.links.new(mix.outputs[0], dst)
        if label == "Skin":
            bsdf.inputs["Subsurface Weight"].default_value = .09
            bsdf.inputs["Subsurface Scale"].default_value = .004
        else:
            bsdf.inputs["Sheen Weight"].default_value = .12
        slot.link = "OBJECT"
        slot.material = m


def camera(folder, name, eye, target, width, lens=None):
    obj = create(folder, name, bpy.data.cameras.new(name))
    obj.location = eye
    obj.rotation_euler = (Vector(target)-Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    obj.data.clip_start = .004
    obj.data.display_size = .14
    if lens:
        obj.data.lens = lens
    else:
        obj.data.type = "ORTHO"
        obj.data.ortho_scale = width
    return obj


def light(collection, name, location, target, size, height, watts, tint):
    lamp = bpy.data.lights.new(name, "AREA")
    lamp.shape = "RECTANGLE"
    lamp.size = size
    lamp.size_y = height
    lamp.energy = watts
    lamp.color = color(tint)
    obj = create(collection, name, lamp)
    obj.location = location
    obj.rotation_euler = (Vector(target)-Vector(location)).to_track_quat("-Z", "Y").to_euler()
    return obj


def studio(scene, width, height):
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.max_bounces = 5
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = "//renders/" + scene.name
    world = bpy.data.worlds.new(scene.name + " fill")
    world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.58, .73, .86, 1)
    world.node_tree.nodes.get("Background").inputs["Strength"].default_value = .29
    scene.world = world
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -.68


def cove(collection, name, mat, span, depth, floor):
    path = [(span, floor)]
    for j in range(17):
        a = math.pi*.5*j/16
        path.append((-depth*(.50+.5*math.sin(a)), floor+.5*depth*(1-math.cos(a))))
    path.append((-depth, span))
    verts = [(x,y,z) for y,z in path for x in (-span, span)]
    faces = [(i,i+2,i+3,i+1) for i in range(0, len(verts)-2, 2)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    for f in mesh.polygons:
        f.use_smooth = True
    mesh.materials.append(mat)
    return create(collection, name, mesh)


def accessories(source):
    """Model the two engine primitives for the studio at game scale."""
    for name, tint in (("Shaft", "a5b5b3"), ("Rose shaft", "df7292")):
        geo = Geometry(name)
        geo.rings([(-.58,0,0,.0105,.0105),(.58,0,0,.006,.006)], "Hardware", color(tint), seg=24)
        source[name] = geo.finish()
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=RADIUS/1000)
    ball = bpy.context.object
    ball.name = "Dimpled ball"
    for face in ball.data.polygons:
        face.use_smooth = True
    cover = paint("Ball cover", "f5f4ed", .37)
    tree = cover.node_tree
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(ROOT / "game/assets/landscape/ball-dimples.png"))
    tex.image.colorspace_settings.name = "Non-Color"
    tex.image.pack()
    tex.location = (-665, -150)
    normal = tree.nodes.new("ShaderNodeNormalMap")
    normal.location = (-310, -160)
    tree.links.new(tex.outputs[0], normal.inputs["Color"])
    tree.links.new(normal.outputs[0], tree.nodes.get("Principled BSDF").inputs["Normal"])
    ball.data.materials.append(cover)
    source["Ball"] = ball
    geo = Geometry("Birch tee")
    geo.rings([(-.19,0,0,.003,.003),(-.08,0,0,.004,.004),(-.066,0,0,.011,.011),
               (-.059,0,0,.019,.019),(-.054,0,0,.019,.019)],
              "Haberdashery", color("d2bc91"), seg=16)
    source["Tee"] = geo.finish()


def reverse_lettering(obj):
    for slot in obj.material_slots:
        if slot.material != materials["Enamel"]:
            continue
        m = slot.material.copy()
        m.name = "Left-handed enamel"
        tree = m.node_tree
        tex = next(n for n in tree.nodes if n.type == "TEX_IMAGE")
        uv = tree.nodes.new("ShaderNodeTexCoord")
        uv.location = (-1115,250)
        mirror = tree.nodes.new("ShaderNodeVectorMath")
        mirror.location = (-885,250)
        mirror.operation = "MULTIPLY_ADD"
        mirror.inputs[1].default_value = (-1,1,1)
        mirror.inputs[2].default_value = (1,0,0)
        tree.links.new(uv.outputs["UV"],mirror.inputs[0])
        tree.links.new(mirror.outputs[0],tex.inputs[0])
        slot.link = "OBJECT"
        slot.material = m


def fit_player(scene, cameras, parent, source, index, pose):
    person = ROSTER[index]
    fit = FITTINGS[index]
    name = person.name
    folder = group(parent, "%02d   %s" % (index+1, name))
    anchor = create(folder, name)
    anchor.empty_display_size = .17
    anchor.location.x = (3.5-index)*1.065 + (.125 if index < 7 else -.125)
    sign = -1 if fit.left_handed else 1
    anchor.rotation_euler.z = .42*sign
    anchor.scale.x = sign
    rig = duplicate(folder, source["GolferRig"], name+" / Stance", anchor)
    rig.show_in_front = False
    kit = duplicate(folder, source["PlayerKit"], name+" / Kit", rig)
    kit.modifiers["Swing deformation"].object = rig
    dye(kit, name, {"Polo": pose["shirt"], "Skin": person.skin, "Tailoring": fit.chinos})
    bpy.context.view_layer.update()
    for bone in rig.pose.bones:
        bone.matrix = frame(pose["bones"][bone.name]) @ bone.bone.matrix_local
    labels = {"Face": "Face%d"%index, "Shaft": "Rose shaft" if fit.left_handed else "Shaft"}
    for part, transform in pose["pieces"].items():
        obj = duplicate(folder, source[labels.get(part, part)], name+" / "+part, anchor)
        obj.matrix_basis = frame(transform)
        if fit.left_handed and part == "Driver":
            reverse_lettering(obj)
    # Mark the ball centre from the actual lofted face, independent of the body fit.
    driver = source["Driver"]
    plane = min(v.co.x for v in driver.data.vertices)
    center = frame(pose["pieces"]["Driver"]) @ Vector((plane - RADIUS/1000, 0, 0))
    for label in ("Ball", "Tee"):
        duplicate(folder, source[label], name+" / "+label, anchor).location = center
    bpy.context.view_layer.update()
    rig.hide_set(True)
    # A camera just below the visor makes the likeness easy to inspect.
    pivot = anchor.matrix_world @ frame(pose["pieces"]["Face"])
    camera(cameras, "Portrait / "+name, pivot @ Vector((.26, 1.12, .05)),
           pivot @ Vector((0,.025,-.057)), 0, 65)
    pose_data = kit.evaluated_get(bpy.context.evaluated_depsgraph_get())
    return min(v.co.z for v in pose_data.data.vertices)


def lineup(scene, source, poses):
    studio(scene, 3000, 900)
    players = group(scene.collection, "01   Players at address")
    stage = group(scene.collection, "02   Magnolia Pines studio")
    cameras = group(stage, "Cameras")
    lights = group(stage, "Softboxes")
    soles = [fit_player(scene, cameras, players, source, i, pose) for i, pose in enumerate(poses)]
    if max(soles)-min(soles) > .005:
        raise ValueError("Check feet against the fitting surface: "+str(soles))
    print("Sole heights", [round(v, 4) for v in soles])
    cove(stage, "Seamless pine", paint("Pine cyclorama", "24493f"), 19, 3.7, min(soles)+.001)
    light(lights, "Window", (3.8,4.8,5), (0,0,1), 6, 3.4, 1150, "ffe5cd")
    light(lights, "Fill", (-5.0,3.4,3.1), (0,0,1.2), 4, 4, 535, "cce2ff")
    light(lights, "Hair light", (0,-1.1,3.6), (0,.27,1.5), 9, .9, 775, "fff0cf")
    light(lights, "Eye light", (0,3.35,1.1), (0,0,1.58), 8.5, 1.7, 250, "fff3e3")
    scene.camera = camera(cameras, "The full field", (0,12,1.62), (0,.30,.98), 8.95)


def prepare_view(scene):
    bpy.context.window.scene = scene
    for area in bpy.context.screen.areas:
        if area.type != "VIEW_3D":
            continue
        space = area.spaces.active
        space.overlay.show_overlays = False
        space.shading.type = "MATERIAL"
        space.shading.use_scene_lights = True
        space.shading.use_scene_world = False
        space.clip_start = .003
        view = space.region_3d
        view.view_distance = 5.1
        view.view_perspective = "CAMERA"
        view.view_camera_zoom = 12


def arrange(fittings):
    poses = json.loads(Path(fittings).read_text())
    if len(poses) != len(ROSTER):
        raise ValueError("Supply a full --studio capture containing the eight golfers")
    scene = bpy.context.scene
    scene.name = "01   The field"
    source = dict(bpy.data.objects.items())
    accessories(source)
    archive = group(scene.collection, "03   Rest meshes  •  linked into both displays")
    for obj in source.values():
        archive.objects.link(obj)
        scene.collection.objects.unlink(obj)
    archive.hide_render = True
    archive.hide_viewport = True
    lineup(scene, source, poses)
    bag = bpy.data.scenes.new("02   The bag")
    equipment(bag, source, poses[0])
    prepare_view(bag)
    prepare_view(scene)
    return scene


def tray(collection, name, center, half, material, radius=.008):
    x, y, z = half
    vertices = [(sx*x, sy*y, sz*z) for sz in (-1, 1)
                for sx,sy in ((-1,-1),(1,-1),(1,1),(-1,1))]
    faces = [(3,2,1,0),(4,5,6,7)]
    for i in range(4):
        j = (i+1) % 4
        faces.append((i,j,j+4,i+4))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(material)
    obj = create(collection, name, mesh)
    obj.location = center
    edge = obj.modifiers.new("Rolled edge", "BEVEL")
    edge.width = radius
    edge.segments = 4
    obj.modifiers.new("Soft reflections", "WEIGHTED_NORMAL")
    return obj


def equipment(scene, source, pose):
    """A two-tier display of all heads and a full set of assembled clubs beside it."""
    studio(scene, 3080, 960)
    scene.view_settings.exposure = -.28
    gallery = group(scene.collection, "01   Milled heads")
    complete = group(scene.collection, "02   Full length clubs")
    display = group(scene.collection, "03   Club fitting studio")
    brass = paint("Brushed brass", "edc884", .39, .58)
    green = paint("Bottle green felt", "133f36")
    rim = paint("Oiled oak", "372a1e", .54)
    letters = paint("Lettering", "fff1cf", .58, .08)
    tray(display, "Cabinet", (0,-.163,0), (1.14,.043,.374), rim, .018)
    tray(display, "Brass edging", (0,-.127,0), (1.094,.016,.339), brass)
    tray(display, "Lining", (0,-.118,0), (1.091,.015,.336), green)
    font = bpy.data.fonts.load(str(ROOT / "game/assets/fonts/LibreBaskerville.ttf"))
    font.pack()
    titles = ("Driver","3 Wood","5 Wood","4 Hybrid","5 Iron","6 Iron","7 Iron",
              "8 Iron","9 Iron","Pitching Wedge","Gap Wedge","Sand Wedge","Lob Wedge","Putter")
    # Preserve the real shaft angle at address for both the whole club and
    # the isolated views. The non-destructive mask leaves the ferrule visible.
    shaft = frame(pose["pieces"]["Shaft"])
    shaft.translation = Vector((0,0,0))
    shaft = shaft @ Matrix.Translation((0,0,-.58))
    handle = source["Handle"]
    socket = handle.vertex_groups.new(name="Hosel")
    socket.add([v.index for v in handle.data.vertices if v.co.z > .45], 1, "REPLACE")
    for i, (label, degrees) in enumerate(CLUBS):
        x, z = (3-i%7)*.308, (.5-i//7)*.316
        item = source[label]
        extent = -min(v.co.x for v in item.data.vertices)
        offset = -(RADIUS/1000+extent)*math.sin(math.radians(degrees))
        head = Matrix.Translation((0,item["heel"],offset)) @ item.matrix_basis
        station = create(gallery, titles[i])
        station.empty_display_size = .03
        station.location = (x+.027, -.035, z+.016)
        station.rotation_euler = (.20, -.06, math.radians(53 if i < 4 else 67))
        if i == 13:
            station.rotation_euler = (.20, -.57, math.radians(77))
        duplicate(gallery, item, label+" / Detail", station).matrix_basis = head
        collar = duplicate(gallery, handle, label+" / Hosel", station)
        collar.matrix_basis = shaft
        mask = collar.modifiers.new("Isolate ferrule", "MASK")
        mask.vertex_group = socket.name
        # A second collection off the edge of the display camera retains
        # the complete assembled clubs, each with its own pivot at the heel.
        full = create(complete, "Assembled / "+titles[i])
        full.empty_display_size = .04
        full.location = (3.1 + (13-i)*.31, 0, 0)
        full.rotation_euler.z = .08
        for part, transform in [(label,head), ("Shaft",shaft), ("Handle",shaft)]:
            duplicate(complete, source[part], label+" / "+part, full).matrix_basis = transform
        caption = bpy.data.curves.new(label + " title", "FONT")
        caption.font = font
        caption.body = titles[i]
        caption.align_x = "CENTER"
        caption.align_y = "CENTER"
        caption.size = .035
        caption.extrude = .0003
        caption.materials.append(letters)
        tag = create(display, label+" / Label", caption)
        tag.location = x,-.101,z-.108
        tag.rotation_euler = math.pi*.5, 0, math.pi
        if i % 7 < 6:
            tray(display, "Rule", (x-.154,-.103,z), (.0005,.001,.112), brass, .0004)
    tray(display, "Shelf", (0,-.103,0), (1.072,.001,.00055), brass, .0004)
    light(display, "Warm key", (.8,1.8,1.3), (0,0,0), 1.6, .5, 112, "fff1da")
    light(display, "Cool rim", (-1.8,.6,.5), (0,0,0), .44, 1.6, 69, "dce8ff")
    light(display, "Chrome strip", (0,.56,-.69), (0,0,.1), 2, .09, 21, "e3f2ff")
    camera(display, "Lengths", (5.12,7,.93), (5.12,-.32,.47), 4.6)
    scene.camera = camera(display, "The collection", (0,4,.012), (0,0,0), 2.20)
