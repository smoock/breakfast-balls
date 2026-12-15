"""Fitted garments, shoes, glove and hands for the swing rig."""
import math

from golfer_mesh import (ANGLES, blend, color, cos, exp, group, ivory, joint, shade,
                         sin, smooth, sole, spline, white)

PINE = color("1c433b")
GOLD = color("cfaa65")
BINDING = color("baaf94")
CLOTH = "Haberdashery"


def arm_and_hand(body, side):
    upper, fore, hand = ["%s%d" % (part, side) for part in ("Upper","Fore","Hand")]
    ax = side*.28
    gloved = side == -1

    def arm_weight(p):
        if p[1] < .942:
            return joint(hand, fore, (p[1]-.899)/.043)
        return joint(fore, upper, (p[1]-1.214)/.155)

    # Pronated wrist, inner and outer forearm mass, elbow and distal biceps.
    # End just inside the heel of the hand, leaving clearance for the shaft.
    ap = [(894,10,12),(902,22,22),(910,26,25),(919,29,27),(931,31,29),(945,34,30),
          (963,35,32),(984,36,34),
          (1016,39,39),(1054,43,46),(1095,50,53),(1146,57,59),(1180,58,60),
          (1211,53,55),(1245,49,48),(1271,49,48),(1292,51,51),(1316,54,55),
          (1351,59,62),(1382,65,68),(1420,69,70),(1480,69,70),(1500,66,68)]

    def anatomy(i, a, p):
        x, y, z = p
        turn = sin(a)*side
        ulna = .007*exp(-((y-1.22)/.105)**2)
        triceps = .005*exp(-((y-1.36)/.09)**2)
        radius = .0035*exp(-((y-.954)/.022)**2)
        carpal = smooth((.940-y)/.041)
        tendon = .0018*cos(7*a+side*.41)*exp(-((y-.978)/.07)**2)
        return (x+side*(ulna*.64+triceps+.021*carpal)+sin(a)*(radius+tendon),
                y, z+ulna+triceps*turn+.004*carpal-cos(a)*tendon)

    def tint(i,a,p):
        occlusion = .24*smooth((p[1]-1.425)/.06) + .2*smooth((.98-p[1])/.06)
        return shade(white, .89+.068*sin(a)*side+.035*cos(a*3+i*.15)-occlusion)

    body.rings([(y*.001,ax,-.06+.009*exp(-((y-1290)/66)**2),rx*.001,rz*.001)
                for y,rx,rz in ap if not gloved or y>=945], "Skin", white, arm_weight, 28, anatomy, tint)
    if gloved:
        cuff = [(894,16,14),(903,25,24),(914,30,29),(926,34,32),
                (941,36,33),(946,37,34),(951,36,33),(956,38,34),
                (966,39,34),(975,39,35)]
        body.rings([(y*.001,ax,-.06,rx*.001,rz*.001) for y,rx,rz in cuff],
                   CLOTH, ivory, arm_weight, 28, anatomy,
                   lambda i,a,p: shade(ivory,.92+.06*cos(3*a)-.16*(i==6)))
        for y, c, d in [(.967, PINE,.004),(.973,BINDING,.002)]:
            body.rings([(y,ax,-.06,.040,.036),(y+d,ax,-.06,.040,.0365)],
                       CLOTH,c,group(fore),28,anatomy,cap=False)

    w = group(hand)
    mat = CLOTH if gloved else "Skin"
    col = ivory if gloved else white

    def point(x,y,z):
        return (ax+side*x*.001, .89+y*.001, -.06+z*.001)

    # The local Y axis of each palm runs up the handle, irrespective of
    # wrist roll. Sweep the metacarpals into the fleshy heel and the thumb.
    profile = [(-45,25,0,8,12),(-39,30,0,15,22),(-28,33,1,20,28),
               (-12,34,0,22,31),(9,33,0,22,30),(24,30,2,20,26),
               (34,27,3,19,21),(41,20,4,14,17),(46,17,5,8,10)]
    def knuckles(i,a,p):
        ridge = .0022*cos((p[1]-.883)*ANGLES/.019 + .55*cos(a))
        return p[0]+side*ridge*max(0,sin(a)*side)**2,p[1],p[2]
    body.rings([(.89+y*.001,ax+side*x*.001,-.06+z*.001,rx*.001,rz*.001)
                for y,x,z,rx,rz in profile], mat, col, w, 28, knuckles,
               tint=lambda i,a,p: shade(col,.85+.07*sin(a)*side-.12*cos(a)))
    body.oval(point(19,18,5),(.031,.033,.033),mat,shade(col,.93),w,20,10)
    body.oval(point(28,-4,-14),(.022,.036,.021),mat,shade(col,.94),w,18,9)
    for finger in range(4):
        y = 30-finger*19
        scale = (.85,.98,1.0,.94)[finger]
        # The phalanges close on the grip, with a subtle change of pitch
        # at each knuckle and a rounded, tapered pad at the end.
        path = [(42,y-1,9),(39,y,18),(35,y+1,23),(28,y+2,27),(24,y+2,28.5),
                (17,y+2,30),(10,y+2,31),(0,y+1,30),(-9,y,28),(-13,y-.5,26),
                (-19,y-2,22),(-23,y-3,17),(-26,y-4,11),(-27,y-5,6),
                (-27,y-6,1),(-26,y-6,-2),(-25,y-6,-4)]
        radii = [11,11.9,12.3,11.1,10.9,10.1,9.9,10.6,10.1,9.4,9.1,9.6,9,8.5,7.5,5.5,2.5]
        start = len(body.verts)
        body.tube([point(*v) for v in path], [r*scale*.001 for r in radii], mat,
                  shade(col,.90+.015*finger), w, sides=12)
        for j in range(start,len(body.verts)):
            segment = (j-start)//12
            yoff = abs(body.verts[j][2]-.89-y*.001)
            tone = 1-.18*smooth((yoff-.005)/.005)-.078*(segment in (4,9,12))
            body.colors[j] = (*shade(body.colors[j][:3],tone),1)
        # Dorsal stitch lines run down the outside of the gloved knuckles.
        if gloved:
            body.tube([point(48,y,-9),point(53,y,0),point(49,y,12),point(42,y,23)],
                      [.0008,.0011,.0011,.0006],mat,shade(ivory,.68),w,sides=5)
            for x,z in ((20,29.4),(14,30.5),(8,30.7)):
                body.oval(point(x,y+1,z+scale*9.7),(.0013,.0013,.0007),
                          CLOTH,shade(ivory,.32),w,6,3)
        else:
            body.oval(point(-26-7.3*scale,y-5,5),(.00185,.0057*scale,.0058),
                      mat,(1,.88,.85),w,12,6)
    thumb = [(34,11,-12),(30,5,-21),(24,-6,-27),(17,-19,-29),
             (11,-30,-29),(5,-42,-28),(1,-49,-26),(0,-53,-24)]
    body.tube([point(*v) for v in thumb], [.019,.0195,.017,.015,.014,.013,.010,.005],
              mat, shade(col,.96), w, sides=12)
    if not gloved:
        body.oval(point(6,-40,-40),(.0085,.010,.0025),mat,(1,.84,.82),w,16,8)
    else:
        body.oval(point(52,2,0),(.006,.026,.025),CLOTH,shade(ivory,.68),w,18,8)
        body.oval(point(55,2,0),(.005,.024,.023),CLOTH,ivory,w,18,8)
        body.oval(point(59,2,0),(.003,.012,.012),CLOTH,PINE,w,16,8)
        body.oval(point(61,2,0),(.002,.006,.006),CLOTH,GOLD,w,12,6)


