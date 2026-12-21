extends Node3D

const Data = preload("res://game/data.gd")
const BALL_GROUND_CLEARANCE := 0.22
const PEG_HEIGHT := 0.043
const TEE_CLEARANCE := BALL_GROUND_CLEARANCE + PEG_HEIGHT
const CUP_RADIUS := 0.24
const CUP_DEPTH := 0.36
const CourseMap = preload("res://game/course_map.gd")
var mapped: CourseMap
var course_id := "magnolia"
var course_index := 0
var buildings: Array = []
var boards: Array[MeshInstance3D] = []
var walls: Array = []
const Layouts=preload("res://game/layouts.gd")
var green_center := Vector2.ZERO
var green_bounds := Rect2()
var bridges: Array[Vector4] = []
var deck_ends: Array[Vector2] = []
var hole_index: int = 0
var length_m: float = 400.0
var pin: Vector3
var tee: Vector3
var trees: Array = []
var rng := RandomNumberGenerator.new()
var terrain_mesh: MeshInstance3D
var pin_flag: MeshInstance3D
var other_flag: MeshInstance3D
var authored_mesh_cache: Dictionary={}
var tree_wind := Vector2.ZERO
var foliage_materials: Array[ShaderMaterial] = []
var layout: Dictionary
var _route: Array
var _tee_height := 0.0

func center_x(z: float) -> float:
	return Layouts.profile(_route,-z/length_m)

func terrain_height_at(x: float, z: float) -> float:
	var base := mapped.height_at(x,z)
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
	if in_ellipse(p,Vector4(tee.x,tee.z,8,5)): return "TEE"
	for building in buildings:
		var d: Vector2 = (Vector2(p.x,p.z)-building[0]).rotated(building[2]).abs()
		if d.x < building[1].x and d.y < building[1].y: return "OUT OF BOUNDS"
	return mapped.lie_at(Vector2(p.x,p.z))

func fairway_width(z: float) -> float:
	return Layouts.profile(layout.w,-z/length_m)

