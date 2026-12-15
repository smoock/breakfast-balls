"""Author the Magnolia Pines footbridge. Run blender -b -P tools/build_stone_bridge.py."""
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

ASSETS = Path(__file__).resolve().parents[1] / "game/assets"
SPAN = 7.0  # Local half length. Both ends meet grade at zero.
OPENING = 5.3
WALL = 1.18
BASE = -2.80
STONE = ("aa9d87", "938c7d", "b3ab99", "a6a08d", "a49d91", "afa695", "8b857c")
CAP = ("d2c5ac", "c5b99e", "d6cdb7", "c7bba5")
LICHEN = ("686956", "797460", "716d5d", "696557")
RNG = Random(1454)


def deck(x):
    return 0.63 * (1 - (x / SPAN) ** 2)


def arch(x):
    return 0.19 - 1.58 * (x / OPENING) ** 2


def rgba(code):
    return tuple(((c / 255 + 0.055) / 1.055) ** 2.4 for c in bytes.fromhex(code)) + (1,)


class Assembly:
    """Separate editable elements sharing one opaque vertex-color material."""
    def __init__(self, name):
        self.name = name
        self.vertices, self.colors, self.faces = [], [], []
        self.indices = {}

    def face(self, points, color, reverse=False):
        loop = []
        for p in points:
            coord = tuple(round(v, 6) for v in p)
            if coord not in self.indices:
                self.indices[coord] = len(self.vertices)
                self.vertices.append(coord)
            loop.append(self.indices[coord])
        tints = [color]*len(points) if isinstance(color, str) else color
        self.colors.extend(tints[::-1] if reverse else tints)
        self.faces.append(loop[::-1] if reverse else loop)

    def stone(self, corners, color, reverse):
        # Each block and its mortar partition the same surface. Overlaid quads
        # flicker in the long tee-to-green views on a phone.
        points = [Vector(p) for p in corners]
        inset = []
        for i, p in enumerate(points):
            a, b = points[i-1] - p, points[(i+1) % 4] - p
            inset.append(p + a.normalized() * RNG.uniform(.009, .017)
                         + b.normalized() * RNG.uniform(.009, .017))
        self.face(inset, color, reverse)
        for i in range(4):
            self.face([points[i-1], points[i], inset[i], inset[i-1]], "726d60", reverse)

    def mesh(self, material):
        data = bpy.data.meshes.new(self.name)
        data.from_pydata(self.vertices, [], self.faces)
        data.update()
        colors = data.color_attributes.new(name="Finish", type="BYTE_COLOR", domain="CORNER")
        colors.data.foreach_set("color", [v for code in self.colors for v in rgba(code)])
        data.materials.append(material)
        obj = bpy.data.objects.new(self.name, data)
        bpy.context.collection.objects.link(obj)
        return obj


def divisions(start, end, count):
    return [start + (end-start)*i/count for i in range(count+1)]


def vault():
    part = Assembly("Vault and keystone")
    # Radial joints spread toward the spring of the arch. Leave a broad,
    # pale keystone in the centre of the span.
    xs = divisions(-OPENING, OPENING, 27)
    for a, b in zip(xs, xs[1:]):
        u, v = arch(a), arch(b)
        part.face([(a,-WALL,u), (a,WALL,u), (b,WALL,v), (b,-WALL,v)], "716956")
        for side in [-1, 1]:
            y = side * WALL
            left, right = a*1.035, b*1.035
            stone = "ded1b2" if a < 0 < b else RNG.choice(CAP)
            part.stone([(a,y,u), (b,y,v), (right,y,v+.30), (left,y,u+.30)], stone, side>0)
            # Stone infill follows the arch below and the walkway above.
            top_a, top_b = deck(left)+.15, deck(right)+.15
            courses = max(1, round((top_a+top_b-u-v-.60)/.58))
            heights_a = divisions(u+.30, top_a, courses)
            heights_b = divisions(v+.30, top_b, courses)
            for i in range(courses):
                part.stone([(left,y,heights_a[i]), (right,y,heights_b[i]),
                            (right,y,heights_b[i+1]), (left,y,heights_a[i+1])],
                           RNG.choice(STONE), side>0)
    return part


