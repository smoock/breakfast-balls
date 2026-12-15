"""The fourteen clubs and the common grip, in the order of Data.CLUBS.

Heads are authored in millimetres in a face-local frame. X runs into the
club, Y up the face, Z from toe to heel. X=0 is the strike plane. The node
rotation in the GLB carries the visual loft into Godot. These small display
lofts account for the game's enlarged ball and don't change its flight model.
"""
import math

from golfer_mesh import ANGLES, Geometry, color, cos, ivory, mm, shade, sin
from golfer_marks import badge, make_marks

STEEL = color("c5cdd0")
SATIN = color("9daaae")
CHROME = color("e9edeb")
PINE = color("1e4b44")
CARBON = color("273739")
GRAPHITE = color("283032")
GOLD = color("d8a75d")
RUBBER = color("283535")
RADIUS = 75/1.3  # Main.BALL_RADIUS, in the scaled character's coordinates.
CLUBS = (
    ("Driver", 8), ("ThreeWood", 12), ("FiveWood", 15), ("Hybrid", 17),
    ("FiveIron", 18), ("SixIron", 20), ("SevenIron", 22), ("EightIron", 24),
    ("NineIron", 26), ("Pitching", 28), ("Gap", 30), ("Sand", 32), ("Lob", 34),
    ("Putter", 2),
)


def section(geo, profile, mat, tint, steps=24):
    """Turn a ferrule, cuff or grip section about the positive Y shaft."""
    geo.rings([(y*.001,0,0,r*.001,r*.001) for y,r in profile], mat, tint, seg=steps)


def grip():
    handle = Geometry("Handle")
    # At address the hands straddle -580. Leave space above the lead hand.
    section(handle, [(-711,16),(-709,18.7),(-705,19.1),(-698,18.6),(-689,17.9),
                     (-527,16.4),(-451,15.1),(-441,14),(-439,10)], "Grip", RUBBER)
    for y,r,w,ink in [(-701,19,3,GOLD),(-693,18.25,1.3,ivory),(-459,15.65,1.4,ivory),
                       (-453,15.6,3,GOLD),(-443,14.9,2,GRAPHITE)]:
        section(handle, [(y,r-.4),(y+.4,r),(y+w,r),(y+w+.5,r-.5)],"Grip",ink)
    # Raised spiral winding on either side of the fingers. Keep it matte
    # so the small features fade naturally when the camera pulls back.
    for first,last,r0,r1 in [(-687,-642,18,17.6),(-509,-462,16.2,15.4)]:
        pts = []
        for j in range(141):
            t = j/140
            a = ANGLES*j/20
            r = r0+(r1-r0)*t
            pts.append(mm((r*sin(a),first+(last-first)*t,r*cos(a))))
        handle.tube(pts,[.00058]*len(pts),"Grip",color("455552"),sides=4)
    # Shaft band, butt medallion, taper and socket. Sleeve axis coincides
    # with the shaft centreline through the entire stroke.
    section(handle,[(-711.6,10),(-711,11)],"Hardware",GOLD)
    section(handle,[(-712,7),(-711,7.5)],"Enamel",PINE)
    section(handle,[(-428,10.8),(-425,11.2),(-366,10.8),(-364,10.5)],"Enamel",PINE)
    for i in range(4):
        y=-422+i*6
        section(handle,[(y,11.38),(y+2.5,11.38)],"Hardware",GOLD if i == 0 else STEEL)
    section(handle,[(-373,11.1),(-369,11.1)],"Hardware",GOLD)
    section(handle,[(458,6.5),(474,9),(486,9.3),(498,10.5)],"Enamel",GRAPHITE)
    section(handle,[(479,9.5),(482,9.5)],"Hardware",GOLD)
    section(handle,[(495,10.6),(498,11.2),(501,11.25),(554,11.3),
                    (562,11.6),(569,12.2),(576,12.8),(583,12.2),(588,10.3)],"Hardware",STEEL)
    handle.finish()


