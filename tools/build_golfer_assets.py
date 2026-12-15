"""Build the game asset in Blender. Add -- --fittings FILE to stage the editable master."""
import argparse
import math
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from golfer_mesh import (ANGLES, ROOT, Geometry, blender, bones, color, cos, detail_texture, exp, group, ivory,
                         joint, leather, make_materials, shade, sin, smooth,
                         trousers, white)
from golfer_heads import build_heads
from golfer_clubs import build_clubs
from golfer_kit import arm_and_hand, collar, shoe as make_shoe
from export_golfer_assets import export_golfer

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
make_materials()

# A tile of alternating piqué loops is packed with the master. Godot's mip chain
# filters the small stitches out as the tee camera pulls away.
def make_pique():
    import numpy as np
    tile=128
    yy,xx=np.mgrid[0:tile,0:tile]
    u=(xx+.5)/tile
    v=(yy+.5)/tile
    loops=.5+.5*np.cos(2*math.pi*(u*22+np.cos(v*math.pi*44)*.19))
    weft=.5+.5*np.cos(2*math.pi*(v*22+(np.floor(u*22)%2)*.5))
    knit=.98-.073*(loops**3*weft**2)-.013*np.cos(2*math.pi*(v*22+u))
    # Fine heather and two small horizontal pick lines in a repeating knit.
    knit-=.075*np.exp(-((v-.23)/.018)**2)+.048*np.exp(-((v-.29)/.013)**2)
    rng=np.random.default_rng(29)
    knit=(knit+rng.normal(0,.011,(tile,tile))).clip(.62,1)
    rgba=np.ones((tile,tile,4),dtype=np.float32)
    rgba[:,:,:3]=knit[...,None]
    detail_texture("Polo", "Tour pique", rgba)


def make_skin():
    """Subtle sun mottling, follicles and skin grain under the shirt and glove."""
    import numpy as np
    size = 160
    rng = np.random.default_rng(34)
    # Wrapped neighbours keep the result continuous across tile boundaries.
    noise = rng.normal(0, 1, (size, size))
    mottling = noise
    for step in (1, 2, 4):
        mottling = sum(np.roll(mottling, (dx*step,dy*step), (0,1))
                       for dx in (-1,0,1) for dy in (-1,0,1))/9
    mottling /= mottling.std()
    spots = np.maximum(0, np.roll(noise, 23, axis=1)-1.85)
    grade = .982 + .007*mottling + .014*noise - .050*spots
    rgba = np.ones((size,size,4), dtype=np.float32)
    rgba[:,:,0] = grade - .005
    rgba[:,:,1] = grade + .002*mottling
    rgba[:,:,2] = grade + .004*mottling + .005
    detail_texture("Skin", "Sun and skin grain", rgba.clip(.73,1))


make_pique()
make_skin()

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
shirt_profile = [
    (1.234,.193,.116,.012),(1.245,.205,.126,.011),(1.261,.211,.132,.007),
    (1.272,.229,.146,.003),(1.288,.228,.146,0),(1.303,.220,.138,-.005),
    (1.319,.225,.143,-.011),(1.343,.227,.144,-.018),(1.375,.221,.141,-.024),
    (1.406,.225,.147,-.031),(1.453,.235,.153,-.040),(1.497,.243,.161,-.047),
    (1.540,.251,.166,-.055),(1.620,.270,.175,-.063),(1.674,.287,.160,-.063),
    (1.716,.289,.143,-.061),(1.747,.249,.129,-.061),(1.780,.165,.107,-.079),
    (1.793,.101,.087,-.088)]


def folds(i, a):
    waist = exp(-((i-5)/4.0)**2)
    side = sin(a)**2
    crease = .005*cos(8*a+i*.52)+.003*cos(15*a-i*.44)
    return (crease*(.28+.72*waist) + .006*sin(4*a+i*.91)*waist
            + side*.004*sin(9*a+i*.76)*exp(-((i-10)/4)**2))


def shirt_shape(i, a, p):
    fold = folds(i,a)
    lift = .008*cos(3*a+i*.37)*sin(math.pi*i/18) + .005*sin(2*a+i*.53)
    return (p[0]+sin(a)*fold, p[1]+lift, p[2]-cos(a)*fold)


def cloth_light(i, a, p):
    shade_at_waist = (.60,.69,.78,.91,.94,.73,.85,.95)
    v = shade_at_waist[i] if i < 8 else .93
    yoke = .08*exp(-((i-14)/2)**2)*sin(a)**2
    return shade(white, v + 9*folds(i,a)-yoke-.025*(1-cos(a)))