def shoe(body, side):
    """Last-driven saddle shoe. Upper panels and laces use the same surface
    as the vamp, including when the shoe pivots around the trail toe."""
    shoe_weight = group("Shoe%d" % side)
    x0 = .158*side
    # Distance from instep, half-width, base, crown, lateral offset, mm.
    last = [(-248,5,50,55,12),(-244,26,46,64,12),(-231,49,41,73,12),
            (-212,63,39,80,11),(-183,75,37,87,9),(-154,79,36,95,6),
            (-130,80,36,102,4),(-105,77,36,115,1),(-80,70,37,130,0),
            (-55,65,39,146,-2),(-25,64,42,158,-3), (4,68,45,162,-2),
            (35,70,47,158,0),(62,65,47,146,0),(82,54,47,138,0),
            (98,37,47,130,0),(105,21,48,122,0),(108,5,49,113,0)]
    upper = color("e3e0d4")
    accent = color("b29568")
    leather = color("dfd8c6")

    def point(z, u, out=0, up=0):
        width, base, height, x = spline(last,z)
        theta = u*math.pi*.5
        y = base+(height-base+out)*max(0,cos(theta))**.72 + up
        return (x0+.001*(side*x+(width+out)*sin(theta)),y*.001,z*.001)

    # Stacked welt with upturn at the toe, a flared heel, and a fine gold rand.
    def rim(delta, fraction):
        row = []
        for flip in (1,-1):
            for z,width,base,_,x in last[::flip]:
                lift = max(0,(-z-210)*.52) + max(0,(z-87)*.18)
                y = lift+4+(base-lift-4)*fraction
                px = x0+.001*(side*x+flip*(width+delta))
                row.append((px, y*.001, z*.001))
        return row

    for t1,t2,d1,d2,col in [(0,.24,0,4,sole),(.24,.30,4,4,accent),(.30,.80,4,3,ivory),
                              (.80,.88,3,2,PINE),(.88,1.03,2,1,leather)]:
        rows = [[body.vert(p,col,shoe_weight) for p in rim(d,t)] for t,d in [(t1,d1),(t2,d2)]]
        body.surface(rows, CLOTH, cap=False)
        if t1 == 0:
            body.face(tuple(rows[0]),CLOTH)
    for z in (-194,-148,-96,10,55):
        width,base,_,dx = spline(last,z)
        for s in (-1,1):
            body.oval((x0+.001*(dx*side+s*width*.59),.004,z*.001),
                      (.015,.004,.017),CLOTH,PINE,shoe_weight,10,4)

    rows = []
    for z,_,_,_,_ in last:
        row = []
        for j in range(25):
            u = (j-12)/12
            tint = shade(upper, .97-.16*abs(u)**4-.21*smooth((z+68)/60))
            row.append(body.vert(point(z,u),tint,shoe_weight))
        rows.append(row)
    body.surface(rows, CLOTH, wrap=False)
    for ring in [rows[0],rows[-1][::-1]]:
        body.face(ring,CLOTH)

    def seam(points, radius, col):
        body.tube(points,[radius*.001]*len(points),CLOTH,col,shoe_weight,sides=5)

    # A stitched toe cap, saddle wing and heel counter. Retain contrast on
    # the outside of the shoe where the playing camera can read the shape.
    for z, ink, r in [(-186, BINDING,1.3),(-181,leather,.85)]:
        seam([point(z+45*(k/12)**2,k/12,1) for k in range(-12,13)],r,ink)
    for s in (-1,1):
        def wing(t,u):
            return -118+138*t+u*(69-46*t), s*(.24+.76*u)
        for start,end,tint,lift in [(0,1,leather,1.6),(.34,.56,PINE,2.7),(.58,.66,accent,2.7)]:
            rows = []
            for k in range(6):
                row = []
                for i in range(9):
                    z,u = wing(start+(end-start)*k/5,i/8)
                    row.append(body.vert(point(z,u,lift),tint,shoe_weight))
                rows.append(row if s>0 else row[::-1])
            body.surface(rows,CLOTH,wrap=False)
        for t in (0,1):
            seam([point(*wing(t,i/8),2.6) for i in range(9)],1.25,BINDING)
        seam([point(53+30*(i/10),s*(1-i/10),2.2) for i in range(11)],2.6,PINE)
        seam([point(z,s*.26,3.2) for z in range(-135,-26,9)],2.4,leather)

    # Lace holes inset into the quarters. A rising arch holds the middle
    # of each crossing over the curved leather instead of inside the shoe.
    for j in range(5):
        for s in (-1,1):
            z = -132+j*20
            body.oval(point(z,s*.30,2),(.006,.003,.006),CLOTH,BINDING,shoe_weight,10,5)
            path = [point(z+18*i/8,s*.30*(1-i/4),3+2*sin(i*math.pi/8)+(s+1)*1.1)
                    for i in range(9)]
            seam(path,3.3,ivory)
    # Tongue and sock close the top even at the illustrated high finish.
    body.oval((x0,.134,.006),(.062,.037,.070),CLOTH,leather,shoe_weight,20,8)
    body.oval((x0,.154,.034),(.062,.050,.063),CLOTH,color("d4cec1"),shoe_weight,20,8)