def rounded_rectangle(half_z, half_y, bevel, center_z=0, center_y=0):
    corners = []
    for angle, a, b in [(0,1,1),(math.pi*.5,-1,1),(math.pi,-1,-1),(math.pi*1.5,1,-1)]:
        for j in range(4):
            t = angle+j*math.pi/6
            corners.append((center_y+b*(half_y-bevel)+sin(t)*bevel,
                            center_z+a*(half_z-bevel)+cos(t)*bevel))
    return corners


class Head:
    def __init__(self, index, depth):
        self.index = index
        name, degrees = CLUBS[index]
        self.geo = Geometry(name)
        self.loft = math.radians(degrees)
        self.s, self.c = sin(self.loft), cos(self.loft)
        # Negative X extent determines the grip-to-ball translation at run
        # time. Design from the socket backwards to keep its end in the head.
        self.pivot = (depth + RADIUS*self.s*self.s/self.c)/self.c

    def point(self, x, y, z):
        return mm((x-self.pivot, y, z))

    def path(self, path, radius, tint, mat="Hardware", sides=6):
        self.geo.tube([self.point(*p) for p in path],[radius*.001]*len(path), mat,tint,sides=sides)

    def layers(self, layers, mark=None):
        """Bevelled sections from striking surface to sole or rear cavity."""
        last = None
        for x, contour, tint, mat in layers:
            row = [self.geo.vert(self.point(x,y,z), tint, None) for y,z in contour]
            if last is None:
                self.geo.face(row, mat)
            else:
                self.geo.surface([last,row],mat,cap=False)
            last = row
        if mark:
            badge(self, x, contour, *mark)
        else:
            self.geo.face(tuple(reversed(last)), mat)

    def plate(self, x, y, z, half_z, half_y, depth, bevel, tint, mat="Hardware", mark=None):
        self.layers([(x+dx, rounded_rectangle(half_z-inset, half_y-inset, bevel-inset, z, y), col, mat)
                     for dx,inset,col in [(0,.7,tint),(.8,0,tint),(depth-.7,0,tint),
                                          (depth,.65,shade(tint,.9))]], mark)

    def grooves(self, start, count, width, z, gap, tint, putter=False):
        # Real recessed score lines. Additional narrow flats either side
        # of each valley keep the strike surface planar after interpolation.
        # Place the ball on a flat land between grooves at local Y=0.
        start = -(max(0, math.floor(-start/gap))+.44)*gap
        rows = []
        for i in range(count):
            low = start+gap*i
            for dy,x,light in [(0,.62,.31),(.33,.20,.52),(.57,0,1),(.8,0,1),
                               (gap-.8,0,1),(gap-.57,0,1),(gap-.33,.20,.53)]:
                col = shade(tint,light)
                half = width
                if self.index < 4:
                    # Follow the oval at the upper and lower ends of the insert.
                    half *= min(1,.67+.25*min(i,count-1-i))
                rows.append([self.geo.vert(self.point(x,low+dy,z+side*half),col,None)
                             for side in (-1,1)])
        self.geo.surface(rows[::-1],"Enamel" if putter else "Hardware",wrap=False)

    def finish(self):
        # Blender Y points opposite Godot Z. This is a rigid design angle,
        # kept on the object instead of baked into its local contact plane.
        obj = self.geo.finish()
        obj.rotation_euler.y = self.loft
        obj["slot"] = self.index
        obj["heel"] = .038 if self.index < 4 else .046 if self.index < 13 else .057
        obj["loft"] = round(math.degrees(self.loft))
        assert abs(min(v[0] for v in self.geo.verts)+.001*self.pivot) < 1e-6, self.geo.name


