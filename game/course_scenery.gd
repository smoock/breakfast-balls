extends RefCounted
## Landmark meshes are authored in tools/build_course_landmarks.py. Positions
## are metres relative to the green in the same local frame as the survey.
var course: Node3D
var center: Vector2

func build(owner: Node3D) -> void:
	course = owner
	center = course.green_center
	_surroundings()
	match course.course_id:
		"st_andrews": _links()
		"pebble_beach","torrey_south": _pacific()
		"sawgrass": _bulkheads()
	if course.hole_index == 17: _clubhouses()

func _surroundings() -> void:
	# Follow the edge vertices of the playing mesh exactly. Successive rings
	# need fewer points, so the skyline adds only a few thousand triangles.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var near_z := 65.0
	var far_z := near_z-ceilf((course.length_m+160.0)/1.25)*1.25
	var corners := [Vector2(-175,near_z),Vector2(-175,far_z),Vector2(175,far_z),Vector2(175,near_z)]
	var offsets := [Vector2(-1,1),Vector2(-1,-1),Vector2(1,-1),Vector2(1,1)]
	var count := 0
	for side in 4:
		var next := (side+1)%4
		var prev := 0
		var segments := 0
		for depth in [0,7,16,28,44,64,91,125,168,221,285,359,445]:
			var a: Vector2 = corners[side]+offsets[side]*depth
			var b: Vector2 = corners[next]+offsets[next]*depth
			var n := roundi(a.distance_to(b)/(1.25 if depth==0 else maxf(8,depth*0.12)))
			for i in n+1:
				var p := a.lerp(b,i/float(n))
				var y: float = course.terrain_height_at(p.x,p.y) if depth==0 else course.mapped.context_height(p)
				st.add_vertex(Vector3(p.x,y,p.y))
			if depth:
				# Connect the two rows in order of distance along the shared side.
				var i := 0
				var j := 0
				while i<segments or j<n:
					st.add_index(prev+i)
					st.add_index(count+j)
					if j==n or (i<segments and (i+1)*n <= (j+1)*segments):
						i += 1
						st.add_index(prev+i)
					else:
						j += 1
						st.add_index(count+j)
			prev = count
			segments = n
			count += n+1
	st.generate_normals()
	var mat := course.terrain_mesh.material_override.duplicate() as ShaderMaterial
	mat.set_shader_parameter("surroundings",true)
	var terrain: MeshInstance3D = course.mesh_node(st.commit(),mat,Vector3.ZERO)
	terrain.name = "SurroundingTerrain"
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _landmark(kind: String,x: float,z: float,angle: float,scale: Vector3=Vector3.ONE) -> MeshInstance3D:
	var asset := kind if kind.begins_with("club_") else "links_"+kind
	var mesh: Mesh = course._understory_mesh("res://game/assets/models/%s.glb"%asset)
	var point: Vector3 = course.ground_point(x,center.y+z,-0.5)
	if z < -95.0:
		point.y = course.mapped.context_height(Vector2(x,point.z))-0.5
	var block: MeshInstance3D = course.mesh_node(mesh,null,point)
	block.name = kind.capitalize()
	block.rotation.y = deg_to_rad(angle)
	block.scale = scale
	var footprint := mesh.get_aabb().size*scale
	course.buildings.append([Vector2(point.x,point.z),Vector2(footprint.x,footprint.z)*0.5,block.rotation.y])
	return block

func _clubhouses() -> void:
	# Local footprints from the 18th green to the nearest course-facing wings.
	match course.course_id:
		"pinehurst_2":
			_landmark("club_pinehurst",3,-62,-7,Vector3(1.18,1.0,1.12))
		"sawgrass":
			_landmark("club_sawgrass",-5,-173,-9)
		"pebble_beach":
			_landmark("club_pebble",83,-76,-41,Vector3(1.46,1,1))
			_landmark("club_pebble",103,-4,-74)
		"torrey_south":
			_landmark("club_torrey",71,45,-82,Vector3(0.69,0.84,1))
			_landmark("club_torrey",106,-5,-109,Vector3(1.5,1.38,1))
			_landmark("club_torrey",38,-123,-5,Vector3(0.72,0.82,1))

