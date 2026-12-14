"""Build the Magnolia Pines clubhouse with Blender --background --python."""
from pathlib import Path

import bpy
from mathutils import Vector

ASSETS = Path(__file__).resolve().parents[1] / "game" / "assets"
WALL = "d9d4ba"
TRIM = "efe6cb"
GREEN = "345044"
SHADOW = "273d35"
BRICK = "867663"
DECK = "967f62"
SLATE = "40554d"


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


def foundation():
    part = Section("Stone piers, porch deck and entrance stair")
    part.box(-13.36,13.35,-5.86,5.86,-2.1,.49,BRICK)
    part.box(-13.50,13.50,-6.00,6.00,.48,.64,DECK)
    # The low courses follow the plinth along either approach to the veranda.
    for h in [-.49,-.23,.03,.28]:
        part.box(-13.38,13.37,-5.88,5.88,h,h+.025,"766d60")
    # The east entrance is downhill from the center of this sloped building site.
    for step in range(9):
        x0=13.49+step*.34
        height=.48-step*.16
        part.box(x0, x0+.35,-1.15,1.15,-1.32,height,"ada18a")
        part.box(x0,x0+.37,-1.17,1.17,height-.06,height+.02,"c3b79d")
    for k in range(12):
        y=3.25+k*.22
        part.box(-13.40,13.40,y,y+.014,.64,.649,"806f56")
    return part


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

    def window(self,center,width=1.95,door=False):
        l,r=center-width/2,center+width/2
        bottom=.66 if door else 1.40
        top=3.56
        self.trim(l-.13,r+.13,bottom-.10,top+.15,.01,.08,TRIM)
        self.trim(l-.055,r+.055,bottom-.045,top+.05,.08,.095,SHADOW)
        self.panel(l,r,bottom,top,.103,GREEN)
        glass_bottom=1.69 if door else bottom+.09
        self.panel(l+.08,r-.08,glass_bottom,top-.09,.109,["404e47","40564e","779094","8ba5a2"],True)
        self.trim(center-.035,center+.035,glass_bottom,top,.111,.139,TRIM)
        self.trim(l+.04,r-.04,2.62,2.68,.111,.145,TRIM)
        if door:
            self.trim(center-.055,center+.055,bottom,top,.112,.15,TRIM)
            for side in [-1,1]:
                c=center+side*width*.24
                self.trim(c-width*.15,c+width*.15,.86,1.48,.108,.132,"516352")
                self.trim(center+side*.12-.032,center+side*.12+.032,1.52,1.71,.14,.20,"bd9b64")
        else:
            self.trim(l-.19,r+.19,bottom-.16,bottom-.07,.05,.24,TRIM)
        self.trim(l-.19,r+.19,top+.13,top+.21,.04,.19,TRIM)


def walls():
    part = Section("Clapboards, glazed sash windows, shutters and doors")
    part.box(-12.95,9.82,-5.48,3.24,.65,4.28,WALL)
    # Horizontal shadow lines, modeled as shallow lapped courses with a bevel at the nose.
    faces = [(Elevation(part,(-1.565,3.24),(0,1)),22.77,[-8.1,-4.25,0,4.25,8.1],0),
             (Elevation(part,(9.82,-1.12),(1,0)),8.72,[-2.83,0,2.83],0),
             (Elevation(part,(-1.565,-5.48),(0,-1)),22.77,[-8.4,-4.2,0,4.2,8.4],None),
             (Elevation(part,(-12.95,-1.12),(-1,0)),8.72,[-2.25,2.25],None)]
    for wall, span, centers, entrance in faces:
        for k in range(13):
            z=.70+k*.272
            wall.part.face([wall.xyz(-span/2,z,.032),wall.xyz(span/2,z,.032),
                            wall.xyz(span/2,z+.265,.007),wall.xyz(-span/2,z+.265,.007)],
                           "d8d2b9" if k%3 else "d1cbb1")
            wall.panel(-span/2,span/2,z-.009,z+.006,.034,"bdb9a4")
        for c in centers:
            wall.window(c,1.96 if c != entrance else 2.08,door=c == entrance)
        for edge in [-span/2,span/2]:
            wall.trim(edge-.07,edge+.07,.66,4.1,.039,.13,TRIM)
        wall.trim(-span/2,span/2,3.93,4.20,.045,.12,TRIM)
    return part


