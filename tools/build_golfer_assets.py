"""Build the editable roster master and its shared, skinned Godot asset with Blender."""
import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
ANGLES = math.tau
sin, cos, exp = math.sin, math.cos, math.exp
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0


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


materials = {m.name: m for m in (material("Polo", .91), material("Skin", .65),
                                   material("Hair", .85), material("Haberdashery", .78),
                                   material("Hardware", .35, .58))}
white = (1, 1, 1)
trousers = color("425363")
leather = color("403328")
ivory = color("e2d8bf")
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

    def rings(self, profile, mat, col, weights=None, seg=32, shape=None, tint=None):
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
        self.surface(rows, mat)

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
            ref = Vector((0, 0, 1)) if abs(direction.z) < .88 else Vector((1, 0, 0))
            u = direction.cross(ref).normalized()
            v = direction.cross(u)
            row = []
            for j in range(sides):
                a = ANGLES*j/sides
                pt = Vector(p) + radii[i]*(u*cos(a) + aspect*v*sin(a))
                row.append(self.vert(pt, col, weights(pt) if callable(weights) else weights))
            rows.append(row)
        self.surface(rows[::-1], mat)

    def finish(self, rig=None):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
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
        if "Complexion" in used:
            uv = mesh.uv_layers.new(name="Face atlas")
            for loop in mesh.loops:
                x,_,y = self.verts[loop.vertex_index]
                uv.data[loop.index].uv = ((.5+x/.30)*.25,((y+.17)/.366)*.50)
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


# A tile of alternating piqué loops is packed with the master. Godot's mip chain
# filters the small stitches out as the tee camera pulls away.
def make_pique():
    import numpy as np
    tile=128
    yy,xx=np.mgrid[0:tile,0:tile]
    u=(xx+.5)/tile
    v=(yy+.5)/tile
    loops=.5+.5*np.cos(2*math.pi*(u*12+np.cos(v*math.pi*24)*.19))
    weft=.5+.5*np.cos(2*math.pi*(v*12+(np.floor(u*12)%2)*.5))
    knit=.98-.073*(loops**3*weft**2)-.013*np.cos(2*math.pi*(v*12+u))
    # Fine heather and two small horizontal pick lines in a repeating knit.
    knit-=.075*np.exp(-((v-.23)/.018)**2)+.048*np.exp(-((v-.29)/.013)**2)
    rng=np.random.default_rng(29)
    knit=(knit+rng.normal(0,.011,(tile,tile))).clip(.62,1)
    rgba=np.ones((tile,tile,4),dtype=np.float32)
    rgba[:,:,:3]=knit[...,None]
    im=bpy.data.images.new("Tour pique",width=tile,height=tile,alpha=False)
    im.pixels.foreach_set(rgba.reshape(-1));im.pack()
    m=materials["Polo"]; nodes=m.node_tree.nodes
    bsdf=nodes.get("Principled BSDF")
    vc=next(n for n in nodes if n.type=="VERTEX_COLOR")
    tex=nodes.new("ShaderNodeTexImage");tex.image=im
    mix=nodes.new("ShaderNodeMixRGB");mix.blend_type="MULTIPLY";mix.inputs[0].default_value=1.0
    m.node_tree.links.new(tex.outputs["Color"],mix.inputs[1])
    m.node_tree.links.new(vc.outputs["Color"],mix.inputs[2])
    m.node_tree.links.new(mix.outputs[0],bsdf.inputs["Base Color"])
make_pique()

arm_data = bpy.data.armatures.new("Golfer rig")
armature = bpy.data.objects.new("GolferRig", arm_data)
bpy.context.collection.objects.link(armature)
bpy.context.view_layer.objects.active = armature
armature.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, origin in bones.items():
    bone = arm_data.edit_bones.new(name)
    bone.head = blender(origin)
    bone.tail = blender((origin[0], origin[1]+.11, origin[2]))
bpy.ops.object.mode_set(mode="OBJECT")
armature.show_in_front = True

body = Geometry("PlayerKit")
torso = group("SwingTorso")


def shirt_weights(p):
    return joint("Pelvis", "SwingTorso", (p[1]-1.205)/.27)


