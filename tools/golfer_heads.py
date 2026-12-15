"""Individual portrait sculpts, hair and the Magnolia Pines six-panel cap.

Head coordinates use millimetres around the existing rig's Head pivot. The
front of each skull has its own eye line, jaw, cheek, nose and mouth landmarks
in the same atlas used by the clubhouse, with extra loops across lids and lips.
"""
from dataclasses import dataclass
import math
import random

import bpy
from mathutils import Vector

from golfer_mesh import (ANGLES, ROOT, Geometry, blend, color, cos, exp, ivory, materials,
                         mm, shade, sin, smooth, spline)


@dataclass(frozen=True)
class Likeness:
    name: str
    pupils: tuple  # left x, right x, eye line
    nose: tuple    # tip x, y, projection
    mouth: tuple   # centre x, lip line, half-width
    chin: int
    cheek: int     # half-width in the source image
    width: int     # half-width in the sculpture
    length: int    # pupil to chin
    jaw: float
    cheekbone: float
    skin: str
    hair: str
    wave: float
    nape: int
    beard: int = 0


ROSTER = (
    Likeness("Ernie Eggs", (181, 272, 174), (232, 223, 31), (229, 257, 46), 327, 98,
             112, 139, .97, 8, "cd9175", "977454", .36, 28),
    Likeness("Thotty Scheffler", (634, 713, 158), (676, 206, 36), (673, 244, 43), 340, 99,
             109, 152, .92, 7, "c78767", "39281f", .69, 37, 1),
    Likeness("Rory Whacklroy", (1066, 1156, 175), (1116, 218, 29), (1115, 258, 41), 331, 92,
             102, 138, .84, 10, "d09475", "4a3024", .88, 38),
    Likeness("Ballin Morikowa", (1514, 1599, 170), (1559, 222, 24), (1559, 264, 46), 339, 99,
             103, 141, .85, 12, "cd9069", "261e1a", .19, 20),
    Likeness("Jon Rahmlette", (186, 271, 605), (230, 650, 31), (232, 688, 42), 790, 101,
             114, 154, .95, 9, "d0997b", "30231f", .15, 23, 2),
    Likeness("Bready Couples", (635, 715, 612), (679, 658, 32), (677, 702, 49), 773, 98,
             107, 142, .91, 10, "be7e5f", "b5aa99", .67, 54),
    Likeness("Justin Thyme", (1067, 1154, 612), (1115, 658, 29), (1115, 699, 42), 774, 96,
             101, 143, .86, 7, "ce9575", "815b40", .23, 22),
    Likeness("Bubba Waffles", (1513, 1599, 615), (1559, 663, 37), (1559, 701, 41), 778, 89,
             98, 151, .88, 7, "c98e72", "423027", 1, 87),
)


@dataclass(frozen=True)
class Fit:
    shoulders: float
    depth: float
    limbs: float
    cap: float
    rise: float
    chinos: str
    left_handed: bool = False


# Relative measurements on the shared skeleton, not player statistics.
FITTINGS = (
    Fit(1.10, 1.065, 1.05, 1.04,  .048, "3a4e60"),
    Fit(1.06, 1.01,  1.03, 1.02,  .050, "b3a48c"),
    Fit(1.00, 1.01,  1.04,  .98, -.018, "334860"),
    Fit( .96,  .97,   .95,  .99, -.024, "405852"),
    Fit(1.18, 1.13,  1.13, 1.05,  .017, "353849"),
    Fit(1.04, 1.05,  1.00, 1.01,  .019, "53594e"),
    Fit( .92,  .92,   .91,  .98, -.004, "a89f90"),
    Fit( .97,  .97,   .95,  .97,  .058, "414550", True),
)


def gaussian(d, width):
    return exp(-(d/width)**2)


