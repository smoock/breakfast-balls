extends SceneTree

# Run on a display with --fixed-fps 60 --resolution 1280x800 and
# --script res://tests/magnolia_visual_qa.gd -- --output=/absolute/path [--holes=12,16].
const Main = preload("res://game/main.gd")
const HOLES := [1, 10, 11, 12, 13, 15, 16, 18]
var game: Node3D
var course: Node3D
var output := ""
var samples: Array[Dictionary] = []
var failed := false

func _initialize() -> void:
	call_deferred("run")

func capture(view: String) -> void:
	# Flush queued golfer/terrain replacements and any one-shot HUD viewports.
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	var label := "%02d-%s" % [game.hole_index+1, view]
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output.path_join(label+".png")) != OK:
		printerr("Could not capture ", label)
		failed = true
		return
	# The scenery uses triangle meshes. Keep the viewport's visible and
	# shadow submissions separate from global primitives, which include UI.
	var sample := {
		"view": label, "width": image.get_width(), "height": image.get_height(),
		"camera": str(game.camera.global_transform), "vertical_fov": game.camera.fov,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"visible_triangles": root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_triangles": root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"visible_objects": root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
	}
	samples.append(sample)
	print("MAGNOLIA_CAPTURE ", JSON.stringify(sample))

func route(z: float, lift: float) -> Vector3:
	return course.ground_point(course.center_x(z), z, lift)

func frame_view(label: String, eye: Vector3, focus: Vector3, fov: float) -> void:
	game.camera.position = eye
	game.camera.fov = fov
	game.camera.look_at(focus, Vector3.UP)
	await capture(label)

func surfaces() -> void:
	var z: float = -course.length_m*0.36
	var edge: float = course.center_x(z) + course.fairway_width(z)
	await frame_view("grass", course.ground_point(edge+2,z+3,0.7),
		course.ground_point(edge-1,z), 49)
	# Tea Olive's large right-side sand trap at the top of the hill.
	var sand := Vector2(-9,course.green_center.y+135)
	await frame_view("bunker", course.ground_point(sand.x+10,sand.y+11,4.8),
		course.ground_point(sand.x,sand.y,0.3), 54)
	# Pick a real canopy on the fairway side of the grove to see the
	# transition from rough to pine straw without standing inside a tree.
	var trunk := Vector3.ZERO
	var nearest := INF
	var target := Vector2(edge + 19.0, z)
	for tree: Vector3 in course.trees:
		var distance := Vector2(tree.x,tree.z).distance_squared_to(target)
		if distance < nearest:
			nearest = distance
			trunk = tree
	if nearest == INF:
		printerr("No trees for the pine bed view")
		failed = true
		return
	await frame_view("pine-bed", course.ground_point(trunk.x-6,trunk.z+4,2.4),
		course.ground_point(trunk.x-1,trunk.z), 48)

func scenery(number: int) -> void:
	var pin: Vector3 = course.pin
	var z: float = course.green_center.y
	var tee: Vector3 = course.tee
	if number in [10, 12, 15, 16, 18]:
		var short_hole := number in [12, 16]
		var target := pin if short_hole else route(z*0.50, 0.0)
		if number==12: target.x -= 8.0
		var eye := tee + Vector3(0, 6.5 if short_hole else 3.2, -1)
		await frame_view("tee", eye, target, 24 if short_hole else 42)
	match number:
		1:
			await surfaces()
		10:
			await frame_view("descent", route(z*0.56,38), route(z*0.86,0), 33)
		11:
			await frame_view("pond", route(z+73,13), pin, 37)
		12:
			await frame_view("creek", route(z+70,9), pin+Vector3(-11,0,9), 45)
			var bridge: Vector4 = course.bridges[0]
			await frame_view("bridge", course.ground_point(bridge.x+16,bridge.y+10,4.8),
				course.ground_point(bridge.x,bridge.y,1.6), 43)
		13:
			await frame_view("approach", route(z+80,9), pin+Vector3(-5,0,5), 32)
			var x: float = course.green_center.x
			await frame_view("azaleas",course.ground_point(x-15,z-13,2.4),
				course.ground_point(x,z-26,1.0),38)
			await frame_view("putting-surface",course.ground_point(x-6,z+7,0.82),
				pin+Vector3(0,0.9,0),46)
		15:
			await frame_view("carry", route(z+86,14), pin+Vector3(6,0,13), 41)
		16:
			await frame_view("lake", route(z+80,14), pin+Vector3(0,0,19), 40)
		18:
			await frame_view("climb", route(z+92,10), pin, 31)
			var board: MeshInstance3D = course.boards[0]
			await frame_view("leader-board",course.ground_point(pin.x+2,pin.z-10,2.6),
				board.to_global(Vector3(0,4.1,0)), 31)
			var house: Node3D = course.get_node("AugustaClubhouse")
			await frame_view("clubhouse",course.ground_point(8,z-44,7.8),
				house.position+Vector3.UP*4.8, 27)

func run() -> void:
	var holes: Array[int] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		if arg.begins_with("--holes="):
			for number in arg.trim_prefix("--holes=").split(","):
				holes.append(int(number))
	if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Provide a display and a writable --output=/absolute/path")
		quit(1)
		return
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	game.leaderboard_path = output.path_join("qa-scores.cfg")
	root.add_child(game)
	game.music.stop()
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.player_count = 1
	game.tees = 0
	game.start_round()
	course = game.course
	for number: int in HOLES:
		if not holes.is_empty() and not holes.has(number): continue
		game.camera.fov=58.0
		if number!=1:
			game.hole_index = number-1
			game.round_position = number-1
			game.start_hole()
		if number in [1,12,16]:
			game.hud.show()
			game._process(0.0)
			game._update_camera(0.0,true)
			await capture("player-tee")
			if number==12:
				game.overview=true
				for step in 400: game._update_camera(1.0/60.0)
				game._process(0.0)
				await capture("player-flyover")
				game.overview=false
		game.hud.hide()
		game.golfer.hide()
		game.ball.hide()
		game.marker.hide()
		game.trajectory.hide()
		await scenery(number)
	var metrics := FileAccess.open(output.path_join("metrics.json"), FileAccess.WRITE)
	if metrics == null or samples.is_empty():
		printerr("No supported views or failed to open metrics file")
		failed = true
	else:
		metrics.store_string(JSON.stringify({
			"adapter": RenderingServer.get_video_adapter_name(),
			"renderer": RenderingServer.get_current_rendering_method(),
			"views": samples
		}, "  "))
		metrics.close()
	game.free()
	print("MAGNOLIA_VISUAL_QA: %d views" % samples.size())
	quit(1 if failed else 0)
