extends Node3D

const Data = preload("res://game/data.gd")
const BALL_GROUND_CLEARANCE := 0.22
const PEG_HEIGHT := 0.043
const TEE_CLEARANCE := BALL_GROUND_CLEARANCE + PEG_HEIGHT
const CUP_RADIUS := 0.24
const Layouts=preload("res://game/layouts.gd")
var green_radii := Vector2(16,16)
var green_center := Vector2.ZERO
var green_bounds := Rect2()
var green_axis := Vector2.RIGHT
var green_bow := 0.0
var green_taper := 0.0
var green_grade := Vector2.ZERO
var cup_offset := Vector2.ZERO
var cup_shelf := 0.0
var tiers: Array[Vector4] = []
var tier_heights := PackedFloat32Array()
var mounds: Array = []
var bridges: Array[Vector4] = []
var deck_ends: Array[Vector2] = []
var creek_radius := 4.5
var hole_index: int = 0
var length_m: float = 400.0
var rise: float = 0.0
var pin: Vector3
var tee: Vector3
var ponds: Array = []
var bunkers: Array = []
var trees: Array = []
var rng := RandomNumberGenerator.new()
var terrain_mesh: MeshInstance3D
var pin_flag: MeshInstance3D
var pond_levels: Array=[]
var authored_mesh_cache: Dictionary={}
var tree_wind := Vector2.ZERO
var foliage_materials: Array[ShaderMaterial] = []
var creek_points: PackedVector2Array=[]
var layout: Dictionary = Layouts.HOLES[0]
var bunker_depth := 1.15
var _cross_slope := 0.0
var _tee_height := 0.0
var _row_z := INF
var _row_center := 0.0
var _row_height := 0.0
var _row_wave := 0.0

func creek_distance(p: Vector2) -> float:
	var distance := 10000.0
	for i in range(1,creek_points.size()):
		var a := creek_points[i-1]
		var b := creek_points[i]
		var delta := b-a
		var t := clampf((p-a).dot(delta)/delta.length_squared(),0,1)
		distance=minf(distance,p.distance_squared_to(a+delta*t))
	return sqrt(distance) - creek_radius

func center_x(z: float) -> float:
	return Layouts.profile(layout.x,-z/length_m)

# The signed bow and taper turn a unit disk into a kidney-shaped surface.
# Its inverse is shared by lies and contour clipping. See course_surface.gdshader.
func green_point(uv: Vector2) -> Vector2:
	var local := Vector2(uv.x * (1.0 + green_taper*uv.y), uv.y + green_bow*uv.x*uv.x) * green_radii
	return green_center + green_axis*local.x + Vector2(-green_axis.y,green_axis.x)*local.y

func green_uv(p: Vector2) -> Vector2:
	var v := p - green_center
	var local := Vector2(green_axis.dot(v),green_axis.cross(v)) / green_radii
	var x := local.x
	for i in 3:
		var y := local.y - green_bow*x*x
		x = local.x / (1.0 + green_taper*clampf(y,-1.2,1.2))
	return Vector2(x,local.y - green_bow*x*x)

# Sand curves towards the putting surface. Local y points toward the cup side
# of each trap, and the neck narrows between two unequal lobes.
func bunker_point(e: Vector4, uv: Vector2) -> Vector2:
	var center := Vector2(e.x,e.y)
	var n := center.direction_to(green_center)
	var u := n.orthogonal()
	var q := uv.dot(u)
	var v := uv.dot(n)*(0.77+0.42*q*q) + q*(0.54*q+0.16)-0.09
	return center + (u*q+n*v)*Vector2(e.z,e.w)

func bunker_radius(p: Vector2, e: Vector4) -> float:
	var center := Vector2(e.x,e.y)
	var local := (p-center)/Vector2(e.z,e.w)
	var n := center.direction_to(green_center)
	var q := local.dot(n.orthogonal())
	var v := (local.dot(n)-q*(0.54*q+0.16)+0.09)/(0.77+0.42*q*q)
	return sqrt(q*q+v*v)

func _playing_height(x: float, z: float) -> float:
	# All 281 vertices in a strip share the same grade, bend and rolling land.
	if z != _row_z:
		_row_z = z
		_row_center = center_x(z)
		_row_height = Layouts.profile(layout.h,-z/length_m)
		_row_wave = sin(z*0.031 + hole_index*1.73)
	var side := x-_row_center
	var shoulder := smoothstep(12.0,69.0,absf(side))
	var hills := _row_wave*1.45 + sin(x*0.049+z*0.022)*1.95 + cos(x*0.021-z*0.051)*0.9
	var grade := _row_height+_cross_slope*clampf(side,-42,42)+hills*(0.12+shoulder)
	var delta := Vector2(x,z)-green_center
	if delta.length_squared() > 3600.0: return grade
	var rad := Vector2(green_axis.dot(delta),green_axis.cross(delta)) / green_radii
	var on_green := rise + green_grade.dot(delta)
	for i in tiers.size():
		var tier := tiers[i]
		var side_of_tier := tier.x*delta.x + tier.y*delta.y - tier.z
		on_green += (smoothstep(-tier.w,tier.w,side_of_tier)-0.5)*tier_heights[i]
	# Ease the steep break onto a playable patch around the hole, preserving
	# a small amount of the local grade and the elevation of the cup.
	var cup_dist := delta.distance_to(cup_offset)
	if cup_dist < 5.0:
		var shelf := cup_shelf + green_grade.limit_length(0.024).dot(delta-cup_offset)
		on_green = lerpf(shelf,on_green,smoothstep(1.5,5.0,cup_dist))
	var height := lerpf(on_green,grade,smoothstep(1.0,2.0,rad.length()))
	for hill in mounds:
		var q := Vector2((delta.x-hill[0])/hill[2],(delta.y-hill[1])/hill[3])
		height += hill[4]*pow(maxf(0.0,1.0-q.length_squared()),2.0)
	return height

