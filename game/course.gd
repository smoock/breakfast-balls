extends Node3D

const Data = preload("res://game/data.gd")
const TEE_CLEARANCE := 0.15
const PEG_HEIGHT := 0.043
const Layouts=preload("res://game/layouts.gd")
var green_radii:=Vector2(16,16)

func profile(values: Array,t: float) -> float:
	var at: float=clampf(t,0,1)*4
	var i: int=mini(3,int(at))
	return lerpf(values[i],values[i+1],smoothstep(0,1,at-i))
var hole_index: int = 0
var length_m: float = 400.0
var bend: float = 0.0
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

func creek_distance(p: Vector2) -> float:
	var distance: float=10000.0
	for i in range(1,creek_points.size()):
		var a: Vector2=creek_points[i-1]; var ab: Vector2=creek_points[i]-a
		var t: float=clampf((p-a).dot(ab)/ab.length_squared(),0,1)
		distance=minf(distance,p.distance_to(a+ab*t)-4.5)
	return distance

func center_x(z: float) -> float:
	return profile(Layouts.HOLES[hole_index].x,-z/length_m)

func base_height_at(x: float, z: float) -> float:
	var t: float = clampf(-z / length_m, 0.0, 1.0)
	var base: float = rise * smoothstep(0.0, 1.0, t)
	var green_z: float = -length_m
	var dist: float = Vector2(x - center_x(green_z), z - green_z).length()
	var hills: float = sin(z * 0.026 + hole_index) * 2.1 + sin(x * 0.041 + z * 0.018) * 1.4
	var slope: float = (x - center_x(green_z)) * 0.026 + (z - green_z) * 0.018
	return base + lerpf(slope, hills, smoothstep(24.0, 46.0, dist))

func height_at(x: float, z: float) -> float:
	var height: float=base_height_at(x,z)
	# Bunkers are true terrain bowls. The broad flat floor and steeper outer third
	# produce a visible face/lip while keeping ball physics on the same surface.
	var depression: float=0.0
	for e in bunkers:
		var q: float=sqrt(pow((x-e.x)/e.z,2.0)+pow((z-e.y)/e.w,2.0))
		if q<1.0:
			var bowl: float=1.0-smoothstep(0.48,1.0,q)
			depression=maxf(depression,1.15*bowl)
	height-=depression
	if not creek_points.is_empty():
		var distance: float=creek_distance(Vector2(x,z))
		height-=0.3*(1.0-smoothstep(-0.5,1.5,distance))
	# Level ponds with continuous banks; creek segments retain their downhill flow.
	for i in range(mini(ponds.size(),pond_levels.size())):
		var e: Vector4=ponds[i]
		var q: float=Vector2((x-e.x)/e.z,(z-e.y)/e.w).length()
		var bank: float=(q-1.0)*minf(e.z,e.w)
		if bank<4.0:
			var level: float=pond_levels[i]
			height=lerpf(height,level,1.0-smoothstep(0.0,4.0,bank))
	return height

func ground_point(x: float, z: float, offset: float = 0.0) -> Vector3:
	return Vector3(x, height_at(x, z) + offset, z)

func in_ellipse(p: Vector3, e: Vector4) -> bool:
	return pow((p.x - e.x) / e.z, 2.0) + pow((p.z - e.y) / e.w, 2.0) < 1.0

func lie_at(p: Vector3) -> String:
	if absf(p.x) > 155.0 or p.z > 45.0 or p.z < -length_m - 65.0: return "OUT OF BOUNDS"
	if creek_distance(Vector2(p.x,p.z))<0: return "WATER"
	for e in ponds:
		if in_ellipse(p, e): return "WATER"
	for e in bunkers:
		if in_ellipse(p, e): return "BUNKER"
	if in_ellipse(p,Vector4(pin.x,pin.z,green_radii.x,green_radii.y)): return "GREEN"
	if in_ellipse(p,Vector4(tee.x,tee.z,8,5)): return "TEE"
	if p.z < -15.0 and p.z > -length_m:
		var edge: float=absf(p.x-center_x(p.z))-fairway_width(p.z)
		if edge<0: return "FAIRWAY"
		if edge<7: return "FIRST CUT"
	return "SECOND CUT"