func material(color: Color, roughness: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _configure_turf(mat: ShaderMaterial) -> void:
	mapped.configure_context(mat)
	mat.set_shader_parameter("course_mask",mapped.texture)
	mat.set_shader_parameter("edge_radius",CourseMap.CourseMask.EDGE_RADIUS)
	mat.set_shader_parameter("map_extent",mapped.extent)
	mat.set_shader_parameter("links",course_id == "st_andrews")
	mat.set_shader_parameter("sandhills",mapped.native_sand)
	mat.set_shader_parameter("pacific",course_id in ["pebble_beach","torrey_south"])
	mat.set_shader_parameter("bluffs",course_id == "torrey_south")
	mat.set_shader_parameter("altitude",mapped.plan.terrain[3])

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

func build(index: int, tees: int=0, selected: int=0, alternate_pin: bool=false) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	hole_index = index
	course_index = selected
	course_id = Data.COURSES[course_index].id
	rng.seed = 87021 + index * 341 + selected * 9987
	mapped = null
	other_flag = null
	# Foliage materials belong to the shared mesh cache, across holes.
	buildings.clear()
	boards.clear()
	walls.clear()
	trees.clear()
	bridges.clear()
	deck_ends.clear()
	mapped = CourseMap.new(course_id,index,Data.hole_yards(index,0,selected),alternate_pin)
	layout = mapped.plan
	length_m = mapped.length_m
	_route = layout.get("member_x",layout.x) if tees==1 else layout.x
	green_center = Vector2(0,-length_m)
	green_bounds = mapped.green_bounds
	for b in layout.get("bridges",[]):
		bridges.append(Vector4(b[0],b[1]-length_m,b[2],b[3]))
	var tee_z: float = -layout.advance if tees==1 else 0.0
	tee = Vector3(center_x(tee_z),0,tee_z)
	_tee_height = mapped.height_at(tee.x,tee.z)
	tee.y = _tee_height+TEE_CLEARANCE
	pin = ground_point(mapped.cup.x,mapped.cup.y,0.1)
	if course_id not in ["pebble_beach","torrey_south"]:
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
	# Dense-looking groves, batched into MultiMeshes for modest draw-call cost.
	if course_id != "st_andrews":
		_build_trees()
		_shade_woodland_floor()
	if not layout.woodland.is_empty():
		_build_mapped_woodland()
	if course_id == "magnolia":
		_build_flowers()
		_build_clubhouse()
		preload("res://game/augusta_boards.gd").build(self)
	preload("res://game/course_scenery.gd").new().build(self)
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
	# Replace the four cells around the nearest grid point with turf meeting
	# the circular opening. Even a pin on a cell corner has room on all sides.
	var spacing := Vector2(step,-step)
	var center := Vector2i(((mapped.cup-CourseMap.ORIGIN)/spacing).round())
	for zi in range(nz):
		for xi in range(nx):
			if (zi==center.y or zi==center.y-1) and (xi==center.x or xi==center.x-1): continue
			var a: int=zi*(nx+1)+xi
			for index in [a,a+nx+1,a+1,a+1,a+nx+1,a+nx+2]: st.add_index(index)
	_build_cup(st,center,spacing,nx+1,heights.size())
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://game/course_surface.gdshader")
	mat.set_shader_parameter("turf_grain", preload("res://game/assets/landscape/turf-grain.jpg"))
	mat.set_shader_parameter("pine_straw", preload("res://game/assets/landscape/pine-straw.png"))
	mat.set_shader_parameter("hole_length",length_m)
	mat.set_shader_parameter("route_x",PackedFloat32Array(layout.x))
	mat.set_shader_parameter("route_width",PackedFloat32Array(layout.w))
	mat.set_shader_parameter("tee_area",Vector4(tee.x,tee.z,8,5))
	_configure_turf(mat)
	terrain_mesh=mesh_node(st.commit(),mat,Vector3.ZERO)
	terrain_mesh.name="ContinuousPlayingSurface"
	# The sun clears these shallow slopes. Tree, player and flag shadows still land here.
	terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_cup(ground: SurfaceTool, center: Vector2i, spacing: Vector2, stride: int, first: int) -> void:
	# Join each edge of the patch to an arc. Share the outer grid indices and
	# the exact lip positions so there are no seams, even on a sloped green.
	const SEGMENTS := 12
	var border := [Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),
		Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0)]
	var lip := PackedVector3Array()
	var origin := ground_point(pin.x,pin.z)
	var grade := mapped.cup_grade
	ground.set_normal(Vector3(-grade.x,1,-grade.y).normalized())
	for edge in border.size():
		var a: Vector2i = center+border[edge]
		var b: Vector2i = center+border[(edge+1)%border.size()]
		var from := (CourseMap.ORIGIN+Vector2(a)*spacing-mapped.cup).normalized()
		var to := (CourseMap.ORIGIN+Vector2(b)*spacing-mapped.cup).normalized()
		var ia := a.y*stride+a.x
		var ib := b.y*stride+b.x
		for i in SEGMENTS:
			var p := from.slerp(to,float(i)/SEGMENTS)*CUP_RADIUS
			var v := Vector3(p.x,grade.dot(p),p.y)
			var j := lip.size()
			lip.append(v)
			ground.add_vertex(origin+v)
			if i == SEGMENTS/2:
				for index in [ia,first+j,ib]: ground.add_index(index)
			ground.add_index(ia if i < SEGMENTS/2 else ib)
			ground.add_index(first+j)
			ground.add_index(first+(j+1)%(border.size()*SEGMENTS))

	# The cut sod, soil and recessed liner darken with depth. Keep the
	# opening uncapped so the near wall of turf occludes a falling ball.
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var depths := [0.0,0.014,0.018,0.066,0.070,0.084,0.16,CUP_DEPTH]
	var colors := ["60733f","344323","795339","453128","e3e1cf","a2ada8","414f4d","101a1a"]
	var count := lip.size()
	for row in depths.size():
		wall.set_color(Color(colors[row]))
		for i in count:
			var v := lip[i]
			wall.set_normal(Vector3(-v.x,0,-v.z).normalized())
			wall.add_vertex(v-Vector3.UP*depths[row])
			var a := row*count+i
			var b := row*count+(i+1)%count
			if row+1 < depths.size():
				for index in [a,a+count,b,b,a+count,b+count]: wall.add_index(index)
			else:
				for index in [count*depths.size(),b,a]: wall.add_index(index)
	wall.set_normal(Vector3.UP)
	wall.set_color(Color("070e0d"))
	wall.add_vertex(Vector3.DOWN*CUP_DEPTH)
	var liner := StandardMaterial3D.new()
	liner.vertex_color_use_as_albedo = true
	liner.vertex_color_is_srgb = true
	liner.roughness = 1.0
	var cup := mesh_node(wall.commit(),liner,origin)
	cup.name = "Cup"
	cup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	pin_flag = _flag_at(pin,hole_index)
	if layout.has("other_flag"):
		var at := green_center + Vector2(layout.other_flag[0],layout.other_flag[1])
		other_flag = _flag_at(ground_point(at.x,at.y,0.1),16-hole_index)
		other_flag.name = "OtherFlag"