func base_height_at(x: float, z: float) -> float:
	var base := _playing_height(x,z)
	var deck := Vector2((x-tee.x)/9.0,(z-tee.z)/6.0).length_squared()
	if deck < 4.0: base = lerpf(_tee_height,base,smoothstep(1.0,4.0,deck))
	return base

# Keep the creek bed continuous under each span. The ball and its preview
# can land on the actual arched deck from tools/build_stone_bridge.py.
func _deck_at(x: float, z: float) -> float:
	for i in deck_ends.size():
		var b := bridges[i]
		var axis := Vector2(b.z,b.w)
		var d := Vector2(x-b.x,z-b.y)
		var along := d.dot(axis)/axis.length_squared()
		if absf(along)>1.0 or absf(axis.cross(d))>1.225*axis.length(): continue
		var ends := deck_ends[i]
		return lerpf(ends.x,ends.y,(along+1.0)*0.5)+0.63*(1.0-along*along)
	return -INF

func height_at(x: float, z: float) -> float:
	var terrain := terrain_height_at(x,z)
	if deck_ends.is_empty(): return terrain
	return maxf(terrain,_deck_at(x,z))

func terrain_height_at(x: float, z: float) -> float:
	var height := base_height_at(x,z)
	var depression := 0.0
	for e: Vector4 in bunkers:
		if absf(x-e.x) > e.z*1.5 or absf(z-e.y) > e.w*1.5: continue
		var q := bunker_radius(Vector2(x,z),e)
		depression=maxf(depression,bunker_depth*(1.0-smoothstep(0.48,1.0,q)))
	height-=depression
	if not creek_points.is_empty():
		var distance := creek_distance(Vector2(x,z))
		if distance < 4.5:
			# The tributary descends gently into the same level crossing the apron.
			var channel := rise-1.75+maxf(z+length_m-60.0,0.0)*0.009
			height=lerpf(channel,height,smoothstep(0.0,4.5,distance))
	# Overlapping lake lobes share an elevation and a single continuous bank.
	var closest := 7.0
	var level := 0.0
	for i in range(mini(ponds.size(),pond_levels.size())):
		var e: Vector4=ponds[i]
		var q := Vector2((x-e.x)/e.z,(z-e.y)/e.w).length()
		var bank := (q-1.0)*minf(e.z,e.w)
		if bank < closest:
			closest=bank
			level=pond_levels[i]
	if closest < 7.0: height=lerpf(level,height,smoothstep(0.0,7.0,closest))
	return height

func ground_point(x: float, z: float, offset: float = 0.0) -> Vector3:
	return Vector3(x, height_at(x, z) + offset, z)

func in_ellipse(p: Vector3, e: Vector4) -> bool:
	return pow((p.x - e.x) / e.z, 2.0) + pow((p.z - e.y) / e.w, 2.0) < 1.0

func lie_at(p: Vector3) -> String:
	if not deck_ends.is_empty():
		var deck := _deck_at(p.x,p.z)
		if deck != -INF and deck > terrain_height_at(p.x,p.z): return "BRIDGE"
	return terrain_lie_at(p)

func terrain_lie_at(p: Vector3) -> String:
	if absf(p.x) > 155.0 or p.z > 45.0 or p.z < -length_m - 65.0: return "OUT OF BOUNDS"
	if creek_distance(Vector2(p.x,p.z))<0: return "WATER"
	for e in ponds:
		if in_ellipse(p, e): return "WATER"
	for e in bunkers:
		if bunker_radius(Vector2(p.x,p.z),e)<1.0: return "BUNKER"
	if green_bounds.has_point(Vector2(p.x,p.z)) and green_uv(Vector2(p.x,p.z)).length_squared()<1.0: return "GREEN"
	if in_ellipse(p,Vector4(tee.x,tee.z,8,5)): return "TEE"
	if p.z < -15.0 and p.z > -length_m:
		var edge: float=absf(p.x-center_x(p.z))-fairway_width(p.z)
		if edge<0: return "FAIRWAY"
		if edge<7: return "FIRST CUT"
	return "SECOND CUT"

func fairway_width(z: float) -> float:
	return Layouts.profile(layout.w,-z/length_m)

