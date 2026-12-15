extends SceneTree
## Exercise the actual imported surfaces, rather than just the contact marker.

const Main = preload("res://game/main.gd")
const Data = preload("res://game/data.gd")
var failures := 0
var checks := 0
var game: Node3D
var max_face_error := 0.0
var max_grip_error := 0.0
var max_hand_step := 0.0
var max_wrist_gap := 0.0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 16:
			printerr("FAIL ", what)

func check_portrait(identity: int, faces: Array) -> void:
	var art := Data.portrait(identity)
	var pivot: Node3D = game.golfer.torso.get_node("HeadPivot")
	if identity == Data.BENGAL:
		check(art.atlas == Data.BENGAL_ART and art.region.size == art.atlas.get_size(), "dedicated Bengal portrait")
		check(pivot.find_child("BengalHead", true, false) != null, "Bengal sculpt follows the swing")
		check(not pivot.has_node("Face") and not pivot.has_node("TourCap"), "no starter face or cap over Bengal")
		return
	var face: MeshInstance3D = pivot.get_node("Face")
	check(art.atlas == Data.ROSTER_ART and art.get_width() >= 400, "shared portrait resolution")
	check(not faces.has(face.mesh), "each golfer has a distinct sculpt")
	faces.append(face.mesh)
	var coverage := 0
	for surface in face.mesh.get_surface_count():
		var mat := face.get_active_material(surface) as ShaderMaterial
		if not mat or mat.resource_name != "Complexion":
			continue
		check(mat.get_shader_parameter("roster_art") == art.atlas, "3D and HUD use the same artwork")
		var arrays := face.mesh.surface_get_arrays(surface)
		var mask: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in mask.size():
			if mask[i].a > 0.75:
				if not art.region.has_point(uv[i] * art.atlas.get_size()):
					check(false, "face %d sampled a neighbour" % identity)
					break
				coverage += 1
	check(coverage > 500, "registered skin coverage for golfer %d" % identity)

func check_impact(label: String, mesh: MeshInstance3D) -> void:
	var origin := mesh.to_local(game.ball.global_position)
	var end := origin + Vector3.RIGHT * 0.22
	var closest := INF
	# Intersect the unmodified triangles along the clubface normal. This catches
	# convex hull, badge or socket bounds masking a recessed striking surface.
	var triangles := mesh.mesh.get_faces()
	for i in range(0, triangles.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(origin, end, triangles[i], triangles[i+1], triangles[i+2])
		if hit != null:
			closest = minf(closest, game.ball.global_position.distance_to(mesh.to_global(hit)))
	var error := absf(closest - game.ball.mesh.radius)
	max_face_error = maxf(max_face_error, error)
	check(error < 0.0001, "%s face error %.6f m" % [label, error])

func check_motion(identity: int, slot: int, style: int, strength: float) -> void:
	game.select_club(slot)
	game.set_shot_style(style)
	game.state = "flight"
	game.stroke_extent = strength
	var previous := {}
	var worst := 0.0
	var worst_tick := 0
	var wrist_gap := 0.0
	for tick in range(91):
		game._animate_stroke(tick/60.0)
		for hand in [2, 5]:
			var palm: Node3D = game.swing_parts[hand]
			var forearm: Node3D = game.swing_parts[hand-1]
			var rotation := palm.basis.get_rotation_quaternion()
			if previous.has(hand):
				var change := rad_to_deg(rotation.angle_to(previous[hand]))
				if change > worst:
					worst = change
					worst_tick = tick
			previous[hand] = rotation
			# Compare centres of the wrist cross section and palm heel.
			var side := -1 if hand == 2 else 1
			var heel := palm.transform * Vector3(side * .019, .018, .005)
			var wrist: Vector3 = forearm.transform * (Vector3.DOWN * forearm.length * .371/.40)
			wrist_gap = maxf(wrist_gap, wrist.distance_to(heel))
	max_hand_step = maxf(max_hand_step, worst)
	max_wrist_gap = maxf(max_wrist_gap, wrist_gap)
	game.state = "aim"
	var description := "%d / %d / %d at %.2f" % [identity,slot,style,strength]
	check(worst < 45, "palm turn %s, tick %d, %.2f degrees" % [description,worst_tick,worst])
	check(wrist_gap < .055, "heel %s %.2f mm" % [description,wrist_gap*1000])

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	root.add_child(game)
	game.music.stop()
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.start_round()
	var faces := []
	for identity in Data.GOLFERS.size():
		game.players[0].golfer = identity
		game._build_golfer()
		game.aim = -0.73 + identity * 0.29
		game._align_golfer()
		check_portrait(identity, faces)
		check(game.golfer.left_handed == (identity == 7), "individual stance")
		check((game.golfer.basis.determinant() < 0) == (identity == 7), "body mirrors across target")
		for strength in [.18, .33, .48, .60, .72, .80, .87, .95, 1.0]:
			check_motion(identity, 0, 0, strength)
		for strength in [.18, .75, 1.0]:
			check_motion(identity, 12, 1, strength)
			check_motion(identity, 12, 2, strength)
			check_motion(identity, 13, 0, strength)
		var heads := []
		for club in Data.CLUBS.size():
			game.select_club(club)
			var label: String = "%d %s" % [identity, Data.CLUBS[club][0]]
			var active: MeshInstance3D = game.golfer.clubheads[club]
			check(active.visible and not heads.has(active.mesh), label + " unique visible head")
			if club != 13:
				var enamel: ShaderMaterial
				for surface in active.mesh.get_surface_count():
					var mat := active.get_active_material(surface)
					if mat.resource_name == "Enamel":
						enamel = mat
				check(enamel != null and enamel.get_shader_parameter("marks") is Texture2D, label + " number insert")
				check(enamel != null and enamel.get_shader_parameter("left_handed") == (identity == 7), label + " number orientation")
			heads.append(active.mesh)
			for other in game.golfer.clubheads:
				check(other.visible == (other == active), "single active club")
			if identity == 0:
				check_impact(label + " address", active)
			game._animate_stroke(game.IMPACT_TIME)
			check_impact(label + " delivery", active)
			var shaft: MeshInstance3D = game.swing_parts[6]
			check(shaft.get_node_or_null("Handle") is MeshInstance3D, "wound grip attached")
			for tick in [0, 15, 25, 33, 45, 51, 56, 64, 76, 90]:
				game._animate_stroke(tick/60.0)
				for hand in [2,5]:
					var palm: Node3D = game.swing_parts[hand]
					var local := shaft.to_local(palm.global_position)
					var expected: float = -shaft.mesh.height * 0.5 + game.HAND_SPACING * (-1 if hand == 2 else 1)
					var error := local.distance_to(Vector3.UP * expected)
					max_grip_error = maxf(max_grip_error, error)
					check(error < 0.0001, label + " palm follows handle")
					check(palm.global_basis.y.normalized().dot(shaft.global_basis.y.normalized()) < -0.9999, label + " grip axis")
		await process_frame
	print("Maximum single-frame hand movement %.3f degrees, wrist separation %.2f mm" % [max_hand_step,max_wrist_gap*1000])
	print("GOLFER_ASSET_TESTS: %d checks, %d failures, face %.6f m, grip %.6f m" % [checks,failures,max_face_error,max_grip_error])
	game.free()
	quit(1 if failures else 0)
