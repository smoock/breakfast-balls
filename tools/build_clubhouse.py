"""Build Augusta National's historic clubhouse with Blender --background --python.

Model in metres. The lawn faces Blender -Y, exported as Godot +Z. The central
24 x 22 m footprint follows OpenStreetMap way 871993726. Short setbacks suggest
the adjacent single-storey wings without modeling the whole service complex.
See the 2026 Masters Media Guide, PDF pages 3, 50 and 52, for both verandas,
the white chimneys, roof silhouette and the 11-foot-square Crow's Nest cupola.
"""
from pathlib import Path

import bpy
from mathutils import Vector

ASSETS = Path(__file__).resolve().parents[1] / "game" / "assets"
WALL = "e6e7de"
TRIM = "fffef4"
SHUTTER = "183932"
SHADE = "92a7a6"
SLATE = "394252"
DECK = "95928a"
COURT = .48
UPPER = 4.14
EAVE = 7.80
LANTERN = 11 * .3048 / 2


def rgba(code):
    srgb = [int(code[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c/12.92 if c < .04045 else ((c+.055)/1.055)**2.4 for c in srgb) + (1,)


class Section:
    """Each architectural assembly stays individually editable in the Blender file."""
    def __init__(self, name):
        self.name = name
        self.vertices = []
        self.colors = []
        self.faces = []
        self.slots = []

    def face(self, vertices, tint, glazing=False):
        first = len(self.vertices)
        self.vertices.extend(vertices)
        self.colors.extend([tint] * len(vertices) if isinstance(tint, str) else tint)
        self.faces.append(tuple(range(first, first+len(vertices))))
        self.slots.append(int(glazing))

    def box(self, x0, x1, y0, y1, z0, z1, color):
        lower = [(x0,y0,z0), (x1,y0,z0), (x1,y1,z0), (x0,y1,z0)]
        upper = [(x,y,z1) for x,y,_ in lower]
        self.face(lower[::-1], color)
        self.face(upper, color)
        for i in range(4):
            j = (i+1)%4
            self.face([lower[i], lower[j], upper[j], upper[i]], color)

    def output(self, materials):
        geo = bpy.data.meshes.new(self.name)
        geo.from_pydata(self.vertices, [], self.faces)
        geo.update()
        for mat in materials:
            geo.materials.append(mat)
        geo.polygons.foreach_set("material_index", self.slots)
        colors = geo.color_attributes.new(name="Finish", type="BYTE_COLOR", domain="POINT")
        palette = {color:rgba(color) for color in set(self.colors)}
        colors.data.foreach_set("color", [channel for color in self.colors for channel in palette[color]])
        obj = bpy.data.objects.new(self.name, geo)
        bpy.context.collection.objects.link(obj)
        return obj


class Elevation:
    """Inset windows, casing and siding in the wall's own horizontal coordinates."""
    def __init__(self, section, origin, outward):
        self.part = section
        self.origin = Vector(origin)
        self.normal = Vector(outward)
        self.across = Vector((-outward[1],outward[0]))

    def xyz(self, u, z, depth):
        p=self.origin+self.across*u+self.normal*depth
        return (p.x,p.y,z)

    def panel(self,u0,u1,z0,z1,depth,color,glass=False):
        self.part.face([self.xyz(u0,z0,depth), self.xyz(u1,z0,depth),
                        self.xyz(u1,z1,depth), self.xyz(u0,z1,depth)],color,glass)

    def trim(self,u0,u1,z0,z1,near,far,color):
        a=self.xyz(u0,z0,near)
        b=self.xyz(u1,z1,far)
        self.part.box(min(a[0],b[0]),max(a[0],b[0]),min(a[1],b[1]),max(a[1],b[1]),z0,z1,color)

    def opening(self, center, floor, door=False, small=False):
        """Low-relief casing and sash bars. Each shutter has two recessed fields."""
        width = 1.62 if small else 2.15 if door else 1.52
        l, r = center-width/2, center+width/2
        bottom = floor + (.08 if door else .53)
        top = floor + (1.72 if small else 2.94)
        # Frames border the panes instead of sitting behind them. Keep the
        # bars clear of the glass even at the long view up the 18th.
        self.panel(l-.10,l,bottom-.08,top,.12,TRIM)
        self.panel(r,r+.10,bottom-.08,top,.12,TRIM)
        self.panel(l-.10,r+.10,top,top+.10,.12,TRIM)
        self.panel(l,r,bottom,top,.109,
                   ["344e50","334748","809798","647e83"],True)
        self.panel(center-.039,center+.039,bottom,top,.17,TRIM)
        for t in ([.50] if small else [.29,.58,.82]):
            z = bottom+(top-bottom)*t
            self.panel(l,r,z-.023,z+.023,.168,TRIM)
        if door:
            self.panel(l+.03,r-.03,bottom,bottom+.46,.142,SHUTTER)
            for u in (l+.30,r-.30):
                self.panel(u-.034,u+.034,bottom,top,.17,TRIM)
        else:
            shutter = .34 if small else .61
            for u in (l-.112-shutter,r+.112):
                self.panel(u,u+shutter,bottom-.055,top+.05,.091,SHUTTER)
                for n in range(2):
                    z = bottom+(top-bottom)*n/2
                    self.panel(u+.052,u+shutter-.052,z+.04,z+(top-bottom)/2-.04,.126,
                               ["27473e","27473e","112e2a","112e2a"])
            self.panel(l-.15,r+.15,bottom-.095,bottom-.012,.149,TRIM)

    def rail(self, halfspan, floor):
        self.trim(-halfspan,halfspan,floor+.14,floor+.21,-.06,.06,TRIM)
        self.trim(-halfspan,halfspan,floor+.95,floor+1.055,-.08,.08,TRIM)
        # Narrow, outward-facing slats read clearly across the green without
        # building four hidden faces for each picket.
        count = round(2*halfspan/.195)
        for i in range(count):
            u = ((i+.5)/count*2-1)*halfspan
            self.panel(u-.04,u+.04,floor+.21,floor+.95,0,WALL)

    def canopy(self, halfspan, top, reach):
        # A sloped canvas with a short vertical valance.
        count = 2*round(halfspan/.30)+1
        for i in range(count):
            a = (2*i/count-1)*halfspan
            b = (2*(i+1)/count-1)*halfspan
            color = TRIM if i%2 else "10685a"
            self.part.face([self.xyz(a,top-.46,reach),self.xyz(b,top-.46,reach),
                            self.xyz(b,top,0),self.xyz(a,top,0)],color)
            self.panel(a,b,top-.66,top-.46,reach,color)


def elevations(section, x, y):
    for side in (-1,1):
        yield Elevation(section,(0,side*y),(0,side)), x
        yield Elevation(section,(side*x,0),(side,0)), y


def foundation():
    part = Section("Raised plinth, veranda decks and cornices")
    # Below-grade skirt absorbs small terrain differences on the four holes.
    part.box(-11.47,11.47,-10.47,10.47,-3.4,COURT-.08,"acaa9e")
    part.box(-11.65,11.65,-10.65,10.65,COURT-.13,COURT,DECK)
    for floor in (UPPER,EAVE):
        part.box(-11.67,11.67,-10.67,10.67,floor-.27,floor-.07,"dadfd9")
        part.box(-11.75,11.75,-10.75,10.75,floor-.12,floor-.035,TRIM)
        part.box(-11.68,11.68,-10.68,10.68,floor-.035,floor,DECK)
    for side in (-1,1):
        for step in range(3):
            y = side*(10.73+.30*step)
            part.box(-2.40,2.40,y-.16,y+.16,-1.0,COURT-.13*(step+1),"d9d7c8")
    return part


def facades():
    part = Section("Shuttered windows, transoms and glazed doors")
    for wall, halfspan in elevations(part,9.03,8.16):
        for floor in (COURT,UPPER):
            wall.panel(-halfspan,halfspan,floor,floor+3.47,0,[WALL,WALL,SHADE,SHADE])
            if wall.normal.y < 0:
                # Five bays on the course side, with side porches beyond them.
                centers = [-7.10,-3.55,0,3.55,7.10]
            elif wall.normal.y > 0:
                centers = [-5.35,0,5.35]
            else:
                centers = [-5.6,-1.88,1.88,5.6]
            for c in centers:
                wall.opening(c,floor,door=c==0)
    return part


def veranda():
    part = Section("Two tiers of square columns and balcony rails")
    xs = [-11.38+22.76*i/7 for i in range(8)]
    ys = [-10.38+20.76*i/5 for i in range(6)]
    posts = [(x,y) for x in xs for y in (ys[0],ys[-1])]
    posts += [(x,y) for y in ys[1:-1] for x in (xs[0],xs[-1])]
    for x,y in posts:
        for floor in (COURT,UPPER):
            # Continuous shafts with a molded base and flared capital.
            prior = None
            for half,z in [(.234,0),(.234,.20),(.174,.23),(.174,3.19),(.282,3.35),(.282,3.40)]:
                ring = [(x+u,y+v,h) for u,v,h in rectangle(half,half,floor+z)]
                if prior:
                    for i in range(4):
                        j = (i+1)%4
                        part.face([prior[i],prior[j],ring[j],ring[i]],TRIM)
                prior = ring
    for wall, span in elevations(part,11.38,10.38):
        wall.rail(span,UPPER)
    Elevation(part,(0,10.64),(0,1)).canopy(1.83,3.95,1.26)
    return part


def rectangle(x,y,z):
    return [(-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]


def hip(part, eave, top, courses):
    lower = rectangle(*eave)
    for n in range(1,courses+1):
        upper = rectangle(*(a+(b-a)*n/courses for a,b in zip(eave,top)))
        for i in range(4):
            j = (i+1)%4
            part.face([lower[i],lower[j],upper[j],upper[i]],
                      ["464f5b","464f5b","37404e","37404e"])
        lower = upper


def roof():
    part = Section("Hipped slate roof and paired white chimneys")
    part.box(-11.94,11.94,-10.94,10.94,EAVE-.14,EAVE,TRIM)
    part.box(-12,12,-11,11,EAVE,EAVE+.09,SLATE)
    hip(part,(12,11,EAVE+.09),(LANTERN,LANTERN,11.04),18)
    for sign in (-1,1):
        x = sign*5.22
        part.box(x-.47,x+.47,-.82,.82,9.38,11.90,WALL)
        part.box(x-.53,x+.53,-.88,.88,11.58,11.76,TRIM)
        part.box(x-.49,x+.49,-.84,.84,11.90,12.12,"202c31")
        part.box(x-.61,x+.61,-.93,.93,12.12,12.23,SLATE)
    return part


def crows_nest():
    part = Section("Crow’s Nest · eleven-foot square windowed cupola")
    r = LANTERN
    part.box(-r,r,-r,r,11.0,13.14,WALL)
    for wall, span in elevations(part,r,r):
        wall.opening(0,11.09,small=True)
        for z in (11.22,11.40,12.96):
            wall.panel(-span,span,z,z+.024,.012,"b8c3be")
    part.box(-r-.09,r+.09,-r-.09,r+.09,13.05,13.19,TRIM)
    part.box(-1.96,1.96,-1.96,1.96,13.19,13.27,SLATE)
    hip(part,(1.96,1.96,13.27),(.12,.12,14.03),4)
    part.box(-.133,.133,-.133,.133,14.02,14.23,TRIM)
    bottom = rectangle(.113,.113,14.23)
    for i in range(4):
        part.face([bottom[i],bottom[(i+1)%4],(0,0,14.68)],TRIM)
    return part


def wings():
    part = Section("Low flanking terraces and striped canvas awnings")
    for side, front in [(-1,-5.7),(1,-2.8)]:
        cx = side*15.5
        left,right = cx-3.85,cx+3.85
        part.box(left,right,front,10.25,-3.40,4.31,WALL)
        part.box(left-.24,right+.24,front-.24,10.49,4.28,4.52,SLATE)
        part.box(left+.54,right-.54,front+.91,9.70,4.51,4.84,SLATE)
        for wall in [Elevation(part,(cx,front),(0,-1)),Elevation(part,(cx,10.25),(0,1))]:
            for center in [-1.73,1.73]:
                wall.opening(center,COURT)
        end = Elevation(part,(cx+side*3.85,(front+10.25)/2),(side,0))
        for i in (-1,0,1):
            end.opening(3.83*i,COURT,door=i==0)
        facade = Elevation(part,(cx,front),(0,-1))
        facade.canopy(3.64,3.78,1.05)
        if side > 0:
            y = front+1.02
            Elevation(part,(cx,y),(0,-1)).rail(3.24,4.84)
            for x in (cx-3.24,cx,cx+3.24):
                part.box(x-.096,x+.096,y-.096,y+.096,4.84,5.97,TRIM)
    return part


def material(name,roughness,metal):
    mat=bpy.data.materials.new(name)
    if bpy.app.version < (5,0,0):
        mat.use_nodes=True
    p=mat.node_tree.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value=roughness
    p.inputs["Metallic"].default_value=metal
    tint=mat.node_tree.nodes.new("ShaderNodeVertexColor")
    tint.layer_name="Finish"
    mat.node_tree.links.new(tint.outputs["Color"],p.inputs["Base Color"])
    return mat


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    materials=[material("Painted timber, stone and weathered metal",.87,0),
               material("Reflected sky in sash glazing",.33,.15)]
    assemblies=[section.output(materials) for section in (foundation(),facades(),veranda(),roof(),crows_nest(),wings())]
    bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS/"source_blender"/"magnolia_clubhouse.blend"),compress=True)
    for obj in assemblies: obj.select_set(True)
    bpy.context.view_layer.objects.active=assemblies[0]
    bpy.ops.object.join()
    bpy.context.object.name="Augusta National clubhouse"
    bpy.ops.export_scene.gltf(filepath=str(ASSETS/"models"/"magnolia_clubhouse.glb"),
                              use_selection=True,export_format="GLB",export_animations=False,
                              export_texcoords=False,export_vertex_color="MATERIAL")


if __name__ == "__main__":
    main()