def veranda():
    part = Section("Veranda posts, railings and fascia")
    front = [(-12.95 + i * 4.31,5.56) for i in range(7)]
    end = [(12.91, y) for y in [-5.53,-1.51,1.51]]
    for x,y in front+end:
        for half,z0,z1,color in [(.25,.64,1.00,GREEN),(.208,1.0,1.16,TRIM),(.16,1.16,3.76,TRIM),
                                 (.22,3.72,3.86,TRIM),(.29,3.86,4.03,GREEN)]:
            part.box(x-half,x+half,y-half,y+half,z0,z1,color)
    # The rail leaves an opening in front of both sets of paired doors.
    for i in [0,1,4,5]:
        l,r=front[i][0]+.17,front[i+1][0]-.17
        y=5.57
        for h in [.85,1.48]:
            part.box(l,r,y-.06,y+.06,h,h+.085,GREEN)
        for j in range(9):
            x=l+(j+.5)*(r-l)/9
            part.box(x-.029,x+.029,y-.029,y+.029,.92,1.49,TRIM)
    for y0,y1 in [(-5.36,-1.67),(1.67,5.39)]:
        for h in [.85,1.48]:
            part.box(12.85,12.97,y0,y1,h,h+.085,GREEN)
        for j in range(8):
            y=y0+(j+.5)*(y1-y0)/8
            part.box(12.88,12.94,y-.03,y+.03,.92,1.49,TRIM)
    part.box(-13.43,13.43,5.35,5.78,3.92,4.23,GREEN)
    part.box(12.7,13.13,-5.71,5.58,3.92,4.23,GREEN)
    return part


def roof():
    part = Section("Hipped standing seam roof, dormer and brick chimney")
    X,Y=14.06,6.63
    EAVE,RIDGE=4.27,6.93
    RUN=7.61
    # Copper-green standing seams run from eave to the ridge, clipped by the hips.
    part.box(-X,X,-Y,Y,EAVE-.18,EAVE,"334c42")
    part.box(-X-.055,X+.055,-Y-.055,Y+.055,EAVE-.025,EAVE+.027,"6a7563")
    for sign in [-1,1]:
        view = [(X,sign*Y,EAVE),(-X,sign*Y,EAVE),(-RUN,0,RIDGE),(RUN,0,RIDGE)]
        if sign < 0: view.reverse()
        part.face(view,SLATE)
        hip = [(sign*X,-Y,EAVE),(sign*X,Y,EAVE),(sign*RUN,0,RIDGE)]
        if sign < 0: hip.reverse()
        part.face(hip,"455b52")
        for j in range(-14,15):
            x=j*.94
            if abs(x)>=X-.1: continue
            t=min(1,(X-abs(x))/(X-RUN))
            y=sign*Y*(1-t)
            z=EAVE+t*(RIDGE-EAVE)+.04
            part.face([(x-.028,sign*Y,EAVE+.034),(x+.028,sign*Y,EAVE+.034),
                       (x+.028,y,z),(x-.028,y,z)],"617166")
        for j in range(-6,7):
            y=j*.94
            t=1-abs(y)/Y
            x=sign*(X-(X-RUN)*t)
            z=EAVE+t*(RIDGE-EAVE)+.038
            part.face([(sign*X,y-.03,EAVE+.034),(sign*X,y+.03,EAVE+.034),
                       (x,y+.03,z),(x,y-.03,z)],"5e7267")
    part.box(-RUN,RUN,-.095,.095,RIDGE-.025,RIDGE+.062,"65776a")
    # A small glazed roof lantern and a brick chimney distinguish the silhouette.
    part.box(-1.14,1.14,-1.04,1.04,6.31,7.50,TRIM)
    for sign in [-1,1]:
        wall=Elevation(part,(sign*1.14,0),(sign,0))
        wall.panel(-.80,.80,6.96,7.38,.01,"4b645c")
        wall.trim(-.043,.043,6.96,7.38,.012,.045,TRIM)
        wall=Elevation(part,(0,sign*1.04),(0,sign))
        wall.panel(-.92,.92,6.96,7.38,.01,"4b645c")
        wall.trim(-.043,.043,6.96,7.38,.012,.045,TRIM)
    for i,(x,y) in enumerate([(-1.48,-1.35),(1.48,-1.35),(1.48,1.35),(-1.48,1.35)]):
        x2,y2=[(-1.48,-1.35),(1.48,-1.35),(1.48,1.35),(-1.48,1.35)][(i+1)%4]
        part.face([(x,y,7.48),(x2,y2,7.48),(0,0,8.18)],"41554b")
    part.box(-7.64,-6.68,-2.47,-1.67,5.41,7.36,"956e59")
    part.box(-7.72,-6.60,-2.53,-1.61,7.25,7.46,"b79b7e")
    return part


def material(name,roughness,metal):
    mat=bpy.data.materials.new(name)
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
    assemblies=[section.output(materials) for section in (foundation(),walls(),veranda(),roof())]
    bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS/"source_blender"/"magnolia_clubhouse.blend"),compress=True)
    for obj in assemblies: obj.select_set(True)
    bpy.context.view_layer.objects.active=assemblies[0]
    bpy.ops.object.join()
    bpy.context.object.name="Magnolia Pines clubhouse"
    bpy.ops.export_scene.gltf(filepath=str(ASSETS/"models"/"magnolia_clubhouse.glb"),
                              use_selection=True,export_format="GLB",export_animations=False,
                              export_texcoords=False,export_vertex_color="MATERIAL")


if __name__ == "__main__":
    main()