def face(index, person, atlas):
    geo = Geometry("Face%d" % index)
    left, right, eye = person.pupils
    mid = (left+right)/2
    h, w, jaw = person.length, person.width, person.jaw
    sx = person.cheek/w
    sy = (person.chin-eye)/h
    nose_x, nose_y, nose_depth = person.nose
    nose_y = (eye-nose_y)/sy
    mouth_x, mouth_y, mouth_w = person.mouth
    mouth_y = (eye-mouth_y)/sy
    mouth_w /= sx
    eye_x = (right-left)*.5/sx
    skin = color(person.skin)
    beard = person.beard
    # y relative to the pupil line, temple radius, rear and frontal extent.
    # The mandibular angle closes separately from the point of the chin.
    sections = [
        (-h-3, 6, -76, -88), (-h, 28, -45, -105), (-h+8, 52, -10, -114),
        (-h+22, 82*jaw, 29, -115), (-h+42, 102*jaw, 47, -111),
        (mouth_y+1, w*.81+15*jaw, 62, -111), (-52, w*.965, 91, -111),
        (-27, w, 119, -110), (0, w*.975, 131, -108), (24, w*.978, 136, -112),
        (54, 103+.38*(w-104), 133, -111), (84, 103, 125, -102),
        (115, 91, 108, -84), (142, 66, 77, -49), (156, 24, 40, -14),
    ]

    def relief(x, y):
        ax = abs(x)
        # Lid folds inside the orbit, upper cheek pad, temples and brow.
        orbital = gaussian(ax-eye_x, 29)
        base = (8*gaussian(ax-42, 37)*gaussian(y-18, 12)
                - 9*orbital*gaussian(y, 12)
                + 5*gaussian(ax-eye_x, 15)*gaussian(y+1, 6)
                + person.cheekbone*gaussian(ax-61, 30)*gaussian(y+29, 23)
                - 3*gaussian(ax-83, 18)*gaussian(y+58, 20))
        # Glabella, descending bridge, tip and alae. The base curves back
        # sharply underneath the nostrils before meeting the philtrum.
        dy = y-nose_y
        bridge = gaussian(x, 13 + 3*gaussian(dy, 13))
        nose = (bridge*(9 + .39*nose_depth*gaussian(dy-13, 31))
                * smooth((dy+14)/14)*smooth((31-y)/25)
                + (nose_depth-18)*gaussian(x, 15)*gaussian(dy, 13)
                + 12*gaussian(ax-17, 8)*gaussian(dy+5, 9)
                - 2*gaussian(ax-13, 5)*gaussian(dy+10, 4))
        smile = y-mouth_y - 3*(ax/mouth_w)**2
        lips = (10*gaussian(x, 39)*gaussian(smile, 21)
                + gaussian(x, 30)*(4*gaussian(smile-5, 4)
                                    + 5*gaussian(smile+6, 5) - 2*gaussian(smile+16, 6))
                - 4*gaussian(ax-mouth_w, 8)*gaussian(smile, 9)
                - 2*gaussian(ax-27+dy*.53, 4)*gaussian(dy+18, 13))
        chin = (7+beard*2)*gaussian(x, 37)*gaussian(y+h-17, 17)
        return base+nose+lips+chin

    # Keep density near features. The cranium and the hidden crown use a
    # fraction of the loops needed at the bridge and nasolabial folds.
    levels = sorted(set([-h-3, -h] + list(range(-h+3, -104, 4))
                        + list(range(-104, 33, 4)) + [40, 50, 63, 78, 96, 116, 140, 156]))
    angles = [math.pi*.5*(.64*t+.36*t**3) for t in (j/30 for j in range(-30, 31))]
    angles.extend(math.pi*(.5+j/16) for j in range(1, 16))
    rows = []
    for y in levels:
        radius, rear, front = spline(sections, y)
        line = []
        for j, a in enumerate(angles):
            c, s = cos(a), sin(a)
            x = radius*s
            if c > 0:
                # Flatten the frontal arc slightly across the cheekbones.
                z = (front+rear)/2 - (rear-front)*.5*c*(1+.21*s*s)
                z -= relief(x, y)*smooth(c/.65)
            else:
                z = (front+rear)/2 - (rear-front)*.5*c
            # Let the jaw turn up behind the ears, without raising the chin.
            lift = 11*s*s*gaussian(y+100, 37)
            p = mm((x, y+5+lift, z))
            # Curve the projection around the cheek, then feather the
            # pigment into the ear, beard and neck. This also keeps the
            # normals continuous at both temples.
            shift = ((nose_x-mid)*gaussian(y-nose_y, 24)
                     + (mouth_x-mid)*smooth((-y-28)/48))
            jaw_t = smooth((-y-49)/(h-49))
            px = mid+shift*(1-.8*s**4) + x*sx*(1-.035*s**6-.15*jaw_t*s*s)
            py = eye - sy*(y+lift) - 14*jaw_t*s*s
            py = max(eye-62+36*abs(s)**4, min(person.chin-4, py))
            coverage = smooth((c-.13)/.59)*smooth((y+h+2)/18)*smooth((72-y)/22)
            tone = skin
            if beard:
                edge = -38 + 18*abs(s) + 8*sin(a*14+y*.17)
                factor = smooth((edge-y)/(28 if beard == 1 else 19))*smooth((c+.36)/.30)
                stubble = .84+.14*sin(39*a+y*.16)+.15*cos(57*a-y*.35)
                tone = blend(skin, shade(color(person.hair), stubble), factor)
            tone = shade(tone, .89-.20*smooth((-y-47)/85)-.19*smooth((y-17)/40))
            vid = geo.vert(p, tone, None)
            geo.colors[vid] = (*tone, coverage)
            geo.uvs[vid] = (px/atlas.size[0], 1-py/atlas.size[1])
            line.append(vid)
        rows.append(line)
    geo.surface(rows, "Complexion")
    ear_start = len(geo.verts)
    for side in (-1, 1):
        ear(geo, person, side)
    for vid in range(ear_start, len(geo.verts)):
        geo.colors[vid] = (*geo.colors[vid][:3], 0.0)
    hair_start = len(geo.verts)
    hair(geo, person, index)
    # Tuck every lock inside the matching six-panel crown, including the
    # swept temples. The hat curves up towards the front of the head.
    for vid in range(hair_start,len(geo.verts)):
        x,bz,y = geo.verts[vid]
        distance = math.hypot(x/.111, (bz+.009)/.134)
        base = .026 + .04*max(0, (bz+.009)/.134)**2
        factor = smooth((y-base+.010)/.010)
        scale = 1-(1-min(1,.98/max(.01,distance)))*factor
        geo.verts[vid] = (x*scale, (bz+.009)*scale-.009, y)
    obj = geo.finish()
    obj["player"] = person.name
    obj["skin"] = person.skin
    for key, value in vars(FITTINGS[index]).items():
        obj[key] = value
    return obj