func material(color: Color, roughness: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _ellipse_uniforms(source: Array,size: int) -> PackedVector4Array:
	var result:=PackedVector4Array()
	result.resize(size)
	for i in range(mini(source.size(),size)): result[i]=source[i]
	return result

func _configure_turf(mat: ShaderMaterial) -> void:
	# Rendering and lie/penalty checks consume the same bunker and pond ellipses.
	mat.set_shader_parameter("bunker_count",mini(bunkers.size(),8))
	mat.set_shader_parameter("bunker_ellipses",_ellipse_uniforms(bunkers,8))
	mat.set_shader_parameter("pond_count",mini(ponds.size(),24))
	mat.set_shader_parameter("pond_ellipses",_ellipse_uniforms(ponds,24))
	var path:=PackedVector2Array(); path.resize(24)
	for i in range(creek_points.size()): path[i]=creek_points[i]
	mat.set_shader_parameter("creek_count",creek_points.size())
	mat.set_shader_parameter("creek_path",path)
	mat.set_shader_parameter("creek_radius",creek_radius)
	mat.set_shader_parameter("green_shape",Vector4(green_axis.x,green_axis.y,green_bow,green_taper))

func mesh_node(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = self) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = pos
	parent.add_child(n)
	return n

func cylinder(pos: Vector3, radius: float, h: float, color: Color, top: float = -1.0, parent: Node = self) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0 else top
	mesh.height = h
	mesh.radial_segments = 16
	return mesh_node(mesh, material(color), pos, parent)

func sphere(pos: Vector3, radius: float, color: Color, parent: Node = self) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2
	mesh.radial_segments = 20
	mesh.rings = 12
	return mesh_node(mesh, material(color), pos, parent)

func body_prism(pos: Vector3, height: float, bottom: Vector2, top: Vector2, color: Color, parent: Node = self) -> MeshInstance3D:
	# A softly tapered human/clothing silhouette; unlike a scaled sphere it has shoulders,
	# a waist, planar sides and readable front/back surfaces.
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0: float=-height*0.5; var y1: float=height*0.5
	var b=[Vector3(-bottom.x,y0,-bottom.y),Vector3(bottom.x,y0,-bottom.y),Vector3(bottom.x,y0,bottom.y),Vector3(-bottom.x,y0,bottom.y)]
	var t=[Vector3(-top.x,y1,-top.y),Vector3(top.x,y1,-top.y),Vector3(top.x,y1,top.y),Vector3(-top.x,y1,top.y)]
	for face in [[b[0],b[1],t[1],b[0],t[1],t[0]],[b[1],b[2],t[2],b[1],t[2],t[1]],[b[2],b[3],t[3],b[2],t[3],t[2]],[b[3],b[0],t[0],b[3],t[0],t[3]],[b[0],b[3],b[2],b[0],b[2],b[1]],[t[0],t[1],t[2],t[0],t[2],t[3]]]:
		for v in face: st.add_vertex(v)
	st.generate_normals()
	return mesh_node(st.commit(),material(color),pos,parent)

func build(index: int, tees: int=0) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	hole_index = index
	rng.seed = 87021 + index * 341
	layout = Layouts.HOLES[index]
	length_m = Layouts.projected_length(layout.x, Data.HOLES[index][2]*0.9144)
	_row_z = INF
	rise = layout.h[-1]
	_cross_slope = layout.bank
	bunker_depth = layout.get("depth",1.15)
	green_center = Vector2(layout.x[-1],-length_m)
	green_radii = Vector2(layout.g[0],layout.g[1])
	green_axis = Vector2.from_angle(deg_to_rad(layout.g[2]))
	green_bow = layout.g[3]
	green_taper = layout.g[4]
	green_grade = Vector2(layout.grade[0],layout.grade[1])
	green_bounds = Rect2(green_center,Vector2.ZERO)
	for i in 96: green_bounds=green_bounds.expand(green_point(Vector2.from_angle(TAU*i/96.0)))
	green_bounds=green_bounds.grow(0.05)
	tiers.clear()
	tier_heights.clear()
	cup_offset=Vector2(layout.cup[0],layout.cup[1])
	cup_shelf=rise+green_grade.dot(cup_offset)
	for spec in layout.tiers:
		var axis := Vector2.from_angle(deg_to_rad(spec[0]))
		tiers.append(Vector4(axis.x,axis.y,spec[1],spec[2]))
		tier_heights.append(spec[3])
		cup_shelf+=(smoothstep(-spec[2],spec[2],axis.dot(cup_offset)-spec[1])-0.5)*spec[3]
	mounds=layout.get("mounds",[])
	ponds.clear()
	pond_levels.clear()
	creek_points.clear()
	bunkers.clear()
	trees.clear()
	bridges.clear()
	deck_ends.clear()
	for e in layout.s: bunkers.append(Vector4(green_center.x+e[0],green_center.y+e[1],e[2],e[3]))
	for e in layout.f:
		var z: float=-length_m*e[0]
		bunkers.append(Vector4(center_x(z)+e[1],z,e[2],e[3]))
	for e in layout.get("water",[]):
		pond_levels.append(rise+layout.levels[ponds.size()])
		ponds.append(Vector4(green_center.x+e[0],green_center.y+e[1],e[2],e[3]))
	creek_radius=layout.get("radius",4.5)
	if layout.get("inside_stream",false):
		for i in 14:
			var z := -length_m*(0.21 + i*0.05)
			creek_points.append(Vector2(center_x(z)-fairway_width(z)-6.0+2.1*sin(i*1.63),z))
	for e in layout.get("creek",[]): creek_points.append(green_center + Vector2(e[0],e[1]))
	for b in layout.get("bridges",[]):
		bridges.append(Vector4(green_center.x+b[0],green_center.y+b[1],b[2],b[3]))
	var tee_z: float=-Data.CLUB_TEE_ADVANCE[index]*0.9144 if tees==1 else 0.0
	tee = Vector3(center_x(tee_z),0,tee_z)
	_tee_height = _playing_height(tee.x,tee.z)
	tee.y = _tee_height+TEE_CLEARANCE
	pin = ground_point(green_center.x+layout.cup[0],green_center.y+layout.cup[1],0.1)
	var backdrop:=PlaneMesh.new(); backdrop.size=Vector2(4000,4000)
	mesh_node(backdrop,material(Color("556d52")),Vector3(0,-58,-length_m*0.5)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_ground()
	_build_bridges()
	var peg := cylinder(tee + Vector3.UP * (PEG_HEIGHT * 0.5 - TEE_CLEARANCE), 0.008, PEG_HEIGHT, Color("d4b898"), 0.025)
	peg.name = "TeePeg"
	var marker_mesh := _mesh_from_scene("res://game/assets/models/tee_marker.glb")
	for side in [-1, 1]:
		var marker := mesh_node(marker_mesh, null, ground_point(tee.x + side * 5.0, tee.z))
		marker.rotation.y = -side * 0.22
	_build_flag()
	# A shallow dark inset at turf level keeps a near miss visible at the rim.
	var cup := cylinder(ground_point(pin.x,pin.z,-0.01),CUP_RADIUS,0.05,Color("153e2e"))
	cup.name = "Cup"
	cup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Dense-looking groves, batched into MultiMeshes for modest draw-call cost.
	_build_trees()
	_build_distant_woodland()
	_shade_woodland_floor()
	_build_flowers()
	_build_clubhouse()
	_build_landscape()
	_build_details()

func _build_bridges() -> void:
	if bridges.is_empty(): return
	var stone := _understory_mesh("res://game/assets/models/stone_bridge.glb")
	for crossing in bridges:
		var center := Vector2(crossing.x,crossing.y)
		var half := Vector2(crossing.z,crossing.w)
		var a := center-half
		var b := center+half
		var start := ground_point(a.x,a.y,-0.07)
		var finish := ground_point(b.x,b.y,-0.07)
		deck_ends.append(Vector2(start.y,finish.y))
		var span := finish-start
		var bridge := mesh_node(stone,null,(start+finish)*0.5)
		bridge.name="StoneFootbridge"
		var side := span.cross(Vector3.UP).normalized()
		bridge.basis=Basis(span/14.0,Vector3.UP,side)

func _build_ground() -> void:
	# A single indexed heightfield owns every playing surface. Material boundaries
	# are evaluated on this mesh; there are no elevated green/stripe/hazard decals.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step: float=1.25
	var nx: int=280
	var nz: int=ceili((length_m+160.0)/step)
	var heights:=PackedFloat32Array()
	heights.resize((nx+1)*(nz+1))
	for zi in range(nz+1):
		for xi in range(nx+1):
			heights[zi*(nx+1)+xi]=terrain_height_at(-175.0+xi*step,65.0-zi*step)
	for zi in range(nz+1):
		for xi in range(nx+1):
			var at: int=zi*(nx+1)+xi
			var left: int=maxi(0,xi-1); var right: int=mini(nx,xi+1)
			var front: int=maxi(0,zi-1); var back: int=mini(nz,zi+1)
			var dx: float=(heights[zi*(nx+1)+right]-heights[zi*(nx+1)+left])/((right-left)*step)
			var dz: float=(heights[front*(nx+1)+xi]-heights[back*(nx+1)+xi])/((back-front)*step)
			st.set_normal(Vector3(-dx,1,-dz).normalized())
			st.add_vertex(Vector3(-175.0+xi*step,heights[at],65.0-zi*step))
	for zi in range(nz):
		for xi in range(nx):
			var a: int=zi*(nx+1)+xi
			for index in [a,a+nx+1,a+1,a+1,a+nx+1,a+nx+2]: st.add_index(index)
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://game/course_surface.gdshader")
	mat.set_shader_parameter("turf_grain", preload("res://game/assets/landscape/turf-grain.jpg"))
	mat.set_shader_parameter("pine_straw", preload("res://game/assets/landscape/pine-straw.png"))
	mat.set_shader_parameter("hole_length",length_m)
	mat.set_shader_parameter("route_x",PackedFloat32Array(Layouts.HOLES[hole_index].x))
	mat.set_shader_parameter("route_width",PackedFloat32Array(Layouts.HOLES[hole_index].w))
	mat.set_shader_parameter("tee_area",Vector4(tee.x,tee.z,8,5))
	mat.set_shader_parameter("green",Vector4(green_center.x,green_center.y,green_radii.x,green_radii.y))
	_configure_turf(mat)
	terrain_mesh=mesh_node(st.commit(),mat,Vector3.ZERO)
	terrain_mesh.name="ContinuousPlayingSurface"
	# The sun clears these shallow slopes. Tree, player and flag shadows still land here.
	terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _shade_woodland_floor() -> void:
	# Paint overlapping drip lines from the same trunks used by the ball simulation.
	# A small per-hole texture keeps the cost of shading independent of tree count.
	var texel_size := 1.5
	var width := ceili(350.0 / texel_size)
	var height := ceili((length_m + 160.0) / texel_size)
	var shade := Image.create_empty(width, height, false, Image.FORMAT_L8)
	for tree: Vector3 in trees:
		var center := Vector2((tree.x + 175.0) / texel_size, (65.0 - tree.z) / texel_size)
		var half_height := tree.y - height_at(tree.x, tree.z)
		var radius := clampf(half_height * 1.16, 7.5, 15.0) / texel_size
		for y in range(maxi(0, floori(center.y-radius)), mini(height, ceili(center.y+radius)+1)):
			for x in range(maxi(0, floori(center.x-radius)), mini(width, ceili(center.x+radius)+1)):
				var distance := center.distance_to(Vector2(x + 0.5, y + 0.5)) / radius
				var cover := 1.0 - smoothstep(0.02, 1.0, distance)
				if cover > shade.get_pixel(x, y).r:
					shade.set_pixel(x, y, Color(cover, cover, cover))
	var mat := terrain_mesh.material_override as ShaderMaterial
	mat.set_shader_parameter("canopy_map", ImageTexture.create_from_image(shade))
	mat.set_shader_parameter("canopy_extent", Vector2(width, height) * texel_size)

func _build_flag() -> void:
	cylinder(pin + Vector3(0,2.15,0),0.047,4.5,Color("f7eed6"))
	var panel := PlaneMesh.new()
	panel.orientation = PlaneMesh.FACE_Z
	panel.size = Vector2(1.55, 0.91)
	panel.center_offset = Vector3(0.78, -0.46, 0)
	panel.subdivide_width = 13
	panel.subdivide_depth = 4
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://game/pin_flag.gdshader")
	pin_flag = mesh_node(panel, cloth, pin + Vector3.UP * 4.38)
	pin_flag.extra_cull_margin = 0.55

func set_flag_wind(value: Vector2) -> void:
	if is_instance_valid(pin_flag):
		pin_flag.rotation.y = -value.angle()
		pin_flag.material_override.set_shader_parameter("wind_speed", value.length())

func _instances(mesh: Mesh, transforms: Array, color: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()): mm.set_instance_transform(i,transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material(color)
	add_child(node)

func _mesh_from_scene(path: String) -> Mesh:
	if authored_mesh_cache.has(path): return authored_mesh_cache[path]
	var root: Node
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed: root = packed.instantiate()
	if root == null and FileAccess.file_exists(path):
		# Also allow inspecting freshly authored GLBs before an editor import.
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(ProjectSettings.globalize_path(path),state) == OK:
			root = document.generate_scene(state)
	if root == null: return null
	var nodes:=root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D: nodes.push_front(root)
	if nodes.is_empty():
		root.free(); return null
	var result: Mesh=nodes[0].mesh.duplicate()
	root.free()
	authored_mesh_cache[path]=result
	return result

func set_tree_wind(value: Vector2) -> void:
	tree_wind = value
	for leaves in foliage_materials:
		leaves.set_shader_parameter("course_wind", value)

func _woodland_mesh(path: String) -> Mesh:
	var mesh := _mesh_from_scene(path)
	if mesh == null: return null
	# Bark retains its authored material. The cutout sprays also receive the hole's wind.
	for i in range(mesh.get_surface_count()):
		var authored := mesh.surface_get_material(i) as StandardMaterial3D
		if authored == null or not authored.resource_name.begins_with("Foliage"): continue
		var leaves := ShaderMaterial.new()
		leaves.shader = preload("res://game/woodland_foliage.gdshader")
		leaves.set_shader_parameter("leaf_spray", authored.albedo_texture)
		leaves.set_shader_parameter("course_wind", tree_wind)
		mesh.surface_set_material(i, leaves)
		foliage_materials.append(leaves)
	return mesh

func _instances_authored(mesh: Mesh, poses: Array, surface: Material=null) -> void:
	if poses.is_empty(): return
	# Local bounds let frustum culling and imported mesh LODs work along a long fairway.
	var center := Vector3.ZERO
	for pose: Transform3D in poses:
		center += pose.origin
	center /= poses.size()
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = poses.size()
	for i in range(poses.size()):
		var pose: Transform3D = poses[i]
		pose.origin -= center
		instances.set_instance_transform(i, pose)
	var grove := MultiMeshInstance3D.new()
	grove.multimesh = instances
	grove.material_override = surface
	grove.position = center
	grove.lod_bias = 0.8
	add_child(grove)

func _build_authored_trees() -> bool:
	var species: Array[Mesh] = [
		_woodland_mesh("res://game/assets/models/tree_pine_a.glb"),
		_woodland_mesh("res://game/assets/models/tree_broadleaf_a.glb"),
		_woodland_mesh("res://game/assets/models/tree_birch.glb"),
		_woodland_mesh("res://game/assets/models/tree_mature_pine.glb")
	]
	if species.has(null): return false
	var groves := {}
	# Shape the tree line along the mowing edge, with a denser wall of taller
	# pines on the closing tee and pockets of hardwoods behind the greens.
	var count := 154 + int(length_m / 7.0)
	for i in range(count):
		var side := 1.0 if i%2 else -1.0
		var z := rng.randf_range(-length_m-65,48)
		var offset := rng.randf_range(43,148)
		var close_pines := false
		if i < 76:
			z = -length_m*(i + rng.randf_range(0.0,1.0))/76.0
			offset = fairway_width(z) + rng.randf_range(9.0,25.0)
			if hole_index in [6,9,12,17] or (hole_index==10 and side>0):
				offset -= 3.0
				close_pines = true
			if hole_index==17 and z > -155:
				offset = 12.0 + absf(z)*0.043 + rng.randf_range(0,4.0)
		elif i < 104:
			z = -length_m - rng.randf_range(30,56)
			offset = rng.randf_range(1,61)
		var x := center_x(z)+side*offset
		if absf(x)>152.0 or Vector2(x,z).distance_to(green_center)<28.0: continue
		if hole_index in [8,17] and absf(x-green_center.x-12)<24.0 and z < -length_m-33: continue
		var near_bridge := false
		for b in bridges:
			var mid := Vector2(b.x,b.y)
			var half := Vector2(b.z,b.w)
			var path := Geometry2D.get_closest_point_to_segment(Vector2(x,z),mid-half,mid+half)
			if path.distance_to(Vector2(x,z))<6.0: near_bridge=true
		if near_bridge: continue
		# Leave room for roots and their bank between trunk and waterline.
		if not creek_points.is_empty() and creek_distance(Vector2(x,z))<3.0: continue
		var on_shore := false
		for lake: Vector4 in ponds:
			if in_ellipse(Vector3(x,0,z),lake+Vector4(0,0,3,3)): on_shore=true
		if on_shore: continue
		var p:=ground_point(x,z)
		if lie_at(p) not in ["SECOND CUT","FIRST CUT"]: continue
		var h := rng.randf_range(19.0 if close_pines else 14.0,28.0)
		trees.append(Vector3(x,p.y+h*0.5,z))
		var s: float=h/16.0
		var basis:=Basis().rotated(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(s*rng.randf_range(0.86,1.08),s,s*rng.randf_range(0.86,1.08)))
		var kind := 0
		if close_pines: kind = 3 if i%3 else 0
		elif i % 3 == 0: kind = 1
		elif i % 7 == 0: kind = 2
		elif i % 5 in [1, 2]: kind = 3
		var key := Vector3i(kind, i % 2, floori(z / 120.0))
		if not groves.has(key): groves[key] = []
		groves[key].append(Transform3D(basis,p))
	for key: Vector3i in groves:
		_instances_authored(species[key.x], groves[key])
	return true

func _build_distant_woodland() -> void:
	# The heightfield continues past the playing boundary on all four sides. Place
	# these distant silhouettes in that margin so they stay grounded on flyovers.
	var border_rng := RandomNumberGenerator.new()
	border_rng.seed = 15451 + hole_index * 229
	var poses: Array[Transform3D] = []
	var atlas_data: Array[Color] = []
	for layer in range(2):
		for side in range(4):
			var lateral := side < 2
			var end := 47.0 if lateral else 166.0
			var along := -length_m - 76.0 if lateral else -166.0
			while along < end:
				var depth := border_rng.randf_range(0.0, 4.5) + layer * 9.5
				var x := along
				var z := 47.0 + depth if side == 2 else -length_m - 68.0 - depth
				if lateral:
					x = (158.5 + depth) * (-1.0 if side == 0 else 1.0)
					z = along
				var height := border_rng.randf_range(13.0, 23.0) + 4.0 * layer
				if border_rng.randf() < 0.15:
					height *= 0.62
				var width := height * border_rng.randf_range(0.84, 1.24)
				var position := Vector3(x, base_height_at(x,z) + height * 0.47, z)
				poses.append(Transform3D(Basis.from_scale(Vector3(width,height,1.0)), position))
				var species := border_rng.randi_range(0,3)
				atlas_data.append(Color(species / 3.0, border_rng.randf(), layer, border_rng.randf()))
				along += border_rng.randf_range(5.0, 9.6)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = QuadMesh.new()
	instances.instance_count = poses.size()
	for i in range(poses.size()):
		instances.set_instance_transform(i, poses[i])
		instances.set_instance_custom_data(i, atlas_data[i])
	var material_edge := ShaderMaterial.new()
	material_edge.shader = preload("res://game/distant_woodland.gdshader")
	material_edge.set_shader_parameter("elevations", preload("res://game/assets/models/woodland/WoodlandEdge.png"))
	var border := MultiMeshInstance3D.new()
	border.name = "DistantWoodland"
	border.multimesh = instances
	border.material_override = material_edge
	border.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(border)

func _build_trees() -> void:
	if _build_authored_trees(): return
	var trunks: Array = []
	var pine_foliage: Array = [[],[],[],[]]
	var broad_foliage: Array = [[],[],[],[]]
	var branches: Array = []
	for i in range(200):
		var z: float = rng.randf_range(-length_m-65,48)
		var x: float = center_x(z) + (1 if i%2 else -1)*rng.randf_range(39,155)
		var p := ground_point(x,z)
		if lie_at(p) == "WATER" or Vector2(x-pin.x,z-pin.z).length()<32: continue
		var h: float = rng.randf_range(14,27)
		trees.append(Vector3(x,p.y+h*0.5,z))
		trunks.append(Transform3D(Basis().scaled(Vector3(0.7,h,0.7)),p+Vector3(0,h*0.5,0)))
		# Branching pines and broadleaf crowns replace the old two-cone trees.
		var pine: bool=i%3!=0
		for j in range(6):
			var a: float=j*2.399+rng.randf_range(-0.3,0.3)
			var tier: float=float(j)/6.0
			var reach: float=(1.0-tier*0.65)*h*(0.23 if pine else 0.30)
			var tip: Vector3=p+Vector3(cos(a)*reach,h*(0.48+tier*0.50),sin(a)*reach)
			var start: Vector3=p+Vector3(0,h*(0.45+tier*0.48),0)
			var axis: Vector3=(tip-start).normalized()
			var basis:=Basis(Vector3.UP.cross(axis).normalized(),axis,Vector3.ZERO)
			basis.z=basis.x.cross(basis.y).normalized()
			branches.append(Transform3D(basis.scaled_local(Vector3(0.18,tip.distance_to(start),0.18)),(tip+start)*0.5))
			var size: float=rng.randf_range(2.25,3.45)*(1.0-tier*0.45)
			if pine:
				# Directional needle sprays create air gaps and a recognizable pine silhouette.
				pine_foliage[(i+j)%4].append(Transform3D(Basis().rotated(Vector3.UP,a).scaled(Vector3(size*1.30,size*0.82,size*0.72)),tip))
			else:
				# Broadleaf crowns stay faceted and irregular, with branches visible between masses.
				broad_foliage[(i+j)%4].append(Transform3D(Basis().rotated(Vector3.UP,a).rotated(Vector3.RIGHT,rng.randf_range(-0.22,0.22)).scaled(Vector3(size*1.50,size*1.05,size*1.18)),tip))
	var trunk := CylinderMesh.new()
	trunk.height=1; trunk.top_radius=0.28; trunk.bottom_radius=0.5; trunk.radial_segments=8
	var crown := SphereMesh.new()
	crown.radius=1; crown.height=2; crown.radial_segments=8; crown.rings=4
	var needles := CylinderMesh.new()
	needles.height=2; needles.bottom_radius=1; needles.top_radius=0.08; needles.radial_segments=7; needles.rings=1
	_instances(trunk,trunks,Color("665745"))
	_instances(trunk,branches,Color("665745"))
	for i in range(4):
		var leaf_color: Color=[Color("173f30"),Color("295a37"),Color("42723e"),Color("5a8247")][i]
		_instances(needles,pine_foliage[i],leaf_color)
		_instances(crown,broad_foliage[i],leaf_color)

func _build_landscape() -> void:
	# Real slopes and spurs keep their parallax when the ball camera climbs.
	var noise := FastNoiseLite.new()
	noise.seed = 377
	noise.frequency = 0.0031
	noise.fractal_octaves = 4
	var base_radius := 225.0 + length_m * 0.50
	const SPOKES := 384
	const BANDS := 13
	for layer in range(3):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var radius := base_radius + 195.0 * layer
		for spoke in range(SPOKES):
			var angle := TAU * spoke / SPOKES
			var direction := Vector2(cos(angle), sin(angle))
			var point := direction * radius
			var peak := 11.0 + layer * 8.0 + noise.get_noise_2dv(point) * (12.0 + 6.0 * layer)
			for band in range(BANDS):
				var depth := band / float(BANDS - 1)
				var bend := noise.get_noise_2dv(point * 3.3 + Vector2(depth * 70.0, 0.0))
				var run := 128.0 + bend * 55.0
				var planar := direction * (radius - (1.0 - depth) * run)
				var folds := noise.get_noise_2dv(planar * 6.5)
				var altitude := lerpf(-60.0, peak, depth) + sin(depth * PI) * (bend * 8.0 + folds * 7.0)
				altitude += noise.get_noise_2dv(planar * 17.0) * 3.3 * depth
				st.add_vertex(Vector3(planar.x, altitude, planar.y - length_m * 0.5))
		for spoke in range(SPOKES):
			var next := ((spoke + 1) % SPOKES) * BANDS
			for band in range(BANDS - 1):
				var start := spoke * BANDS + band
				for index in [start, start + 1, next + band, next + band, start + 1, next + band + 1]:
					st.add_index(index)
		st.generate_normals()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game/ridgeline.gdshader")
		mat.set_shader_parameter("distance_layer", float(layer))
		mat.set_shader_parameter("canopy_grain", preload("res://game/assets/landscape/turf-grain.jpg"))
		var hills := mesh_node(st.commit(), mat, Vector3.ZERO)
		hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _understory_mesh(path: String) -> Mesh:
	var plant := _mesh_from_scene(path)
	# The GLB paint carries both foliage and flower colors on one opaque surface.
	if plant != null:
		var tint := plant.surface_get_material(0) as StandardMaterial3D
		tint.vertex_color_use_as_albedo = true
	return plant

func _build_details() -> void:
	var plants_rng := RandomNumberGenerator.new()
	plants_rng.seed = 73147 + hole_index * 607
	var sedge := _understory_mesh("res://game/assets/models/rough_sedge.glb")
	var fern := _understory_mesh("res://game/assets/models/woodland_fern.glb")
	var grass_beds := {}
	# Sedge grows in drifts at the mowing edge. Breaking the beds into strips
	# lets the renderer discard the rough behind the player's camera.
	for drift in range(170):
		var z := plants_rng.randf_range(-length_m - 36.0, 30.0)
		var side := -1.0 if drift % 2 == 0 else 1.0
		var x := center_x(z) + side * (fairway_width(z) + plants_rng.randf_range(8.0, 26.0))
		var key := Vector2i(drift % 2, floori(z / 140.0))
		for tuft in range(plants_rng.randi_range(4, 9)):
			var pos := ground_point(x + plants_rng.randf_range(-2.8, 2.8), z + plants_rng.randf_range(-4.4, 4.4), -0.035)
			if lie_at(pos) != "SECOND CUT" or pos.distance_to(pin) < 24.0: continue
			var size := plants_rng.randf_range(0.32, 0.76)
			var axes := Basis(Vector3.UP, plants_rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size)
			if not grass_beds.has(key): grass_beds[key] = []
			grass_beds[key].append(Transform3D(axes, pos))
	for bed in grass_beds.values():
		_instances_authored(sedge, bed)

	var fern_beds := {}
	# The fern colonies follow the same trunks used for rendering and ball deflection.
	for tree_index in range(0, trees.size(), 5):
		var trunk: Vector3 = trees[tree_index]
		var key := Vector2i(int(trunk.x < center_x(trunk.z)), floori(trunk.z / 140.0))
		var heading := plants_rng.randf_range(0.0, TAU)
		for clump in range(plants_rng.randi_range(2, 4)):
			var offset := Vector2.from_angle(heading + clump * 0.52) * plants_rng.randf_range(2.4, 5.5)
			var pos := ground_point(trunk.x + offset.x, trunk.z + offset.y, -0.045)
			if lie_at(pos) != "SECOND CUT" or pos.distance_to(pin) < 21.0: continue
			var size := plants_rng.randf_range(0.78, 1.56)
			var axes := Basis(Vector3.UP, plants_rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size)
			if not fern_beds.has(key): fern_beds[key] = []
			fern_beds[key].append(Transform3D(axes, pos))
	for bed in fern_beds.values():
		_instances_authored(fern, bed)
	var sign := mesh_node(_mesh_from_scene("res://game/assets/models/tee_sign.glb"), null, ground_point(tee.x - 7.4, tee.z - 1.8))
	sign.rotation.y = 0.32
	var hole_name := Label3D.new()
	hole_name.text = Data.HOLES[hole_index][0]
	hole_name.font = preload("res://game/assets/fonts/LibreBaskerville.ttf")
	hole_name.font_size = 44
	hole_name.pixel_size = 0.00345 * minf(1.0, 13.0/hole_name.text.length())
	hole_name.outline_size = 0
	hole_name.position = Vector3(0, 1.13, 0.091)
	hole_name.modulate = Color("f4e8d0")
	sign.add_child(hole_name)
	var par := Label3D.new()
	par.text = "HOLE %02d   /   PAR %d" % [hole_index + 1, Data.HOLES[hole_index][1]]
	par.font = preload("res://game/assets/fonts/NotoSans-Bold-Latin.ttf")
	par.font_size = 38
	par.pixel_size = 0.0021
	par.outline_size = 0
	par.position = Vector3(0, 0.918, 0.091)
	par.modulate = Color("e2c894")
	sign.add_child(par)
	cylinder(ground_point(tee.x+8,tee.z+3,0.6),0.06,1.2,Color("344d43"))
	sphere(ground_point(tee.x+8,tee.z+3,1.3),0.22,Color("dfc47f"))
	for y in [0.5,1.0]:
		var plank:=BoxMesh.new(); plank.size=Vector3(2.5,0.15,0.5)
		mesh_node(plank,material(Color("a18a60")),ground_point(tee.x-11,tee.z+5,y))
	for x in [-12,-10]: cylinder(ground_point(tee.x+x,tee.z+5,0.25),0.07,0.5,Color("354f43"))

func _build_flowers() -> void:
	var plants_rng := RandomNumberGenerator.new()
	plants_rng.seed = 28463 + hole_index * 617
	var colors := ["azalea_bank", "azalea_bank_crimson", "azalea_bank_white"]
	var beds := [[],[],[]]
	# Drift centres sit behind the sand on each green. Each contour carries a
	# different ribbon of colour, with the fullest spring display at Amen Corner.
	var amen := hole_index in [11,12]
	var drifts := 9 if amen else (5 if hole_index in [1,5,7,10,15,17] else 3)
	var palette := [1,0,2,0,1,0,2,0]
	for drift in drifts:
		var x := lerpf(-36.0,36.0,float(drift)/(drifts-1)) + plants_rng.randf_range(-2.0,2.0)
		var z := -27.0 + x*x*0.009 + plants_rng.randf_range(-3.5,3.5)
		if amen:
			# Extend pockets toward the outer shoulders and step the rows back
			# and up the hillside, leaving a clear sightline to the two rear traps.
			if drift in [0,8]: z += 7.5
			if drift in [1,5,6]: z -= 3.0
		if hole_index==15: z -= 8.0
		if hole_index==14: z += 6.0
		var direction := Vector2(1.0,x*0.018).normalized()
		var center := green_center + Vector2(x,z)
		var hue: int = palette[(drift+hole_index)%palette.size()]
		for shrub in (9 if amen else 6):
			var depth := floori(shrub / 4.0)
			var along := (shrub%4 - 1.5) * 2.9 + depth * 1.38
			var patch := center + direction*along + direction.orthogonal()*(depth*2.22 + plants_rng.randf_range(-1.05,1.05))
			var pos := ground_point(patch.x,patch.y,-0.08)
			if lie_at(pos)!="SECOND CUT" or absf(pos.x)>154.0: continue
			var size := plants_rng.randf_range(0.92,1.51) + depth*0.25
			var scale_xyz := Vector3(size, size*plants_rng.randf_range(0.85,1.21),size)
			var axes := Basis(Vector3.UP, -direction.angle()+plants_rng.randf_range(-0.38,0.38)).scaled(scale_xyz)
			var paint := (hue+1)%3 if amen and depth>0 and shrub%3==0 else hue
			beds[paint].append(Transform3D(axes,pos))
	var flowers := ShaderMaterial.new()
	flowers.shader = preload("res://game/azalea.gdshader")
	flowers.set_shader_parameter("leaf_detail",preload("res://game/assets/models/woodland/OakSpray.png"))
	for shade in colors.size():
		var bank := _understory_mesh("res://game/assets/models/%s.glb"%colors[shade])
		_instances_authored(bank,beds[shade],flowers)

func _build_clubhouse() -> void:
	if hole_index not in [0,8,9,17]: return
	var building := _mesh_from_scene("res://game/assets/models/magnolia_clubhouse.glb")
	if building == null: return
	for surface in range(building.get_surface_count()):
		var finish := building.surface_get_material(surface) as StandardMaterial3D
		finish.vertex_color_use_as_albedo = true
	var position_xz := Vector2(-68,22) if hole_index in [0,9] else green_center+Vector2(12,-52)
	var clubhouse := mesh_node(building,null,ground_point(position_xz.x,position_xz.y,-0.25))
	clubhouse.name = "MagnoliaClubhouse"