func _flag_at(base: Vector3, number: int) -> MeshInstance3D:
	var panel := PlaneMesh.new()
	panel.orientation = PlaneMesh.FACE_Z
	panel.size = Vector2(1.55, 0.91)
	panel.center_offset = Vector3(0.78, -0.46, 0)
	panel.subdivide_width = 13
	panel.subdivide_depth = 4
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://game/pin_flag.gdshader")
	if course_id == "magnolia":
		cloth.set_shader_parameter("flag_color",Color("ffdc26"))
	elif course_id == "st_andrews":
		cloth.set_shader_parameter("flag_color",Color("fffbed") if number < 9 else Color("ec3721"))
	var flag := mesh_node(panel, cloth, base + Vector3.UP * 4.38)
	flag.extra_cull_margin = 0.55
	var pole_color := Color("ffd72c") if course_id=="magnolia" else Color("f7eed6")
	cylinder(Vector3.DOWN*(2.23+CUP_DEPTH*0.5),0.047,4.5+CUP_DEPTH,pole_color,-1.0,flag)
	return flag

func set_flag_visible(show_pin: bool) -> void:
	if is_instance_valid(pin_flag): pin_flag.visible = show_pin

func set_flag_wind(value: Vector2) -> void:
	if is_instance_valid(pin_flag):
		pin_flag.rotation.y = -value.angle()
		pin_flag.material_override.set_shader_parameter("wind_speed", value.length())
	if is_instance_valid(other_flag):
		other_flag.rotation.y = -value.angle()
		other_flag.material_override.set_shader_parameter("wind_speed", value.length())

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

func _build_surveyed_trees(species: Array[Mesh]) -> void:
	# Canopy peaks are estimates of trunk locations. Use the same accepted
	# trees and crown heights for collisions, ground shading and the book.
	var stands := {}
	var points: Array = mapped.plan.trees
	for i in range(0,points.size(),3):
		var x: float = points[i]*0.1
		var z: float = points[i+1]*0.1-length_m
		var h: float = points[i+2]*0.1
		var p := ground_point(x,z)
		if lie_at(p) in ["WATER","GREEN","TEE"]: continue
		trees.append(Vector3(x,p.y+h*0.5,z))
		var kind := 1
		var spread := 1.0
		match course_id:
			"magnolia":
				kind = 1 if i%5==0 else (0 if i%2 else 3)
				spread = 0.88
			"pinehurst_2": kind = 3 if i%4 else 0
			"pebble_beach": spread = 1.45
			"torrey_south":
				kind = 0 if i%5 else 1
				spread = 1.28
			"sawgrass": kind = 1 if i%4 else 3
		var width := h/16.0*spread
		var basis := Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(width,h/16.0,width))
		var key := Vector3i(kind,floori(x/105.0),floori(z/120.0))
		if not stands.has(key): stands[key] = []
		stands[key].append(Transform3D(basis,p))
	# The live oak at the clubhouse has a broad, low crown. Use the
	# mapped trunk and the height of the corresponding LiDAR peak.
	if layout.has("oak"):
		var site := green_center + Vector2(layout.oak[0],layout.oak[1])
		var nearby := site.y >= -length_m-65 and site.y <= 45
		var y := height_at(site.x,site.y) if nearby else mapped.context_height(site)
		var trunk := Vector3(site.x,y,site.y)
		if nearby: trees.append(trunk + Vector3.UP*8.5)
		var oak := mesh_node(species[1],null,trunk)
		oak.scale = Vector3(2.35,1.06,2.35)
		oak.name = "ClubhouseOak"
	for key: Vector3i in stands:
		_instances_authored(species[key.x],stands[key])