def ear(geo, person, side):
    """Sweep through lobe, concha and helix with a rolled outer edge."""
    base = person.width-6
    skin = color(person.skin)
    profile = [(-52, 5, 3, 5), (-49, 7, 7, 9), (-40, 9, 9, 13),
               (-27, 10, 11, 17), (-12, 12, 12, 20), (1, 13, 12, 21),
               (12, 11, 9, 18), (17, 8, 5, 12), (18, 8, 2, 6)]

    def curl(i, a, p):
        x, y, z = p
        hollow = max(0, sin(a)*side)**3*gaussian(y+.016, .023)
        return x-side*.006*hollow, y, z+.12*y

    def tone(i, a, p):
        f = max(0, sin(a)*side)**2*gaussian(i-4, 1.9)
        return blend(skin, color("8d463b"), .13+.67*f)

    geo.rings([(y*.001, (base+dx)*side*.001, .001, rx*.001, rz*.001)
               for y, dx, rx, rz in profile], "Complexion", skin, None, 16, curl, tone)
    for points in [[(14,-43,3),(17,-35,10),(20,-22,16),(22,-7,19),(22,5,17),
                    (19,13,9),(17,14,-2),(15,10,-12),(14,1,-14),(13,-6,-9)],
                   [(15,-29,-6),(16,-20,6),(17,-10,9),(18,0,6),(17,4,-3)]]:
        path = [mm(((base+x)*side, y, z+.14*y)) for x, y, z in points]
        geo.tube(path, [.001+.0025*sin(math.pi*i/(len(path)-1)) for i in range(len(path))],
                 "Complexion", shade(skin, .94), sides=7)