def collar(body):
    torso = group("SwingTorso")
    # A leaf folds from the neck stand over a rolled ridge and down to
    # a stitched point. The inner V frames the open top button.
    # The ridge is shared by the collar stand and the two folded leaves.
    # Stop at the neck opening so neither layer can pierce the other.
    def ridge(a):
        rise = smooth((min(a, ANGLES-a)-.36)/.79)
        return .100*sin(a), 1.814+.018*rise, -.099-.093*cos(a)

    rows = []
    for i in range(8):
        t = i/7
        row = []
        for j in range(65):
            a = .36 + (ANGLES-.72)*j/64
            base = (.128*sin(a), 1.752-.023*smooth((cos(a)-.73)/.23), -.091-.116*cos(a))
            x,y,z = blend(base, ridge(a), t)
            roll = .004*math.sin(t*math.pi)
            v = .65+.24*t-.16*(i < 2)
            row.append(body.vert((x+roll*sin(a), y, z-roll*cos(a)),shade(white, v),torso))
        rows.append(row)
    body.surface(rows,"Polo",wrap=False)
    rim = [ridge(.36 + (ANGLES-.72)*j/64) for j in range(65)]
    body.tube(rim, [.0017]*len(rim), "Polo", shade(white,.80), torso, sides=5)

    for side in (-1,1):
        def leaf(u,t):
            a = .36+.79*u
            inner = ridge(a)
            outer = blend((.068,1.690,-.232),(.135,1.752,-.156),u)
            x,y,z = blend(inner,outer,t)
            arch = sin(math.pi*t)
            return side*(x+.005*arch*u), y+.005*arch, z-.011*arch-.010*sin(math.pi*u)*t
        rows, underside = [], []
        for j in range(11):
            row, backing = [], []
            for k in range(9):
                u,t = k/8,j/10
                v = .91-.22*t+.045*cos(6*u)-.12*(j==10)
                x,y,z = leaf(u,t)
                row.append(body.vert((x,y,z),shade(white,v),torso))
                backing.append(body.vert((x-side*.002,y-.0025,z+.002),shade(white,v*.68),torso))
            rows.append(row[::-1] if side>0 else row)
            underside.append(backing if side>0 else backing[::-1])
        body.surface(rows,"Polo",wrap=False)
        body.surface(underside,"Polo",wrap=False)
        # Return the fabric into the collar stand and the shoulder seam.
        # The underside is visible above the clavicle at eye level.
        for u in (0,1):
            roll = []
            for k in range(11):
                x,y,z = leaf(u,k/10)
                edge = [body.vert((x,y,z),shade(white,.61),torso),
                        body.vert((x-side*.002,y-.0025,z+.002),shade(white,.40),torso)]
                roll.append(edge if side*(2*u-1)>0 else edge[::-1])
            body.surface(roll,"Polo",wrap=False)
        for t,r,tint in [(1,.0023,.53),(.923,.00085,.60)]:
            body.tube([leaf(k/10,t) for k in range(11)],[r]*11,"Polo",shade(white,tint),torso)
        for u in (0,1):
            body.tube([leaf(u,k/10) for k in range(11)],[.0019]*11,"Polo",shade(white,.63),torso)

        # Sew the placket into the folded edge. For the skin seen
        # through the opening, use the neck itself all the way down.
        inset, seam = [], []
        for k in range(11):
            t = k/10
            x0,y0,z0 = leaf(0,t)
            x1 = .0352*(1-t**1.43)
            y1 = 1.814-.102*t
            z1 = -.186-.042*t-.004*sin(math.pi*t)
            seam.append((side*x1,y1,z1))
            row = []
            for j in range(5):
                u = j/4
                x,y,z = blend((side*x1,y1,z1), (x0,y0,z0), u)
                z += .0015*math.sin(u*math.pi)
                row.append(body.vert((x,y,z),shade(white,.68+.09*u-.17*abs(2*u-1)**3),torso))
            inset.append(row[::-1] if side>0 else row)
        body.surface(inset, "Polo", wrap=False)
        body.tube(seam, [.001+.0017*sin(k*math.pi/10) for k in range(11)],
                  "Polo",shade(white,.55),torso)

    # Pearl buttons with paired eyelets and a stitched placket.
    placket = [(1.566,-.239),(1.602,-.245),(1.661,-.242),(1.704,-.232),(1.721,-.228)]
    body.surface([[body.vert((x,y,z),shade(white,.72 if x<0 else .94),torso) for x in (-.016,.016)]
                  for y,z in placket],"Polo",False)
    for x in (-.016,.016):
        body.tube([(x,y,z) for y,z in placket],[.001]*5,"Polo",shade(white,.48),torso)
    for y,z in [(1.593,-.247),(1.65,-.246),(1.703,-.236)]:
        body.oval((0,y,z),(.0075,.0075,.003),CLOTH,ivory,torso,12,5)
        for x in (-.002,.002):
            body.oval((x,y,z-.003),(.0012,.0012,.0006),CLOTH,BINDING,torso,6,3)

    # Neck flares over the trapezius. The paired sternocleidomastoid ridges
    # turn with the jaw while the base stays tucked into the collar.
    def tendons(i,a,p):
        y = p[1]
        size = .004*exp(-((abs(cos(a))-(.87-.098*(i-3)))/.13)**2)
        size *= smooth((y-1.77)/.05)
        return p[0]+size*sin(a),y,p[2]-size*cos(a)
    body.rings([(1.702,0,-.080,.110,.104),(1.718,0,-.080,.114,.130),
                (1.743,0,-.085,.116,.126),(1.770,0,-.086,.113,.116),
                (1.790,0,-.092,.105,.102),(1.810,0,-.098,.093,.088),
                (1.841,0,-.107,.084,.077),(1.863,0,-.115,.078,.073),
                (1.885,0,-.123,.077,.073),(1.913,0,-.133,.080,.075),
                (1.939,0,-.144,.081,.077),(1.963,0,-.153,.077,.073),
                (1.984,0,-.16,.068,.070)],"Skin",white,
               lambda p: joint("SwingTorso","Head",(p[1]-1.817)/.12),36,tendons,
               lambda i,a,p: shade(white, .88-.19*max(0,cos(a))-.14*smooth((1.84-p[1])/.07)
                                   -.06*sin(a*4)-.22*smooth((p[1]-1.865)/.08)))