def wood(index):
    head = Head(index, [51,44,41,37][index])
    scale = [1,.90,.855,.775][index]
    height = [1,.85,.79,.77][index]
    depth = [1,.85,.80,.66][index]
    loft_lift = RADIUS*head.s
    # Flatten the leading edge, swell the toe and draw the trailing side
    # into a pear-shaped crown. The crown arches above the sloping face.
    def oval(x, ry, rz, offset):
        row = []
        for i in range(40):
            a = ANGLES*i/40
            side = -cos(a)
            y = -sin(a)*ry*height*(1-.105*side) + offset*height
            y += (x*depth*head.s/head.c + loft_lift)*.91
            z = (side*rz-6-6*x/130)*scale
            row.append((y,z))
        return row

    def ring(x,ry,rz,offset,tint,mat="Enamel"):
        return x*depth, oval(x,ry,rz,offset), tint, mat
    head.layers([
        ring(1.6,31,74,1,STEEL,"Hardware"),
        ring(1.8,33,76,1,STEEL,"Hardware"),
        ring(3,36,80,1,CHROME,"Hardware"),
        ring(7,39,84,1,SATIN,"Hardware"),
        ring(10,39.8,85,1,GRAPHITE), ring(12,40.6,86,1,GRAPHITE),
        ring(12.7,40.85,86.5,1,GOLD,"Hardware"), ring(14,41.2,87,1,GOLD,"Hardware"),
        ring(14.7,41.4,87.3,1,PINE), ring(17,42,88,1,PINE), ring(32,45,93,1,PINE),
        ring(59,46,95,0,CARBON), ring(83,44,90,-2,CARBON),
        ring(103,39,78,-6,PINE), ring(116,31,66,-9,PINE),
        ring(119,28.8,62,-10,PINE), ring(120,28,60.5,-10.5,GOLD,"Hardware"),
        ring(121,27,59,-11,GOLD,"Hardware"), ring(122,26,57,-11.5,GRAPHITE),
        ring(126,21,50,-12,GRAPHITE), ring(132,14,35,-10,GRAPHITE),
        ring(134,6,20,-10,GRAPHITE)])
    head.grooves(-17*height+loft_lift,7,51*scale,-6*scale,5.4*height,STEEL)
    # Paired inlays track the face-to-crown transition around the toe.
    for side in (-1,1):
        path = []
        for x,ry,rz,offset,frac in [(18,42,88,1,.75),(32,45,93,1,.78),
                                    (59,46,95,0,.82),(83,44,90,-2,.87),
                                    (103,39,78,-6,.90),(116,31,66,-9,.95)]:
            y = (ry*(1-frac*frac)**.5*(1-.105*side*frac)+offset)*height
            y += (x*depth*head.s/head.c+loft_lift)*.91
            z = (side*frac*rz-6-6*x/130)*scale
            path.append((x*depth, y, z))
        head.path(path,1.15,SATIN)
    # Crown sight mark and sole weight, inset into their respective panels.
    top = 46*height + (41*depth*head.s/head.c+loft_lift)*.91
    head.path([(50*depth,top+1,7),(30*depth,top-.9,0),(50*depth,top+1,-7)],1.55,ivory,"Enamel")
    y = -11*height+(131*depth*head.s/head.c+loft_lift)*.91
    head.plate(128*depth,y,-10,22*scale,11*height,6.9*depth,5,GOLD)
    head.plate(134*depth,y,-10,20*scale,9*height,2.4,4,color("173f39"),"Enamel",
               mark=(y,-10,10.4*height))
    head.finish()