def hair(geo, person, index):
    """Draw locks over a fitted scalp with UVs following the comb direction."""
    rng = random.Random(719 + index)
    wave, length = person.wave, person.nape
    base = color(person.hair)
    # Distinct haircuts, from a close fade up to Bubba's longer turned ends.
    curls = (0.13, .66, .90, .05, .12, .55, .15, .80)[index]
    plume = (5, 10, 14, 2, 4, 21, 4, 26)[index]
    start = (.96, .95, .98, 1.02, .97, .94, .99, .92)[index]

    def root(a, t, layer=0, loop=0):
        b = min(a, ANGLES-a)
        # Keep a continuous sideburn seated on the temple. Only allow the
        # fuller curls to lift away from the skull above and behind the ear.
        temple = smooth((b-start)/.40)
        behind = smooth((b-1.35)/.58)
        volume = .16+.37*temple+.47*behind
        # Tuck the locks up over the ear, wrap the nape under the occiput.
        y0 = spline([(start,-4), (1.14,-20), (1.28,-15), (1.4,13), (1.57,18), (1.74,12),
                     (1.94,-22-length*.33), (2.36,-41-length*.63),
                     (2.78,-43-length*.72), (math.pi,-43-length*.79)], b)[0]
        y0 += (1.0+wave*4)*(sin(16*a)+.56*cos(29*a))*(.52+.48*behind)
        y = 49+(y0-49)*t
        lower = smooth((28-y)/37)
        crest = smooth((27-y)/19)
        left = -1 if a > math.pi else 1
        # Larger waves kick out over the sides and turn back on themselves.
        bounce = sin(7*t + a*5)
        wavelet = sin(a*19 + 3.8*t + .85*sin(9*t+a*4))
        flare = plume * crest * (.76 + .4*bounce)
        twist = (wave*wavelet*.049 + .12*t)*lower*left
        a += (twist + loop) * (.26+.74*behind)
        hairline = 1.0 - smooth((y-27)/19)
        roll = smooth((t-.79)/.29)*smooth((b-1.56)/.71)
        r = (3 + (plume*.5 + wavelet*(1.2+wave*2.8) + layer + flare*.43)*volume)*hairline
        r -= 13*(1-hairline) + 14*roll
        r -= (1-behind)*(6*(1-temple)+7*smooth((t-.84)/.20))
        rx = person.width + r - .025*max(0, -y) - 4*smooth((y-7)/24)
        rz = 128 + r - 22*smooth((-y-8)/48) - 16*roll
        return Vector(mm((rx*sin(a), y, 7-rz*cos(a))))

    def vertex(p, u, t, value):
        vid = geo.vert(p, shade(base, value), None)
        geo.uvs[vid] = (u, t)
        return vid

    rows = []
    # Main scalp. Compress at the crown rather than exposing skin between
    # the crown edge and the parting; curl the bottom edge into the neck.
    for i in range(14):
        t = i/13
        row = []
        for j in range(85):
            a = start+(ANGLES-2*start)*j/84
            shadow = .84-.29*abs(t-.64) + .105*sin(a*24+5*t)+.08*cos(39*a-6*t)
            p = root(a, t)
            if j in (0, 84):
                p.x *= .87
            row.append(vertex(p, a*19, t, shadow))
        rows.append(row)
    geo.surface(rows[::-1], "Hair", wrap=False)
    bottom = []
    for j, vid in enumerate(rows[-1]):
        x, bz, y = geo.verts[vid]
        bottom.append(vertex((x*.62, y+.015, -bz*.59), j, 1, .45))
    geo.surface([bottom, rows[-1]], "Hair", wrap=False)

    # Shade the small opening above the adjustable back strap.
    geo.oval((0,.040,.136),(.044,.023,.010),"Hair",shade(base,.66),seg=16,count=6)

    # Each lock is a curved ribbon with its edges buried in the surrounding
    # volume. The same coordinates drive highlights and finer strands.
    def lock(points, normals, widths, tint, phase):
        rows = []
        for k, (p, normal, width) in enumerate(zip(points, normals, widths)):
            tangent = points[min(len(points)-1,k+1)] - points[max(0,k-1)]
            axis = tangent.cross(normal).normalized()
            row = []
            for u in (-1, -.28, .35, 1):
                q = p + width*(axis*u + normal*(.35-1.23*u*u))
                row.append(vertex(q, phase+u*1.55, k/7, tint*(.94-.27*u*u+.1*u)))
            rows.append(row)
        geo.surface(rows[::-1], "Hair", wrap=False)

    count = int(55+wave*32)
    for j in range(count):
        a = start+.04+(ANGLES-2*start-.08)*(j+rng.random())/count
        side = 1 if a < math.pi else -1
        phase = rng.random()*ANGLES
        root_t = rng.uniform(.16, .49)
        end_t = rng.uniform(.83,1.04)
        sideburn = smooth((min(a,ANGLES-a)-1.08)/.74)
        width = (rng.uniform(.0036,.0078)+.0017*curls)*(.66+.34*sideburn)
        height = rng.uniform(1.0,3.2) + plume*.18
        points, normals, widths = [], [], []
        for k in range(8):
            f = k/7
            t = root_t + (end_t-root_t)*f
            loop = sin(6*f+phase)*.082*curls + side*.066*f
            p = root(a, t, height, loop)
            turn = sin(phase+5*f)
            p.y += .005*curls*f*turn*(.32+.68*sideburn)
            if p.y > .021:
                p.x *= .965
                p.z *= .965
            points.append(p)
            normals.append(Vector((sin(a+loop), 0, -cos(a+loop))))
            widths.append(width*(.045+.95*sin(f*math.pi)**.72))
        lock(points, normals, widths, rng.uniform(.82,1.29), phase)

    # Swept temples and wisps by the ear, visible from the down-line camera.
    for side in (-1, 1):
        for i in range(int(plume*.40)):
            d = rng.uniform(0,1)
            a = 1.26+.54*d
            origin = Vector((side*(person.width-7)*sin(a), 31, 7-121*cos(a)))
            normal = Vector((side*.92, 0, -cos(a))).normalized()
            volume = rng.uniform(.39,.80)*plume
            points, widths = [], []
            for k in range(8):
                t = k/7
                p = origin.copy()
                p.x += side*(6*t + (7+volume*.65)*sin(t*2.50))
                p.y -= (23+22*d)*t + (volume*.22)*sin(3.45*t)
                p.z += t*(volume*1.52+16)
                points.append(p*.001)
                widths.append(.005*(.02+sin(t*math.pi)**.68))
            lock(points, [normal]*8, widths, rng.uniform(.9,1.43), d*31)