func _build_authored_trees() -> bool:
	var species: Array[Mesh] = [
		_woodland_mesh("res://game/assets/models/tree_pine_a.glb"),
		_woodland_mesh("res://game/assets/models/tree_broadleaf_a.glb"),
		_woodland_mesh("res://game/assets/models/tree_birch.glb"),
		_woodland_mesh("res://game/assets/models/tree_mature_pine.glb")
	]
	if species.has(null): return false
	_build_surveyed_trees(species)
	return true

func _build_mapped_woodland() -> void:
	var poses: Array[Transform3D] = []
	var atlas_data: Array[Color] = []
	var points: Array = layout.woodland
	for i in range(0,points.size(),3):
		var p := Vector2(points[i],points[i+1]-length_m)
		var height: float = points[i+2]
		var width := height*1.12
		var distance := maxf(absf(p.x)-175.0,maxf(p.y-65.0,-length_m-95.0-p.y))
		if distance<0.0 and mapped.lie_at(p)=="WATER": continue
		var base := mapped.context_height(p) if distance>=0 else terrain_height_at(p.x,p.y)
		var position := Vector3(p.x,base+height*0.44,p.y)
		poses.append(Transform3D(Basis.from_scale(Vector3(width,height,1.0)),position))
		var species := rng.randi_range(0,3)
		atlas_data.append(Color(species/3.0,rng.randf(),smoothstep(0,210,distance),rng.randf()))
	_place_woodland(poses,atlas_data)

func _place_woodland(poses: Array[Transform3D],atlas_data: Array[Color]) -> void:
	if poses.is_empty(): return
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
	var sandy := course_id == "pinehurst_2"
	var links := course_id == "st_andrews"
	for drift in range(285 if sandy or links else 170):
		var z := plants_rng.randf_range(-length_m - 36.0, 30.0)
		var side := -1.0 if drift % 2 == 0 else 1.0
		var x := center_x(z) + side * (fairway_width(z) + plants_rng.randf_range(0.5 if sandy else 8.0, 26.0))
		var key := Vector2i(drift % 2, floori(z / 140.0))
		for tuft in range(plants_rng.randi_range(4, 9)):
			var pos := ground_point(x + plants_rng.randf_range(-2.8, 2.8), z + plants_rng.randf_range(-4.4, 4.4), -0.035)
			if lie_at(pos) not in ["SECOND CUT","NATIVE SAND"] or pos.distance_to(pin) < (14.0 if sandy else 24.0): continue
			var size := plants_rng.randf_range(0.32, 0.76)
			if sandy or links: size *= 1.85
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
	var offset := 6.1 if course_id == "pebble_beach" and hole_index == 17 else 7.4
	var sign := mesh_node(_mesh_from_scene("res://game/assets/models/tee_sign.glb"), null, ground_point(tee.x - offset, tee.z - 1.8))
	sign.rotation.y = 0.32
	var hole_name := Label3D.new()
	hole_name.text = Data.holes(course_index)[hole_index][0]
	hole_name.font = preload("res://game/assets/fonts/LibreBaskerville.ttf")
	hole_name.font_size = 44
	hole_name.pixel_size = 0.00345 * minf(1.0, 13.0/hole_name.text.length())
	hole_name.outline_size = 0
	hole_name.position = Vector3(0, 1.13, 0.091)
	hole_name.modulate = Color("f4e8d0")
	sign.add_child(hole_name)
	var par := Label3D.new()
	par.text = "HOLE %02d   /   PAR %d" % [hole_index + 1, Data.holes(course_index)[hole_index][1]]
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
	if not layout.has("clubhouse"): return
	var building := _mesh_from_scene("res://game/assets/models/magnolia_clubhouse.glb")
	if building == null: return
	for surface in range(building.get_surface_count()):
		var finish := building.surface_get_material(surface) as StandardMaterial3D
		finish.vertex_color_use_as_albedo = true
	var face: Array = layout.clubhouse
	var at := green_center + Vector2(face[0],face[1])
	var floor_y := mapped.context_height(at) if face[1] < -95 or at.y > 65 else height_at(at.x,at.y)
	var clubhouse := mesh_node(building,null,Vector3(at.x,floor_y-0.3,at.y))
	clubhouse.rotation.y = face[2]
	clubhouse.name = "AugustaClubhouse"
	var size := building.get_aabb().size
	buildings.append([at,Vector2(size.x,size.z)*0.5,clubhouse.rotation.y])