# The drape expands over the shoulder blades; folds lose strength across the chest.
shirt_profile = [(1.218,.201,.129,-.002), (1.234,.221,.143,-.004), (1.248,.217,.14,-.007),
                 (1.271,.232,.151,-.009), (1.292,.226,.142,-.011), (1.339,.224,.145,-.018),
                 (1.39,.22,.143,-.026), (1.46,.235,.151,-.04), (1.54,.251,.166,-.055),
                 (1.62,.27,.175,-.063), (1.674,.287,.16,-.063), (1.716,.289,.143,-.061),
                 (1.747,.249,.129,-.061), (1.78,.165,.107,-.079), (1.793,.101,.087,-.088)]


def shirt_shape(i, a, p):
    fold = .007 * sin(5*a + i*.57) * (1 - i/18)**2 + .004*cos(9*a-i*.4)
    return (p[0]+sin(a)*fold, p[1]+.009*cos(3*a+i*.34)*(1-i/15), p[2]-cos(a)*fold)


def cloth_light(i, a, p):
    front = .5 + .5*cos(a)
    sculpt = .07*cos(a*5+i*.61)*(1-i/16)
    return shade(white, .76 + .13*front + sculpt + .03*sin(i*.7+2*a))


# Cut actual armholes out of the torso topology, then continue those same vertices to
# each sleeve opening. The shoulder seam travels with both bones under a full swing.
rows=[]
seg=48
for i,(y,rx,rz,z) in enumerate(shirt_profile):
    row=[]
    for j in range(seg):
        a=ANGLES*j/seg
        p=shirt_shape(i,a,(rx*sin(a),y,z-rz*cos(a)))
        row.append(body.vert(p,cloth_light(i,a,p),shirt_weights(p)))
    rows.append(row)
for i in range(len(rows)-1):
    for j in range(seg):
        if 8<=i<13 and (7<=j<17 or 31<=j<41):
            continue
        k=(j+1)%seg
        body.face((rows[i][j],rows[i+1][j],rows[i+1][k],rows[i][k]),"Polo")
body.face(tuple(rows[0]),"Polo")
body.face(tuple(reversed(rows[-1])),"Polo")
for side,begin in ((1,7),(-1,31)):
    end=begin+10
    edge=[rows[8][j] for j in range(begin,end)]+[rows[i][end] for i in range(8,13)]
    edge += [rows[13][j] for j in range(end,begin,-1)]+[rows[i][begin] for i in range(13,8,-1)]
    sleeve=[edge]
    upper="Upper%d"%side
    for t in (.20,.43,.66,.86,.93,.98,1.0):
        line=[]
        for idx in edge:
            x,bz,y=body.verts[idx]; z=-bz
            v=(y-1.66)/.115; depth=(z+.062)/.096
            angle=math.atan2(depth,v)
            vx,vz=cos(angle),sin(angle)
            lift=.052*sin(math.pi*t)*max(vx,0)
            fullness=.026*sin(math.pi*t)
            px=x*(1-t)+(side*.28+side*vx*.078)*t+side*vx*fullness
            py=y*(1-t)+1.475*t+lift
            pz=z*(1-t)+(-.061+vz*.084)*t+vz*fullness*.78
            if t>.93:
                px+=side*vx*.002
                pz+=vz*.002
            weights=joint("SwingTorso",upper,min(1,t*1.43))
            tint=.89+.035*cos(angle*3+t*4)-(.15 if t>.93 else 0)
            line.append(body.vert((px,py,pz),shade(white,tint),weights))
        sleeve.append(line)
    body.surface(sleeve,"Polo",cap=False)

# Folded collar stand, left and right leaf, the sewn placket, and shell buttons.
body.rings([(1.752,0,-.086,.122,.112),(1.778,0,-.09,.118,.11),(1.819,0,-.09,.094,.09)],
           "Polo", shade(white,.66), torso)
for side in (-1,1):
    coords=[(.012,1.785,-.19),(.073,1.816,-.157),(.129,1.78,-.128),
            (.120,1.748,-.176),(.073,1.696,-.223)]
    row = [body.vert((x*side,y,z-.008),shade(white,.69),torso) for x,y,z in coords]
    body.face(row if side==-1 else row[::-1], "Polo")
    pts=[(x*side,y,z-.009) for x,y,z in coords[2:]]
    body.tube(pts,[.002,.002,.001],"Polo",shade(white,.71),torso)
# A small embroidered magnolia on the left chest ties the touring kit to the course.
cx,cy,cz=-.124,1.627,-.222
for j in range(5):
    a=ANGLES*j/5
    body.oval((cx+.009*sin(a),cy+.007*cos(a),cz),(.0055,.006,.003),
              "Haberdashery",color("e5ddbd"),torso,10,4)