def ease_armhole(sleeve, upper):
    # Distribute the four corners of the cut-out into the shoulder. Relax
    # the bone weights with the cloth so the seam stays soft in the swing.
    influence = {v: amount for ring,amount in zip(sleeve,[.64,.60,.51,.40,.27,.14])
                 for v in ring}
    adjacency = {v: set() for v in influence}
    for face in body.faces:
        for j,v in enumerate(face):
            if v in adjacency:
                adjacency[v].update((face[j-1],face[(j+1)%len(face)]))
    for _ in range(6):
        offsets, weights = {}, {}
        for v, neighbours in adjacency.items():
            t = influence[v]
            offsets[v] = tuple((1-t)*body.verts[v][k] + t*sum(body.verts[n][k] for n in neighbours)/len(neighbours)
                               for k in range(3))
            average = sum(body.groups[n].get(upper,0) for n in neighbours) / len(neighbours)
            weights[v] = (1-t)*body.groups[v].get(upper,0) + t*average
        for v in adjacency:
            body.verts[v] = offsets[v]
            body.groups[v] = {"SwingTorso":1-weights[v],upper:weights[v]}


# Cut actual armholes out of the torso topology, then continue those same vertices to
# each sleeve opening. The shoulder seam travels with both bones under a full swing.
rows=[]
seg=48
for i,(y,rx,rz,z) in enumerate(shirt_profile):
    row=[]
    for j in range(seg):
        a=ANGLES*j/seg
        if 12<i<17 and (7<j<17 or 31<j<41):
            row.append(None)
            continue
        p=shirt_shape(i,a,(rx*sin(a),y,z-rz*cos(a)))
        row.append(body.vert(p,cloth_light(i,a,p),shirt_weights(p)))
    rows.append(row)
for i in range(len(rows)-1):
    for j in range(seg):
        if 12<=i<17 and (7<=j<17 or 31<=j<41):
            continue
        k=(j+1)%seg
        body.face((rows[i][j],rows[i+1][j],rows[i+1][k],rows[i][k]),"Polo")
body.face(tuple(rows[0]),"Polo")
body.face(tuple(reversed(rows[-1])),"Polo")
for side,begin in ((1,7),(-1,31)):
    end=begin+10
    edge=[rows[12][j] for j in range(begin,end)]+[rows[i][end] for i in range(12,17)]
    edge += [rows[17][j] for j in range(end,begin,-1)]+[rows[i][begin] for i in range(17,12,-1)]
    sleeve=[edge]
    upper="Upper%d"%side
    for t in (.085,.18,.29,.40,.51,.62,.73,.83,.884,.90,.915,.935,.955,.98,1.0):
        line=[]
        for station, idx in enumerate(edge):
            x,bz,y=body.verts[idx]
            # Re-space the rectangular armhole evenly around the bicep.
            # Interpolate across the shoulder cap before turning down the
            # sleeve. A straight loft folds inside out near the clavicle.
            angle = math.pi - (station-5)*ANGLES/len(edge)
            vx, vz = cos(angle), side*sin(angle)
            s = 1-t
            fullness = .0025*sin(angle*5+t*5)**3
            if .884 < t <= .935:
                fullness += .002
            if t > .93:
                fullness += .002
            px = s**3*x + side*(3*s*s*t*(.275+.022*vx) + 3*s*t*t*(.28+.093*vx)
                               + t**3*(.28+.084*vx) + vx*fullness)
            py = s**3*y + 3*s*s*t*(1.647+.103*vx) + 3*s*t*t*(1.564+.050*vx) + t**3*1.467
            pz = -s**3*bz + 3*s*s*t*(-.061+.114*vz) + 3*s*t*t*(-.061+.096*vz)
            pz += t**3*(-.061+.087*vz) + vz*fullness
            weights=joint("SwingTorso",upper,min(1,t*1.2))
            tint=.93+.045*cos(angle*3+t*4)-(.30 if t>.883 else 0)
            line.append(body.vert((px,py,pz),shade(white,tint),weights))
        sleeve.append(line)
    body.surface(sleeve,"Polo",cap=False)
    ease_armhole(sleeve, upper)
    # Ribbed sleeve facing and a narrow contrast piped edge.
    for row,ink,size in [(sleeve[-2],ivory,.00175),(sleeve[-5],shade(white,.49),.0011)]:
        path=[]
        for idx in row+[row[0]]:
            x,bz,y = body.verts[idx]
            path.append((x,y,-bz))
        body.tube(path,[size]*len(path),"Haberdashery" if ink==ivory else "Polo",
                  ink,group(upper),sides=5)
    inside = []
    for idx in sleeve[-1]:
        x,bz,y = body.verts[idx]
        p = (side*.28+(x-side*.28)*.75,y+.006,-.06+(-bz+.06)*.76)
        inside.append(body.vert(p,shade(white,.39),group(upper)))
    body.surface([sleeve[-1],inside],"Polo",cap=False)

collar(body)
# A small embroidered magnolia on the left chest ties the touring kit to the course.
cx,cy,cz=-.124,1.627,-.222
for j in range(5):
    a=ANGLES*j/5
    body.oval((cx+.009*sin(a),cy+.007*cos(a),cz),(.0055,.006,.003),
              "Haberdashery",color("e5ddbd"),torso,10,4)
body.oval((cx,cy,cz-.003),(.004,.004,.002),"Haberdashery",color("c0954e"),torso,8,4)
# Trousers continue over the knees. Both joints blend over several rings.
pelvis = group("Pelvis")
body.rings([(1.008,0,.032,.146,.109),(1.044,0,.034,.200,.129),(1.112,0,.032,.236,.155),
            (1.171,0,.031,.237,.151),(1.228,0,.018,.217,.143),(1.253,0,.012,.210,.140)],
           "Tailoring",trousers,pelvis,36)