def abutment(sign):
    part = Assembly("East abutment" if sign>0 else "West abutment")
    spring = arch(OPENING)
    # The abutments continue down below the waterline on both banks.
    heights = divisions(BASE, spring, 5) + [spring+.30]
    for side in [-1, 1]:
        y = side * WALL
        def point(t, n):
            x = OPENING + t*(SPAN-OPENING)
            if n < 6:
                return (sign*x, y, heights[n])
            x += OPENING*.035*(1-t)
            z = heights[-1] + (deck(x)+.15-heights[-1])*(n-6)/5
            return (sign*x, y, z)
        for row in range(11):
            cuts = [0,.18,.51,.84,1] if row%2 else [0,.33,.66,1]
            for a, b in zip(cuts, cuts[1:]):
                color = RNG.choice(LICHEN if row < 5 else STONE)
                block = [point(a,row), point(b,row), point(b,row+1), point(a,row+1)]
                if row < 5:
                    part.face(block, color, side*sign>0)
                else:
                    part.stone(block, color, side*sign>0)
    for x, top, outward in [(OPENING,spring,-sign), (SPAN,0,sign)]:
        ys = divisions(-WALL, WALL, 4)
        zs = divisions(BASE,top,5 if x==OPENING else 10)
        for a,b in zip(ys,ys[1:]):
            for low, high in zip(zs,zs[1:]):
                color = RNG.choice(LICHEN if low < -1.3 else STONE)
                block = [(sign*x,a,low), (sign*x,b,low), (sign*x,b,high), (sign*x,a,high)]
                if low < -1.3:
                    part.face(block, color, outward<0)
                else:
                    part.stone(block, color, outward<0)
    return part


def walk():
    part = Assembly("Gravel path")
    xs = divisions(-SPAN,SPAN,28)
    for a,b in zip(xs,xs[1:]):
        for side in [-1,1]:
            part.face([(a,0,deck(a)), (b,0,deck(b)), (b,side*.94,deck(b)), (a,side*.94,deck(a))],
                      ["d1b990","d1b990","ac9573","ac9573"], side<0)
    return part


def coping(side):
    part = Assembly("North coping" if side>0 else "South coping")
    profile = [(.94,0), (.94,.15), (.90,.15), (.90,.25), (.93,.28),
               (1.195,.28), (1.225,.25), (1.225,.15), (WALL,.15)]
    def section(x, lip):
        return [(x,side*w,deck(x)+h-lip*(h>.15)) for w,h in profile]
    xs = divisions(-SPAN,SPAN,28)
    for a,b in zip(xs,xs[1:]):
        # Small eased seams along the coping catch light at approach angles.
        cuts = [section(a,.012), section(a+.016,0), section(b-.016,0), section(b,.012)]
        tint = RNG.choice(CAP)
        for left,right in zip(cuts,cuts[1:]):
            for i in range(len(profile)-1):
                color = "807461" if i==0 else tint
                part.face([left[i],right[i],right[i+1],left[i+1]],color,side<0)
    for x in [-SPAN,SPAN]:
        end = section(x,.012) + [(x,side*WALL,0)]
        part.face(end,"a39983",side*x>0)
    return part


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    mat = bpy.data.materials.new("Weathered stone and gravel")
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = .91
    paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "Finish"
    mat.node_tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])
    parts = [vault(), abutment(-1), abutment(1), walk(), coping(-1), coping(1)]
    objects = [part.mesh(mat) for part in parts]
    bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS/"source_blender/stone_bridge.blend"), compress=True)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    bpy.context.object.name = "Stone footbridge"
    bpy.ops.export_scene.gltf(filepath=str(ASSETS/"models/stone_bridge.glb"), use_selection=True,
                              export_format="GLB", export_animations=False, export_yup=True,
                              export_texcoords=False, export_vertex_color="MATERIAL")


if __name__ == "__main__":
    main()