def blade(index):
    wedge = index >= 9
    head = Head(index, 16 if wedge else 17)
    bronze = color("c79764")
    main = bronze if index in (10,11,12) else STEEL
    lower = (-43+RADIUS*head.s)/head.c
    rise = (67+(index-4)*1.55)/head.c
    # A cast perimeter around a milled flat. Wedges carry more mass in the
    # sole and have a rounder, taller toe than the progressive cavity irons.
    outline = [
        (.08,-82),(.028,-77),(.006,-67),(0,-45),(0,35),(.04,53),(.095,62),
        (.20,67),(.35,67),(.46,62),(.54,51),(.57,38),(.61,18),(.68,-7),
        (.81,-27),(.947,-44),(.996,-55),(1,-67),(.969,-76),(.89,-82),
        (.77,-86),(.59,-88),(.32,-87),(.15,-85)]
    if wedge:
        outline = [(t,z+(7 if t>.90 else 0)) for t,z in outline]

    def layer(x, sy, sz, dy, col, mat="Hardware", sole=0):
        contour = [(lower + ((t-.42)*sy+.42)*rise + dy, (z+9)*sz-9) for t,z in outline]
        # A thick leading flange and a thin top line.
        if sole:
            contour = [(y+max(0,.58-t)*sole*head.s,z) for (t,_),(y,z) in zip(outline,contour)]
        return x, contour, col, mat

    rear = 24 if wedge else 22
    head.layers([layer(.9,.949,.974,0,STEEL),layer(1.3,.965,.982,0,STEEL),
                 layer(3,1,1,0,main),layer(7.5,1,1,0,main),
                 layer(10,.965,.978,0,SATIN),layer(12,.95,.965,0,main),
                 layer(15,.85,.95,-1,main,sole=6),
                 layer(rear,.65,.90,-3,main,sole=16),
                 layer(rear+1,.59,.87,-3,main,sole=16),
                 layer(rear+1,.52,.814,-3,main,sole=16),
                 layer(rear-2,.48,.78,-3,SATIN,sole=14),
                 layer(rear-4,.45,.75,-3,GRAPHITE,"Enamel",sole=13),
                 layer(rear-4,.42,.72,-3,PINE,"Enamel",sole=13)])
    head.grooves(lower+4,9 if wedge else 8,54,-15,(rise*.46)/(9 if wedge else 8),STEEL)
    y = lower + rise*.33
    head.plate(rear-4,y,-15,38,10,2.9,5,color("173f39"),"Enamel",
               mark=(y,-31,11.6 if wedge else 13.0))
    head.path([(rear-.98,y+1,-10),(rear-.98,y-1.8,1),
               (rear-.98,y+1,15)],1.03,GOLD)
    head.path([(rear-1,y-2,-7),(rear-1,y-4,1),(rear-1,y-2,12)],.6,SATIN)
    # Blend the heel into the shaft. In the lofted frame the shaft centre
    # moves up the blade as loft increases. Bury both ends inside metal.
    x = (16 if wedge else 17)*head.c
    y = (RADIUS/head.c + (16 if wedge else 17))*head.s
    path = [(15,y-22,34), (15,y-17,39), (15,y-12,42),
            (x+.5,y-6,44), (x,y,46), (x-1.4,y+3,48)]
    head.geo.tube([head.point(*p) for p in path], [.009,.012,.013,.0128,.0119,.0098],
                  "Hardware", main, sides=18)
    head.finish()


def putter():
    head = Head(13, 18)
    head.plate(1,0,0,91,24,32,9,STEEL)
    head.plate(.75,0,0,66,18,3,5,GRAPHITE,"Enamel")
    head.grooves(-13.8,10,61,0,2.8,CARBON,True)
    # A milled mallet with two weighted wings and a bright centre sight.
    head.plate(28,-1,0,79,20,27,10,PINE,"Enamel")
    for side in (-1,1):
        head.plate(29,-4,side*70,18,19,65,9,STEEL)
        head.plate(91,-4,side*70,11,12,5,8,GOLD)
        head.plate(94,-4,side*70,5,6,3,4,GRAPHITE)
        head.path([(34,15.5,side*70),(89,15.5,side*70)],1.25,GRAPHITE,"Enamel")
    head.path([(6,24.5,0),(31,24.5,0),(35,19.2,0),(53,19.2,0)],1.6,ivory,"Enamel")
    head.finish()


def build_clubs():
    make_marks()
    grip()
    for index in range(len(CLUBS)):
        if index < 4:
            wood(index)
        elif index < 13:
            blade(index)
        else:
            putter()