body.oval((cx,cy,cz-.003),(.004,.004,.002),"Haberdashery",color("c0954e"),torso,8,4)
placket=[(0,1.59,-.235),(0,1.666,-.233),(0,1.718,-.22),(0,1.785,-.199)]
body.surface([[body.vert((x+u,y,z),shade(white,.71 if u<0 else .87),torso) for u in (-.018,.018)]
              for x,y,z in placket],"Polo",False)
for y,z in [(1.612,-.239),(1.66,-.237),(1.708,-.225)]:
    body.oval((0,y,z),(.006,.006,.003),"Haberdashery",color("bcaa89"),torso,10,4)
# Neck flares at the clavicle and rises behind the jaw.
body.rings([(1.755,0,-.086,.113,.091),(1.795,0,-.095,.091,.08),
            (1.856,0,-.112,.078,.074),(1.925,0,-.138,.079,.079),
            (1.97,0,-.153,.094,.084)],"Skin",shade(white,.84),
           lambda p:joint("SwingTorso","Head",(p[1]-1.84)/.12))

# Trousers continue over the knees. Both joints blend over several rings.
pelvis = group("Pelvis")
body.rings([(1.008,0,.032,.146,.109),(1.044,0,.034,.200,.129),(1.112,0,.032,.236,.155),
            (1.171,0,.031,.237,.151),(1.228,0,.018,.217,.143),(1.253,0,.012,.210,.140)],
           "Haberdashery",trousers,pelvis,36)
body.rings([(1.211,0,.014,.218,.145),(1.216,0,.014,.221,.147),
            (1.251,0,.012,.216,.145),(1.254,0,.012,.21,.143)],
           "Haberdashery",leather,pelvis)
for side in (-1,1):
    for a in (.55,2.3):
        x,z=side*.216*sin(a),.013-.147*cos(a)
        body.tube([(x,1.204,z),(x*1.027,1.232,z*1.03),(x*.992,1.26,z)],
                  [.012,.012,.011],"Haberdashery",trousers,pelvis,6)
    pts=[(side*.129,1.193,-.106),(side*.180,1.156,-.083),(side*.214,1.104,-.059)]
    body.tube(pts,[.0035,.0045,.002],"Haberdashery",shade(trousers,.5),pelvis)
buckle=[(-.032,1.216,-.14),(-.032,1.246,-.14),(.032,1.246,-.14),(.032,1.216,-.14),(-.032,1.216,-.14)]
body.tube(buckle,[.004]*5,"Hardware",color("c7bba0"),pelvis)