def build_heads():
    atlas = bpy.data.images.load(str(ROOT/"game/assets/portraits/tour-roster.png"))
    assert tuple(atlas.size) == (1774, 887), "Re-register face landmarks if replacing the atlas"
    atlas.pack()
    tree = materials["Complexion"].node_tree
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = atlas
    tex.location = (-520, 270)
    vc = next(n for n in tree.nodes if n.type == "VERTEX_COLOR")
    vc.location = (-530, -20)
    mix = tree.nodes.new("ShaderNodeMixRGB")
    mix.location = (-250, 180)
    tree.links.new(vc.outputs["Alpha"], mix.inputs[0])
    tree.links.new(vc.outputs["Color"], mix.inputs[1])
    tree.links.new(tex.outputs["Color"], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.get("Principled BSDF").inputs["Base Color"])
    for index, person in enumerate(ROSTER):
        face(index, person, atlas)
    build_cap()
    return atlas


def build_cap():
    cap = Geometry("TourCap")
    green = color("1c463e")
    gold = color("d3a34f")
    seam = color("c3bca9")
    cloth = "Haberdashery"
    # Lower crown at the ears, with the front two panels held upright.
    levels = [(0,117,140), (.025,118,142), (.08,118,142), (.22,117,141),
              (.42,114,137), (.58,106,126), (.71,94,111), (.82,78,92),
              (.90,60,72), (.965,37,43), (.993,18,22), (1,4,5)]

    def panel(a, t, rx, rz, out=0):
        f = cos(a)
        opening = smooth((-f-.94)/.06)
        base = 26+42*max(0, f)**2 + 29*math.sqrt(opening)
        y = base+(176-base)*t
        dent = 1.2*abs(cos(3*a))**20 * sin(math.pi*t)
        return mm(((rx-dent+out)*sin(a), y, 9+6*t-(rz-dent+out)*cos(a)))

    rows = []
    for i, (t, rx, rz) in enumerate(levels):
        row = []
        for j in range(96):
            a = ANGLES*j/96
            tone = .83-.11*abs(cos(3*a))**20-.14*(i == 0)-.022*sin(13*a+t*2)
            row.append(cap.vert(panel(a, t, rx, rz), shade(ivory, tone), None))
        rows.append(row)
    cap.surface(rows, cloth, cap=False)
    cap.face(tuple(reversed(rows[-1])), cloth)
    for i in range(6):
        a = i*ANGLES/6
        line = [panel(a, t, rx, rz, .15) for t, rx, rz in levels]
        cap.tube(line, [.0007]*len(line), cloth, seam, sides=5)
        # Embroidered ventilation eyelets follow the slope of each panel.
        a += ANGLES/12
        p = Vector(panel(a, *levels[6], .35))
        u = Vector((cos(a), 0, sin(a)))
        v = Vector(panel(a, *levels[7]))-Vector(panel(a, *levels[5]))
        v.normalize()
        circle = [p+.0041*(u*sin(k*ANGLES/12)+v*cos(k*ANGLES/12)) for k in range(13)]
        cap.tube(circle, [.0014]*13, cloth, shade(ivory, .86), sides=5)
        cap.oval(p, (.0032, .0032, .0032), cloth, color("70624d"), seg=8, count=4)
    cap.oval((0,.177,.015),(.010,.005,.010),cloth,shade(ivory,.89))

    def brim(u, t, lift=0):
        x = 115*sin(u*math.pi*.5)
        arc = max(0, cos(u*math.pi*.5))
        inner = -14-114*arc
        outer = -61-160*arc**.70
        y = 32+40*arc**2 - t*(15+6*arc)+2*sin(math.pi*t)
        return mm((x, y+lift, inner+(outer-inner)*t))

    # Roll the binding around the peak. The dark underside reduces glare.
    for lift, tint in [(-3, green), (2, shade(ivory,.84))]:
        rows = []
        for k in range(7):
            line = [cap.vert(brim(j/24, k/6, lift), tint, None) for j in range(-24, 25)]
            rows.append(line if lift < 0 else line[::-1])
        cap.surface(rows, cloth, wrap=False)
    for t, h, r, tint in [(1,0,.003,ivory), (.935,2,.0006,seam), (.88,2,.0005,seam)]:
        path = [brim(j/24, t, h) for j in range(-24,25)]
        cap.tube(path, [r]*len(path), cloth, tint, sides=6)
    for s in (-1, 1):
        cap.tube([brim(s, t, 0) for t in (0,.5,1)], [.003]*3, cloth, ivory)
    # Rising sun over two sweeping fairways. Stitch the mark onto the curved
    # front panels so it reads at playing distance without a flat decal.
    def badge(x, y):
        t = (y-68)/108
        rw, rd = spline(levels, t)
        return mm((x, y, 9+6*t-rd*math.sqrt(1-(x/rw)**2)-2.8))
    path = [badge(13*cos(a*math.pi/16), 103+13*sin(a*math.pi/16)) for a in range(17)]
    cap.tube(path, [.0023]*len(path), cloth, gold, sides=7)
    for i in range(5):
        a = (i+1)*math.pi/6
        cap.tube([badge(d*cos(a), 103+d*sin(a)) for d in (18,23)], [.0018,.0012], cloth, gold)
    for line in [[(-25,99),(-15,102),(-6,102),(9,97),(20,96),(25,98)],
                 [(-18,93),(-10,96),(-4,96),(7,92),(13,92),(18,93)]]:
        cap.tube([badge(*p) for p in line], [.0006,.002,.0026,.0026,.0019,.0005], cloth, green)
    # Adjustable back strap, rolled facing and brass slide.
    path = [panel(ANGLES*j/96, *levels[0]) for j in range(97)]
    cap.tube(path, [.0014]*97, cloth, shade(ivory,.87), sides=6)
    for low, high, col in [(26,42,ivory),(28,29,seam),(39,40,seam)]:
        strap = []
        for y in (low,high):
            row = []
            for i in range(21):
                x = (i-10)*5.3
                z = 151 - .005*x*x + (1 if low != 26 else 0)
                row.append(cap.vert(mm((x,y,z)), col, None))
            strap.append(row[::-1])
        cap.surface(strap, cloth, wrap=False)
    clasp = [mm((x,y,152-.005*x*x)) for x,y in
             [(17,25),(31,25),(31,43),(17,43),(17,25)]]
    cap.tube(clasp, [.0019]*5, "Hardware", gold)
    cap.finish()