func fairway_width(z: float) -> float:
	return profile(Layouts.HOLES[hole_index].w,-z/length_m)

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
	var spec: Array = Data.HOLES[index]
	length_m = spec[2] * 0.9144
	bend = spec[3]
	rise = spec[4]
	# Clear the previous hole's hazards before sampling this hole's tee and pin.
	# Bunkers now affect height_at(), so stale ellipses would otherwise dent them.
	ponds.clear()
	pond_levels.clear()
	creek_points.clear()
	bunkers.clear()
	trees.clear()
	var tee_z: float=-Data.CLUB_TEE_ADVANCE[index]*0.9144 if tees==1 else 0.0
	tee = ground_point(center_x(tee_z),tee_z,TEE_CLEARANCE)
	pin = ground_point(center_x(-length_m), -length_m, 0.1)
	var layout: Dictionary=Layouts.HOLES[index]
	green_radii=Vector2(layout.g[0],layout.g[1])
	for e in layout.s: bunkers.append(Vector4(pin.x+e[0],pin.z+e[1],e[2],e[3]))
	for e in layout.f:
		var z: float=-length_m*e[0]
		bunkers.append(Vector4(center_x(z)+e[1],z,e[2],e[3]))
	for e in layout.get("water",[]): ponds.append(Vector4(pin.x+e[0],pin.z+e[1],e[2],e[3]))
	for e in ponds: pond_levels.append(base_height_at(e.x,e.y)-0.25)
	if layout.get("creek",false):
		for i in range(20):
			var z: float=-length_m*(0.28+i*0.032)
			var x: float=center_x(z)-fairway_width(z)-6
			creek_points.append(Vector2(x,z))
			ponds.append(Vector4(x,z,4.5,4.5))
	var backdrop:=PlaneMesh.new(); backdrop.size=Vector2(4000,4000)
	mesh_node(backdrop,material(Color("556d52")),Vector3(0,-24,-length_m*0.5)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_ground()
	var peg := cylinder(tee + Vector3.UP * (PEG_HEIGHT * 0.5 - TEE_CLEARANCE), 0.008, PEG_HEIGHT, Color("d4b898"), 0.025)
	peg.name = "TeePeg"
	var marker_mesh := _mesh_from_scene("res://game/assets/models/tee_marker.glb")
	for side in [-1, 1]:
		var marker := mesh_node(marker_mesh, null, ground_point(tee.x + side * 5.0, tee.z))
		marker.rotation.y = -side * 0.22
	_build_flag()
	cylinder(pin+Vector3(0,0.08,0),0.24,0.045,Color("153e2e"))
	# Dense-looking groves, batched into MultiMeshes for modest draw-call cost.
	_build_trees()
	_build_distant_woodland()
	_shade_woodland_floor()
	_build_flowers()
	_build_clubhouse()
	_build_landscape()
	_build_details()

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
			heights[zi*(nx+1)+xi]=height_at(-175.0+xi*step,65.0-zi*step)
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
	mat.set_shader_parameter("hole_length",length_m)
	mat.set_shader_parameter("route_x",PackedFloat32Array(Layouts.HOLES[hole_index].x))
	mat.set_shader_parameter("route_width",PackedFloat32Array(Layouts.HOLES[hole_index].w))
	mat.set_shader_parameter("tee_area",Vector4(tee.x,tee.z,8,5))
	mat.set_shader_parameter("green",Vector4(pin.x,pin.z,green_radii.x,green_radii.y))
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
		var radius := clampf(half_height * 0.61, 4.0, 9.5) / texel_size
		for y in range(maxi(0, floori(center.y-radius)), mini(height, ceili(center.y+radius)+1)):
			for x in range(maxi(0, floori(center.x-radius)), mini(width, ceili(center.x+radius)+1)):
				var distance := center.distance_to(Vector2(x + 0.5, y + 0.5)) / radius
				var cover := 1.0 - smoothstep(0.12, 1.0, distance)
				if cover > shade.get_pixel(x, y).r:
					shade.set_pixel(x, y, Color(cover, cover, cover))
	var mat := terrain_mesh.material_override as ShaderMaterial
	mat.set_shader_parameter("canopy_map", ImageTexture.create_from_image(shade))
	mat.set_shader_parameter("canopy_extent", Vector2(width, height) * texel_size)

func _build_flag() -> void:
	cylinder(pin + Vector3(0,2.2,0),0.047,4.4,Color("f7eed6"))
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

func _instances_authored(mesh: Mesh, poses: Array) -> void:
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
	for i in range(200):
		var z: float=rng.randf_range(-length_m-65,48)
		var x: float=center_x(z)+(1 if i%2 else -1)*rng.randf_range(39,155)
		var p:=ground_point(x,z)
		if lie_at(p)=="WATER" or Vector2(x-pin.x,z-pin.z).length()<32: continue
		var h: float=rng.randf_range(14,27)
		trees.append(Vector3(x,p.y+h*0.5,z))
		var s: float=h/16.0
		var basis:=Basis().rotated(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(s*rng.randf_range(0.86,1.08),s,s*rng.randf_range(0.86,1.08)))
		var kind := 0
		if i % 3 == 0: kind = 1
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
			var peak := 43.0 + layer * 34.0 + noise.get_noise_2dv(point) * (48.0 + 21.0 * layer)
			for band in range(BANDS):
				var depth := band / float(BANDS - 1)
				var bend := noise.get_noise_2dv(point * 3.3 + Vector2(depth * 70.0, 0.0))
				var run := 155.0 + bend * 90.0
				var planar := direction * (radius - (1.0 - depth) * run)
				var folds := noise.get_noise_2dv(planar * 6.5)
				var altitude := lerpf(-28.0, peak, depth) + sin(depth * PI) * (bend * 22.0 + folds * 18.0)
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
			if lie_at(pos) != "SECOND CUT" or pos.distance_to(pin) < 21.0: continue
			var size := plants_rng.randf_range(0.64, 1.22)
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
	hole_name.pixel_size = 0.00345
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
	var azalea := _understory_mesh("res://game/assets/models/flowering_azalea.glb")
	var plants_rng := RandomNumberGenerator.new()
	plants_rng.seed = 28463 + hole_index * 617
	var forms: Array[Transform3D] = []
	# Irregular groups just beyond the green, with gaps for the approach and hazards.
	for drift in range(11):
		var angle := lerpf(PI * 0.96, TAU * 1.02, drift / 10.0) + plants_rng.randf_range(-0.10, 0.10)
		var outward := Vector2.from_angle(angle)
		var tangent := outward.orthogonal()
		var center := Vector2(pin.x, pin.z) + outward * plants_rng.randf_range(26.0, 39.0)
		for shrub in range(plants_rng.randi_range(4, 7)):
			var patch := center + tangent * plants_rng.randf_range(-4.3, 4.3) + outward * plants_rng.randf_range(-1.6, 1.6)
			var pos := ground_point(patch.x, patch.y, -0.07)
			if lie_at(pos) != "SECOND CUT": continue
			var size := plants_rng.randf_range(0.94, 1.65)
			var axes := Basis(Vector3.UP, plants_rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size)
			forms.append(Transform3D(axes, pos))
	_instances_authored(azalea, forms)

func _build_clubhouse() -> void:
	var building := _mesh_from_scene("res://game/assets/models/magnolia_clubhouse.glb")
	if building == null: return
	for surface in range(building.get_surface_count()):
		var finish := building.surface_get_material(surface) as StandardMaterial3D
		finish.vertex_color_use_as_albedo = true
	var clubhouse := mesh_node(building, null, ground_point(-80, 14))
	clubhouse.name = "MagnoliaClubhouse"