for side in (-1,1):
    sx,ax=side*.158,side*.28
    thigh,shin,shoe = ["%s%d"%(part,side) for part in ("Thigh","Shin","Shoe")]
    upper,fore,hand = ["%s%d"%(part,side) for part in ("Upper","Fore","Hand")]

    def leg_weight(p):
        if p[1] > .99:
            return joint(thigh,"Pelvis",(p[1]-.99)/.215)
        return joint(shin,thigh,(p[1]-.555)/.17)

    legprof=[(.126,.076,.071),(.144,.079,.076),(.159,.083,.078),(.180,.079,.072),
             (.232,.073,.072),(.33,.074,.074),(.45,.088,.094),(.53,.092,.096),
             (.59,.083,.079),(.617,.088,.086),(.64,.091,.09),(.67,.093,.086),
             (.73,.096,.10),(.83,.104,.114),(.93,.118,.126),(1.025,.125,.143),
             (1.111,.125,.145),(1.15,.108,.132)]
    def trouser_shape(i,a,p):
        wrinkle=(cos(3*a+1.9*i)*.006+sin(7*a+i*.86)*.003) if i in (0,1,2,3,7,8,9,10,11) else .001*cos(4*a)
        return (p[0]+sin(a)*wrinkle,p[1]+.009*sin(a+.8*i),p[2]-cos(a)*wrinkle)
    body.rings([(y,sx*(1-.18*smooth((y-.9)/.24)),.035+.018*exp(-((y-.46)/.13)**2),rx,rz)
                for y,rx,rz in legprof],"Haberdashery",trousers,leg_weight,28,trouser_shape,
               lambda i,a,p: shade(trousers,.90+.10*cos(3*a)+(.08*sin(4*a+i) if i in (1,2,8,9,10) else 0)))
    # Heel counter, shaped forefoot, layered outsole, saddle and individually crossed laces.
    def shoe_shape(i,a,p):
        return (p[0]+side*.009*max(cos(a),0),p[1],p[2])
    sp=[(.001,.083,.173,-.071),(.011,.089,.179,-.072),(.023,.091,.178,-.073),
        (.031,.090,.178,-.073),(.046,.089,.175,-.073),(.069,.085,.159,-.068),
        (.091,.079,.131,-.042),(.113,.075,.102,-.012),(.142,.067,.074,.026),(.148,.060,.070,.027)]
    for a,b,col in ((0,2,sole),(2,4,color("bba98e")),(4,len(sp)-1,ivory)):
        body.rings([(y,sx,z,rx,rz) for y,rx,rz,z in sp[a:b+1]],"Haberdashery",col,group(shoe),32,shoe_shape)
    for step in range(4):
        y=.082+step*.009
        z=-.136+step*.022
        for sign in (-1,1):
            body.tube([(sx+sign*.039,y-.011,z),(sx+sign*.009,y+.006,z+.013),
                       (sx-sign*.036,y+.001,z+.020)],[.0028]*3,"Haberdashery",color("a59b83"),group(shoe),5)
    # One continuous arm from shoulder to wrist, sleeved to mid-bicep.
    def arm_weight(p):
        return joint(fore,upper,(p[1]-1.215)/.14)
    ap=[(.89,.043,.041),(.923,.044,.044),(.982,.047,.050),(1.056,.052,.060),
        (1.13,.062,.067),(1.20,.065,.066),(1.252,.055,.053),(1.29,.054,.055),
        (1.335,.060,.062),(1.41,.072,.074),(1.507,.076,.077)]
    body.rings([(y,ax,-.06+.011*exp(-((y-1.29)/.065)**2),rx,rz) for y,rx,rz in ap],
               "Skin",white,arm_weight,24,tint=lambda i,a,p: shade(white,.85+.12*cos(a)+.025*cos(a*3)))
    # Grip is around the shaft, with separate knuckles, fingers and glove closure.
    gloved = side == -1
    palmcol = ivory if gloved else white
    palmmat = "Haberdashery" if gloved else "Skin"
    w=group(hand)
    body.oval((ax,.884,-.060),(.047,.060,.044),palmmat,palmcol,w,20,10)
    for i in range(4):
        y=.909-i*.018
        body.tube([(ax+side*.026,y,-.081),(ax+side*.021,y-.003,-.107),
                   (ax-side*.001,y-.009,-.115),(ax-side*.021,y-.013,-.101)],
                  [.0105,.011,.010,.007],palmmat,shade(palmcol,.92+.018*i),w,8)
    body.tube([(ax-side*.024,.909,-.054),(ax-side*.044,.895,-.072),
               (ax-side*.033,.874,-.096)],[.020,.017,.011],palmmat,palmcol,w,9)
    if gloved:
        body.oval((ax,.915,-.052),(.045,.015,.044),"Haberdashery",color("b5ac98"),w)
        body.oval((ax-side*.038,.902,-.061),(.012,.021,.027),"Haberdashery",ivory,w)
body.finish(armature)

# Head meshes share a facial topology. Shaping the nose, orbital ridge, cheeks and muzzle
# into the same surface keeps their lighting continuous in profile and under the cap.
face_profile=[(-.161,.026,.053,-.050),(-.150,.056,.084,-.025),(-.125,.085,.106,-.014),
              (-.091,.11,.119,-.005),(-.047,.128,.127,0),(.003,.135,.133,0),
              (.052,.138,.137,.002),(.095,.139,.138,.009),(.133,.128,.128,.012),
              (.163,.100,.105,.012),(.183,.066,.075,.013),(.191,.016,.022,.013)]


def cross_section(y):
    for b,a in zip(face_profile[1:], face_profile):
        if y <= b[0]:
            t=max(0,(y-a[0])/(b[0]-a[0]))
            return blend(a[1:],b[1:],t)
    return face_profile[-1][1:]


def gaussian(x,y,cx,cy,wx,wy):
    return exp(-((x-cx)/wx)**2-((y-cy)/wy)**2)