func _links() -> void:
	# St Andrews' last two holes play past the Old Course Hotel and into town.
	match course.hole_index+1:
		1:
			_landmark("club",2,357,180)
			_landmark("grand",-56,363,178)
		17:
			for i in 5:
				_landmark("inn",71-i*14,187+i*36,-112,Vector3(1,0.86,1))
			var shed := _landmark("shed",-6.6,326,-19)
			var sign := Label3D.new()
			sign.font = preload("res://game/assets/fonts/LibreBaskerville.ttf")
			sign.text = "O L D   C O U R S E   H O T E L"
			sign.modulate = Color("f2d49b")
			sign.position = Vector3(0,1.98,4.88)
			sign.font_size = 60
			sign.pixel_size = 0.015
			sign.outline_size = 0
			shed.add_child(sign)
			for i in 4:
				_landmark("terrace",8+i*17,-85,-13)
			_road_wall()
		18:
			_landmark("club",-52,-38,5)
			_landmark("grand",15,-63,4)
			_landmark("inn",58,85,-86,Vector3(1.4,1,1.3))
			for i in 6:
				_landmark("terrace",41+i*1.4,-45+i*17,-86,Vector3(0.97,1.0+0.08*(i%3),1))
			for i in 5:
				_landmark("terrace",53+i*2,125+i*18,-85,Vector3(1,0.95-0.22*(i%2),1))
			for i in 5:
				_landmark("terrace",-12-i*18,-76,3,Vector3(1,0.78+0.18*(i%2),1))

func _road_wall() -> void:
	for line: Array in course.layout.walls:
		var a := center + Vector2(line[0],line[1])
		var b := center + Vector2(line[2],line[3])
		course.walls.append([a,b])
		var segments := ceili(a.distance_to(b)/3.0)
		var blocks: Array = []
		for i in segments:
			var p := a.lerp(b,(i+0.5)/segments)
			var scale := Vector3(a.distance_to(b)/segments+0.06,2.45,0.44)
			blocks.append(Transform3D(Basis(Vector3.UP,-(b-a).angle()).scaled_local(scale),
				course.ground_point(p.x,p.y,0.18)))
		course._instances(BoxMesh.new(),blocks,Color("8b806e"))

func _pacific() -> void:
	# Extend the water to the horizon. The playable shoreline still belongs
	# to the terrain mask, including the crossing on Pebble's eighth.
	var sea := PlaneMesh.new()
	sea.size = Vector2(5600,5600)
	var sea_y: float = -course.layout.terrain[3]-0.18
	# Match the near water's light and wave phase at the terrain boundary.
	var mat := course.terrain_mesh.material_override.duplicate() as ShaderMaterial
	mat.set_shader_parameter("open_ocean",true)
	var ocean: MeshInstance3D = course.mesh_node(sea,mat,Vector3(0,sea_y,center.y/2))
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if course.course_id != "pebble_beach": return
	var rocks: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = 11329+course.hole_index
	for ring in course.layout.water:
		for i in range(0,ring.size(),2):
			var v := center + Vector2(ring[i],ring[i+1])*0.1
			var w := center + Vector2(ring[i-2],ring[i-1])*0.1
			if absf(v.x)>173 or v.y>63 or v.y<center.y-93: continue
			for j in ceili(v.distance_to(w)/2.0):
				var point := v.move_toward(w,j*2.0)
				if absf(point.x)>171 or point.y>60 or point.y<center.y-90: continue
				var r := random.randf_range(0.8,3.4)
				var position := Vector3(point.x,sea_y-0.2,point.y)
				var basis := Basis(Vector3.UP,random.randf_range(0,TAU)).scaled(Vector3(r*1.3,r,r))
				rocks.append(Transform3D(basis,position))
	if not rocks.is_empty():
		course._instances_authored(course._understory_mesh("res://game/assets/models/shore_rock.glb"),rocks)

func _bulkheads() -> void:
	# The short timber retaining walls follow the mapped lake bank. Draw
	# only those within the green complex, preserving the causeway opening.
	if course.hole_index not in [15,16,17]: return
	var boards: Array = []
	var posts: Array = []
	for ring in course.layout.water:
		for i in range(0,ring.size(),2):
			var a := Vector2(ring[i-2],ring[i-1])*0.1
			var b := Vector2(ring[i],ring[i+1])*0.1
			if a.length()>24 or b.length()>24: continue
			var length := a.distance_to(b)
			if length<0.1: continue
			var angle := -(b-a).angle()
			var pieces := ceili(length/1.9)
			for j in pieces:
				var p := center + a.lerp(b,(j+0.5)/pieces)
				var base: Vector3 = course.ground_point(p.x,p.y,-0.18)
				var basis := Basis(Vector3.UP,angle)
				boards.append(Transform3D(basis.scaled_local(Vector3(length/pieces+0.05,1.2,0.28)),base))
				posts.append(Transform3D(basis.scaled_local(Vector3(.26,1.47,.45)),base))
	if not boards.is_empty():
		course._instances(BoxMesh.new(),boards,Color("997454"))
		course._instances(BoxMesh.new(),posts,Color("533d2a"))