body.rings([(1.197,0,.018,.23,.149),(1.202,0,.017,.233,.152),
            (1.241,0,.012,.224,.150),(1.246,0,.012,.217,.147)],
           "Haberdashery",leather,pelvis)
for side in (-1,1):
    for a in (.49,1.36,2.55):
        rows = []
        for y,rx,rz,z in [(1.186,.235,.151,.020),(1.199,.237,.156,.017),
                          (1.232,.230,.156,.013),(1.250,.219,.15,.012)]:
            row = []
            for b in (-.058,0,.058):
                p = (side*rx*sin(a+b),y,z-rz*cos(a+b))
                row.append(body.vert(p,shade(trousers,.78 if b else 1.1),pelvis))
            rows.append(row if side == 1 else row[::-1])
        body.surface(rows,"Tailoring",False)
    pts=[(side*.135,1.191,-.105),(side*.174,1.157,-.084),(side*.209,1.107,-.051)]
    body.tube(pts,[.0035,.0045,.002],"Tailoring",shade(trousers,.45),pelvis)
    pocket = [(side*x,1.136,.032+.159*math.sqrt(1-(x/.238)**2)) for x in (.056,.115,.171)]
    body.tube(pocket,[.003,.0045,.003],"Tailoring",shade(trousers,.47),pelvis,sides=6)
    body.oval((side*.112,1.121,.173),(.006,.006,.003),"Haberdashery",leather,pelvis,10,5)
buckle = [(-.029,1.204,-.144),(-.034,1.208,-.144),(-.034,1.235,-.144),
          (-.029,1.240,-.144),(.029,1.240,-.144),(.034,1.235,-.144),
          (.034,1.208,-.144),(.029,1.204,-.144),(-.029,1.204,-.144)]
body.tube(buckle,[.0035]*len(buckle),"Hardware",color("d9bd83"),pelvis,sides=7)
body.tube([(-.035,1.222,-.146),(.012,1.222,-.146)],[.0026]*2,"Hardware",color("ccad71"),pelvis)
for i in range(3):
    body.oval((.055+i*.019,1.222,-.136+.006*i),(.0035,.0035,.002),
              "Haberdashery",shade(leather,.22),pelvis,8,4)

for side in (-1,1):
    sx=side*.158
    thigh,shin = ["%s%d"%(part,side) for part in ("Thigh","Shin")]

    def leg_weight(p):
        if p[1] > .99:
            return joint(thigh,"Pelvis",(p[1]-.99)/.215)
        return joint(shin,thigh,(p[1]-.555)/.17)

    legprof=[(.141,.078,.076),(.148,.080,.078),(.172,.082,.080),(.185,.078,.076),
             (.232,.073,.072),(.33,.074,.074),(.45,.088,.094),(.53,.092,.096),
             (.59,.083,.079),(.617,.088,.086),(.64,.091,.09),(.67,.093,.086),
             (.73,.096,.10),(.83,.104,.114),(.93,.118,.126),(1.025,.125,.143),
             (1.111,.125,.145),(1.15,.108,.132)]
    def trouser_shape(i,a,p):
        wrinkle=(cos(3*a+1.9*i)*.006+sin(7*a+i*.86)*.003) if i in (0,1,2,3,7,8,9,10,11) else .001*cos(4*a)
        return (p[0]+sin(a)*wrinkle,p[1]+.009*sin(a+.8*i),p[2]-cos(a)*wrinkle)
    body.rings([(y,sx*(1-.18*smooth((y-.9)/.24)),.035+.018*exp(-((y-.46)/.13)**2),rx,rz)
                for y,rx,rz in legprof],"Tailoring",trousers,leg_weight,28,trouser_shape,
               lambda i,a,p: shade(trousers,.90+.10*cos(3*a)+(.08*sin(4*a+i) if i in (1,2,8,9,10) else 0)))
    # Outside trouser seam follows the same rings and weights as the leg.
    seam=[]
    for i,(y,rx,rz) in enumerate(legprof[:-2]):
        sz=.035+.018*exp(-((y-.46)/.13)**2)
        seam.append(trouser_shape(i,side*math.pi*.5,(sx*(1-.18*smooth((y-.9)/.24))+side*rx,y,sz)))
    body.tube(seam,[.00165]*len(seam),"Tailoring",shade(trousers,.64),leg_weight,sides=5)
    make_shoe(body,side)
    arm_and_hand(body, side)
body.finish(armature)


build_heads()
build_clubs()

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--fittings", type=Path, help="Godot address poses from golfer_visual_qa.gd")
args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
bpy.ops.object.select_all(action="SELECT")
export_golfer()
bpy.ops.object.select_all(action="DESELECT")
if args.fittings:
    from golfer_studio import arrange
    arrange(args.fittings)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "game/assets/source_blender/golfer_tailoring.blend"),
                                compress=True)