def features(x,y):
    ax=abs(x)
    return (.024*gaussian(x,y,0,.018,.022,.059)
            +.042*gaussian(x,y,0,-.016,.025,.024)
            +.023*gaussian(ax,y,.019,-.030,.011,.012)
            +.018*gaussian(ax,y,.078,-.025,.041,.032)
            +.015*gaussian(ax,y,.052,.057,.037,.014)
            -.013*gaussian(ax,y,.052,.024,.029,.016)
            +.012*gaussian(x,y,0,-.067,.049,.025)
            +.018*gaussian(x,y,0,-.127,.043,.026))


def face_z(x,y):
    rx,rz,z=cross_section(y)
    c=math.sqrt(max(0,1-(x/rx)**2))
    return z-rz*c-features(x,y)*c**2

# The original roster paintings supply the faces' pigmentation, brows, eyes and beard
# growth. Register facial landmarks onto the actual three-dimensional head, soften the
# source lighting, and bake a single mipmapped atlas for all eight selectable golfers.
def bake_complexions():
    import numpy as np
    from mathutils.geometry import delaunay_2d_cdt
    # Coordinates in a shared close crop of each square portrait, left to right.
    # Eye centres / nose tip / mouth centre and half-width / chin / temples / jaw sides.
    landmarks = [
        ((89,87),(141,90),(107,125),(107,154,29),(103,212),(64,77),(176,82),(69,159),(159,161)),
        ((100,98),(165,96),(139,134),(137,156,38),(134,224),(56,75),(195,71),(63,164),(187,170)),
        ((106,120),(173,121),(147,156),(141,185,37),(143,243),(57,93),(203,93),(59,181),(194,188)),
        ((109,99),(179,104),(155,147),(141,171,39),(145,230),(65,72),(210,81),(66,163),(198,177)),
        ((120,84),(181,90),(155,125),(148,141,32),(144,213),(75,63),(205,78),(70,147),(198,165)),
        ((84,117),(149,106),(117,151),(122,177,39),(130,230),(61,92),(184,69),(60,174),(190,170)),
        ((107,123),(176,115),(153,161),(148,188,35),(150,239),(61,91),(203,83),(61,183),(195,178)),
        ((108,97),(169,95),(141,148),(135,168,31),(140,232),(74,76),(190,67),(75,172),(184,165)),
    ]
    skintones = ["d2a079","d9a17f","cf9b79","d5a075","c99674","d5ae8f","ddb092","cda078"]
    size = 256
    atlas = np.ones((size*2,size*4,4), dtype=np.float32)
    for idx, (le,re,n,m,ch,lt,rt,lj,rj) in enumerate(landmarks):
        src = bpy.data.images.load(str(ROOT/f"game/assets/portraits/golfer-{idx}.png"))
        sw,sh = src.size
        pixels = np.empty(sw*sh*4, dtype=np.float32)
        src.pixels.foreach_get(pixels)
        pixels = pixels.reshape(sh,sw,4)[::-1,:,:3]
        pixels = np.where(pixels<=.04045,pixels/12.92,((pixels+.055)/1.055)**2.4)
        def mix(p,q,t):
            return tuple(a+(b-a)*t for a,b in zip(p,q))
        # Canonical game-space (x,y) and source paint coordinates.
        pairs=[]
        def pt(x,y,s):
            pairs.append(((x,y),np.array(s[:2],dtype=float)))
        top=(.5*(le[0]+re[0]),min(le[1],re[1])-46)
        pt(-.135,.062,lt); pt(.135,.062,rt)
        pt(-.08,.114,mix(lt,top,.47)); pt(0,.124,top); pt(.08,.114,mix(rt,top,.47))
        pt(-.137,-.022,mix(lt,lj,.59)); pt(.137,-.022,mix(rt,rj,.59))
        pt(-.11,-.081,lj); pt(.11,-.081,rj)
        pt(-.07,-.128,mix(lj,ch,.53)); pt(.07,-.128,mix(rj,ch,.53))
        pt(0,-.161,ch)
        for side,eye in ((-1,le),(1,re)):
            ex,ey=eye
            half=(re[0]-le[0])*.22
            pt(.052*side,.022,(ex,ey))
            pt(.077*side,.021,(ex+side*half,ey+.5))
            pt(.026*side,.023,(ex-side*half,ey+.7))
            pt(.054*side,.05,(ex,ey-19))
            pt(.023*side,.046,(ex-side*half*.94,ey-15))
            pt(.086*side,.043,(ex+side*half*1.15,ey-14))
            pt(.052*side,.033,(ex,ey-5));pt(.052*side,.011,(ex,ey+4))
            pt(.066*side,-.015,(ex+side*6,ey+24))
        pt(0,.043,mix(le,re,.51)+np.array((0,-13)))
        pt(0,-.016,n);pt(-.024,-.031,(n[0]-13,n[1]+5));pt(.024,-.031,(n[0]+13,n[1]+5))
        pt(0,-.073,m);pt(-.045,-.069,(m[0]-m[2],m[1]-2));pt(.045,-.069,(m[0]+m[2],m[1]-2))
        pt(0,-.112,mix(m[:2],ch,.53))
        # Pad outside the jaw and forehead with nearby pigment, preserving the silhouette.
        for x,y,s in ((-.15,.196,lt),(.15,.196,rt),(-.15,-.17,lj),(.15,-.17,rj),
                      (0,.196,top),(0,-.17,ch),(-.15,-.025,mix(lt,lj,.6)),(.15,-.025,mix(rt,rj,.6))):
            pt(x,y,s)
        coords=[Vector((p[0]/.30+.5,(p[1]+.17)/.366)) for p,_ in pairs]
        _,_,triangles,_,_,_=delaunay_2d_cdt(coords,[],[],0,.000001)
        xy=np.asarray(coords)*size
        uv=np.asarray([s for p,s in pairs])
        uv[:,0]=(60+uv[:,0]*130/240)*sw/256
        uv[:,1]=(40+uv[:,1]*140/258)*sh/256
        tile=np.zeros((size,size,3),dtype=np.float32)
        for triangle in triangles:
            ids=list(triangle)
            if len(ids)!=3: continue
            v=xy[ids]
            x0,y0=np.maximum(np.floor(v.min(0)).astype(int),0)
            x1,y1=np.minimum(np.ceil(v.max(0)).astype(int),size-1)
            yy,xx=np.mgrid[y0:y1+1,x0:x1+1]
            matrix=np.column_stack((v[1]-v[0],v[2]-v[0]))
            if abs(np.linalg.det(matrix))<.0001: continue
            weights=(np.stack((xx+.5,yy+.5),-1)-v[0]) @ np.linalg.inv(matrix).T
            mask=(weights[...,0]>=-.0001)&(weights[...,1]>=-.0001)&(weights.sum(-1)<=1.0001)
            sample=uv[ids[0]]+weights @ (uv[ids[1:]]-uv[ids[0]])
            ix,iy=np.clip(sample,[0,0],[sw-2,sh-2]).astype(int).transpose(2,0,1)
            dx=(sample[...,0]-ix)[...,None];dy=(sample[...,1]-iy)[...,None]
            pix=((1-dx)*pixels[iy,ix]+dx*pixels[iy,ix+1])*(1-dy)+((1-dx)*pixels[iy+1,ix]+dx*pixels[iy+1,ix+1])*dy
            tile[y0:y1+1,x0:x1+1][mask]=pix[mask]
        # Normalise the portrait's warm studio key against cheek pigment. Blend towards
        # the matching neck colour along the temples and under the chin.
        base=np.asarray(color(skintones[idx]))
        cheek=(tile[125:134,61:72].mean((0,1))+tile[125:134,184:195].mean((0,1)))*.5
        tile=np.maximum(.0001,tile)*np.clip(base/np.maximum(.035,cheek),.59,1.62)
        xaxis,yaxis=np.meshgrid((np.arange(size)+.5)/size*2-1,(np.arange(size)+.5)/size)
        edge=np.clip((.96-abs(xaxis))/.23,0,1)*np.clip((.85-yaxis)/.1,0,1)
        edge*=np.clip(yaxis/.047,0,1)
        # Pull back painted highlights, keeping the structural contrast around the eyes.
        tile=base*(np.clip(tile/base,.009,2.7)**.82)
        tile=tile*edge[...,None]+base*(1-edge[...,None])
        atlas[(idx//4)*size:(idx//4+1)*size,(idx%4)*size:(idx%4+1)*size,:3]=np.clip(tile,0,1)
        bpy.data.images.remove(src)
    im=bpy.data.images.new("Roster complexions",width=size*4,height=size*2,alpha=False)
    rgb=atlas[:,:,:3]
    atlas[:,:,:3]=np.where(rgb<=.0031308,12.92*rgb,1.055*(rgb**(1/2.4))-.055)
    im.pixels.foreach_set(atlas.reshape(-1)); im.pack()
    mat=bpy.data.materials.new("Complexion")
    mat.use_nodes=True
    bsdf=mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value=.79
    tex=mat.node_tree.nodes.new("ShaderNodeTexImage"); tex.image=im
    mat.node_tree.links.new(tex.outputs["Color"],bsdf.inputs["Base Color"])
    materials[mat.name]=mat

bake_complexions()
head=Geometry("Face")
rows=[]
for i in range(58):
    y=-.161+.352*i/57
    rx,rz,z=cross_section(y)
    row=[]
    for j in range(96):
        a=ANGLES*j/96
        x=rx*sin(a)
        front=max(0,cos(a))**2
        depth=z-rz*cos(a)-features(x,y)*front
        warm=front*(.25*gaussian(abs(x),y,.081,-.026,.038,.026)+.18*gaussian(x,y,0,-.020,.027,.020))
        tone=blend(white,(.93,.61,.49),warm)
        brightness=.98-.14*smooth((-y-.092)/.065)
        row.append(head.vert((x,y,depth),shade(tone,brightness),None))
    rows.append(row)
for i in range(len(rows)-1):
    for j in range(96):
        k=(j+1)%96
        slot="Complexion" if cos(ANGLES*(j+.5)/96)>0 else "Skin"
        head.face((rows[i][j],rows[i+1][j],rows[i+1][k],rows[i][k]),slot)
for s in (-1,1):
    head.oval((s*.132,-.011,.006),(.025,.047,.026),"Skin",shade(white,.93),seg=22,count=12)
    head.oval((s*.151,-.008,.004),(.007,.026,.016),"Skin",(.71,.53,.49))
    pts=[(s*.154,-.028,.008),(s*.156,-.006,.015),(s*.153,.013,.008),(s*.149,.015,-.007)]
    head.tube(pts,[.002,.004,.004,.002],"Skin",shade(white,.90))
head.finish()

# Caps are curved at the temples; the underbrim, bound edge, stitching and rear strap
# have independent profiles so their shadows survive the fairly distant tee camera.
cap=Geometry("TourCap")
cap_levels=[(.073,.146,.151,.004),(.080,.149,.153,.004),(.097,.149,.153,.006),
            (.13,.145,.147,.012),(.160,.135,.137,.013),(.186,.111,.117,.015),
            (.205,.081,.086,.016),(.218,.044,.047,.016),(.222,.009,.010,.016)]
def cap_warp(i,a,p):
    seam=(.002*(cos(6*a)**18))*(i/8)
    return (p[0]-sin(a)*seam,p[1]-.010*(1-cos(a))*(1-i/8),p[2]+cos(a)*seam)
cap.rings([(y,0,z,rx,rz) for y,rx,rz,z in cap_levels],"Haberdashery",ivory,seg=72,shape=cap_warp,
          tint=lambda i,a,p: shade(ivory,.94+.05*cos(6*a)-(.20 if i==0 else 0)))
for j in range(6):
    a=(j+.5)*ANGLES/6
    pts=[cap_warp(i,a,(rx*sin(a),y,z-rz*cos(a))) for i,(y,rx,rz,z) in enumerate(cap_levels)]
    cap.tube(pts,[.0012]*len(pts),"Haberdashery",shade(ivory,.70),sides=5)
# Solid upturned bill whose trailing edge meets the forehead across its entire width.
def brim_point(u,t):
    x=.144*sin(u*math.pi*.5)
    arc=max(0,cos(u*math.pi*.5))
    inner=-.022-.117*arc
    outer=inner-(.004+.083*arc**.52)
    return (x,.088-.026*u*u+.004*sin(t*math.pi)+.002*t,inner+(outer-inner)*t)
for lift,col in ((-.004,color("968c76")),(.001,ivory)):
    rows=[]
    for j in range(5):
        line=[]
        for i in range(41):
            x,y,z=brim_point((i-20)/20,j/4)
            line.append(cap.vert((x,y+lift,z),col,None))
        rows.append(line if lift<0 else line[::-1])
    cap.surface(rows,"Haberdashery",False)
for t,w,coeff in ((1,.0023,.73),(.88,.0007,.67),(.78,.0007,.72)):
    pts=[brim_point((i-20)/20,t) for i in range(41)]
    cap.tube([(x,y+.0016,z) for x,y,z in pts],[w]*len(pts),"Haberdashery",shade(ivory,coeff),sides=5)
cap.oval((0,.224,.015),(.013,.006,.013),"Haberdashery",shade(ivory,.9))
cap.finish()


def make_hair(name,length):
    hair=Geometry(name)
    def position(a,t):
        front=(1+cos(a))*.5
        side=abs(sin(a))
        bottom=.091-.113*(1-front)-.077*side*(1-front*.7)-length*(1-front)**.58
        # Slight lift and a turn at the ends of the longer waves.
        y=.105+(bottom-.105)*t
        if front>.72:
            y=max(y,.087)
        curl=.075*sin(6*t+2*a)*smooth(t)*length/.15
        a+=curl
        wave=(.004+.010*length/.15)*sin(11*a-2.1*t+1.1*sin(t*4))*sin(math.pi*t*.87)
        flare=.026*(length/.15)*smooth((t-.57)/.43)*(1-front)
        rx=.132+.010*sin(t*math.pi)+wave+flare
        rz=.132+.014*sin(t*math.pi)+wave+flare
        crown=smooth((y-.058)/.035)
        rx-=.021*crown
        rz-=.024*crown
        return (rx*sin(a),y,.014-rz*cos(a)+.014*t*(1-front))
    rows=[]
    for k in range(21):
        t=k/20; row=[]
        for j in range(112):
            a=ANGLES*j/112; x,y,z=position(a,t)
            tint=.79+.19*sin(11*a-2.1*t+1.1*sin(t*4))+.14*sin(27*a-.8*t)+.09*cos(45*a+2*t)
            row.append(hair.vert((x,y,z),shade(white,tint),None))
        rows.append(row)
    hair.surface(rows[::-1],"Hair",cap=False)
    for j in range(36):
        a=ANGLES*(j+.4)/36
        if cos(a)>.28: continue
        pts=[]
        for k in range(12):
            t=.44+.62*k/11
            aa=a+.075*sin(t*7+a*3)+.033*t
            x,y,z=position(aa,t)
            pts.append((x+.002*sin(aa),y,z-.002*cos(aa)))
        hair.tube(pts,[.0008+.0045*(sin(math.pi*k/11)**.72) for k in range(12)],"Hair",
                  shade(white,.82+.23*(.5+.5*cos(j*4.66))),sides=6,aspect=.68)
    hair.finish()

make_hair("CroppedHair",.006)
make_hair("WavyHair",.081)
make_hair("ShoulderHair",.154)


# Equipment is built about the contact centre. The game's shaft still determines impact.
driver=Geometry("Driver")
driver.rings([(-.039,.016,0,.063,.077),(-.031,.020,-.004,.094,.094),
              (-.010,.022,-.008,.107,.104),(.018,.025,-.008,.109,.099),
              (.037,.027,-.004,.093,.085),(.050,.032,0,.057,.048)],
             "Hardware",color("334442"),seg=30)
driver.oval((-.073,.003,-.005),(.009,.032,.082),"Hardware",color("71838a"),seg=20)
for y in (-.012,-.003,.006,.015):
    driver.tube([(-.079,y,-.049),(-.082,y,-.005),(-.079,y,.048)],[.0014]*3,
                "Hardware",color("b8b7aa"),sides=5)
driver.finish()
for name,pts in (("Iron",[(-.029,-.029),(-.014,-.039),(.037,-.032),(.016,.045)]),
                 ("Putter",[(-.031,-.020),(.054,-.020),(.054,.015),(-.031,.015)])):
    tool=Geometry(name)
    endrows=[]
    for z,scale in ((-.099,.82),(-.09,1),(.066,1),(.084,.78)):
        endrows.append([tool.vert((x*scale,y*scale,z),color("9ea9ab") if name=="Iron" else color("536363"),None)
                        for x,y in pts])
    tool.surface(endrows,"Hardware")
    tool.tube([(.011,0,.065),(.018,.032,.052),(.013,.060,.040)],[.014,.010,.009],
              "Hardware",color("8c9e9d"))
    if name=="Putter":
        tool.tube([(-.018,.016,0),(.042,.016,0)],[.0022]*2,"Haberdashery",ivory)
    tool.finish()

bpy.ops.object.select_all(action="DESELECT")
armature.select_set(True)
bpy.context.view_layer.objects.active = armature
model = ROOT / "game/assets/models/tour_golfer.glb"
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "game/assets/source_blender/golfer_tailoring.blend"),compress=True)
bpy.ops.export_scene.gltf(filepath=str(model), export_format="GLB", export_yup=True,
                         export_animations=False, export_leaf_bone=False)
print("Exported", model, model.stat().st_size, "bytes")
