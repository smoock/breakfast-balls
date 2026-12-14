"""Build the original Magnolia Pines understory. Run with Blender --background --python."""
from pathlib import Path
from random import Random
from math import cos, sin, tau
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / 'game/assets/models'
SOURCE = ROOT / 'game/assets/source_blender'
UP = Vector((0, 0, 1))


def heading(angle):
    return Vector((cos(angle), sin(angle), 0))


def linear_color(srgb):
    rgb = [int(srgb[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x < 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in rgb) + (1,)


class Foliage:
    """One opaque, double-sided vertex-painted mesh per plant."""
    def __init__(self, name):
        self.name = name
        self.points = []
        self.faces = []
        self.colors = []

    def surface(self, verts, triangles, colors):
        base = len(self.points)
        self.points.extend(verts)
        self.colors.extend(colors)
        for tri in triangles:
            self.faces.append(tuple(v + base for v in tri))

    def leaf(self, base, direction, length, width, lift, shade, light):
        # A creased midrib catches the sun and the pointed tip keeps a clean silhouette.
        lateral = UP.cross(direction).normalized()
        mid = base + direction * (length * 0.47) + UP * (lift * 0.65)
        tip = base + direction * length + UP * lift
        self.surface([base, mid - lateral * width, mid + UP * (width * 0.28),
                      mid + lateral * width, tip],
                     [(0, 1, 2), (0, 2, 3), (1, 4, 2), (2, 4, 3)],
                     [shade, shade, light, light, light])

    def stem(self, start, end, radius, shade, light):
        # Triangular cross sections remain legible even behind the leaves.
        axis = (end-start).normalized()
        u = axis.cross(Vector((1, 0, 0))).normalized()
        v = axis.cross(u)
        offsets = [radius * (u*cos(a*tau/3) + v*sin(a*tau/3)) for a in range(3)]
        self.surface([start+p for p in offsets] + [end+p*0.48 for p in offsets],
                     [(i, (i+1) % 3, i+3) for i in range(3)]
                     + [((i+1) % 3, (i+1) % 3 + 3, i+3) for i in range(3)],
                     [shade]*3 + [light]*3)

    def object(self, material):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        for face in mesh.polygons:
            face.use_smooth = True
        tint = mesh.color_attributes.new(name='Plant tint', type='BYTE_COLOR', domain='POINT')
        palette = {code: linear_color(code) for code in set(self.colors)}
        tint.data.foreach_set('color', [channel for code in self.colors for channel in palette[code]])
        mesh.materials.append(material)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def build_sedge():
    rng = Random(751)
    mesh = Foliage('Sedge tussock')
    for clump in range(3):
        root = heading(clump*tau/3) * 0.13
        for blade in range(5):
            angle = (blade + rng.uniform(-0.3, 0.3)) * tau/5 + clump*1.2
            direction = heading(angle)
            width = rng.uniform(0.022, 0.041)
            height = rng.uniform(0.22, 0.57)
            side = UP.cross(direction) * width
            base = root + direction * rng.uniform(0.02, 0.09)
            knee = base + direction * height*0.32 + UP * height*0.70
            tip = base + direction * height*rng.uniform(0.52, 1.14) + UP*height
            light = rng.choice(['899343', '758341', 'a5a45b', '738445'])
            mesh.surface([base-side, base+side, knee+side*.54, knee-side*.54, tip],
                         [(0, 1, 2), (0, 2, 3), (3, 2, 4)],
                         ['344d2e', '40552b', light, '718046', light])
    return mesh


def build_fern():
    rng = Random(422)
    mesh = Foliage('Lady fern')
    for i in range(8):
        angle = i*tau/8 + rng.uniform(-.17, .17)
        direction = heading(angle)
        length = rng.uniform(.55, .92)
        height = rng.uniform(.38, .68)
        base = direction * .035
        def rib(t):
            return base + direction * (length * t) + UP * (height*(1.9*t - 1.18*t*t))
        side = UP.cross(direction)
        # Continuous arched rachis, with paired and slightly staggered leaflets.
        for j in range(5):
            a, b = rib(j/5), rib((j+1)/5)
            mesh.surface([a-side*.009, a+side*.009, b+side*.005, b-side*.005],
                         [(0, 2, 1), (0, 3, 2)], ['41572b']*2 + ['849346']*2)
        for j in range(5):
            t = .16 + j*.15
            length_pinna = (.22 - .11*t + .075*sin(t*3.14))*length
            for hand in (-1, 1):
                start = rib(t + .021*hand)
                spread = (direction*(.40+.46*t) + side*hand).normalized()
                mesh.leaf(start, spread, length_pinna, .045*(1.1-.55*t),
                          .035*(1-2*t), '345732', '73924b' if i%3 else '829848')
        mesh.leaf(rib(.86), direction, length*.19, .033, -.035, '487142', '7c974d')
    return mesh


def build_azalea():
    rng = Random(532)
    mesh = Foliage('Southern azalea')
    leaf_shade = ['466840', '597044', '426450']
    leaf_light = ['739053', '89995a', '648656', '779558']
    # Interwoven stems form an asymmetric mound, tallest near its center.
    for shoot in range(26):
        angle = shoot * 2.39996 + rng.uniform(-.17, .17)
        direction = heading(angle)
        radius = (.18 + .67 * ((shoot+.5)/26)**.6) * rng.uniform(.85, 1.16)
        height = .91 - .45*radius + rng.uniform(-.15,.14)
        foot = direction*radius*.28 + Vector((.06,.04,-.045))
        shoulder = direction*radius*.74 + UP*height*.51
        crown = direction*radius + UP*height
        mesh.stem(foot, shoulder, .022, '493f2f', '655642')
        mesh.stem(shoulder, crown, .017, '514830', '70633e')
        for k in range(9):
            elevation = -.28 + 1.24*k/8
            whorl = heading(angle + k*2.25 + rng.uniform(-.22, .22))
            start = shoulder.lerp(crown, elevation)
            length = rng.uniform(.18,.34)
            mesh.leaf(start, whorl, length, length*rng.uniform(.22,.30),
                      rng.uniform(-.04,.09), rng.choice(leaf_shade), rng.choice(leaf_light))
        if shoot % 3 != 0:
            for bloom in range(2):
                drift = heading(angle + 1.3*bloom)
                center = crown + drift*(.08 + .07*bloom)
                petals = ['c77d82', 'db9e9e', 'e8b3ac'] if shoot%4 else ['c4b992','e0d5b5','eee1c4']
                scale = rng.uniform(.072, .098)
                for k in range(5):
                    along = heading(k*tau/5 + angle + rng.uniform(-.08,.08))
                    across = UP.cross(along)
                    # Each petal curls out from the throat and overlaps its neighbor.
                    lift = .55 + .4*drift.dot(along)
                    fold = center + (along*.52 + UP*lift*.64)*scale
                    tip = center + (along + UP*lift)*scale
                    mesh.surface([center, fold-across*scale*.35, fold+UP*scale*.07,
                                  fold+across*scale*.35, tip-across*scale*.27, tip+across*scale*.27],
                                 [(0,1,2), (0,2,3), (1,4,2), (2,4,5), (2,5,3)],
                                 [petals[0],petals[1],petals[0],petals[1],petals[2],petals[2]])
    return mesh


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    mat = bpy.data.materials.new('Woodland foliage • vertex paint')
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = .93
    tint = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    tint.layer_name = 'Plant tint'
    mat.node_tree.links.new(tint.outputs['Color'], bsdf.inputs['Base Color'])
    for index, (plant, filename) in enumerate([(build_sedge(), 'rough_sedge'), (build_fern(), 'woodland_fern'),
                                               (build_azalea(), 'flowering_azalea')]):
        obj = plant.object(mat)
        bpy.ops.object.select_all(action='DESELECT')
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.export_scene.gltf(filepath=str(MODELS / (filename+'.glb')), export_format='GLB',
                                  use_selection=True, export_materials='EXPORT', export_vertex_color='MATERIAL')
        # Keep the three editable specimens separated on opening the source.
        obj.location.x = (index-1)*2.8
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / 'woodland_understory.blend'), compress=True)

if __name__ == '__main__':
    main()
