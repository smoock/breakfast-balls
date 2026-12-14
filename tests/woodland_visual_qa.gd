extends SceneTree

# Render on a display with --disable-vsync --resolution 1280x800 and
# --script res://tests/woodland_visual_qa.gd -- --output=/absolute/path.
const Main = preload("res://game/main.gd")
const FRAME_STEP = 1.0 / 60.0
var game: Node3D
var output := ""
var samples: Array[Dictionary] = []
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		printerr(label)

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame

func capture(label: String, benchmark: bool = false, fixed_camera: bool = false) -> void:
	for frame in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(label + ".png")) == OK, "Could not write " + label)
	var metrics := {
		"view": label,
		"width": image.get_width(), "height": image.get_height(),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"camera": str(game.camera.position), "state": game.state
	}
	if benchmark:
		var camera_transform: Transform3D = game.camera.global_transform
		for frame in range(30):
			await process_frame
		var deltas := PackedInt64Array()
		var previous := Time.get_ticks_usec()
		for frame in range(120):
			game._process(FRAME_STEP)
			if fixed_camera:
				game.camera.global_transform = camera_transform
			await process_frame
			var now := Time.get_ticks_usec()
			deltas.append(now - previous)
			previous = now
		deltas.sort()
		metrics["median_ms"] = deltas[59] / 1000.0
		metrics["p95_ms"] = deltas[113] / 1000.0
	samples.append(metrics)
	print("WOODLAND_CAPTURE ", JSON.stringify(metrics))

func inspect_golfer(target: Vector3, position: Vector3) -> void:
	game.camera.position = game.golfer.to_global(position)
	game.camera.look_at(game.golfer.to_global(target), Vector3.UP)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Provide a writable --output=/absolute/path")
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
	game.player_count = 1
	game.round_length = 18
	game.roster[0] = 0
	game.player_tags[0] = "QA"
	await key(KEY_ENTER, true)
	await key(KEY_ENTER, false)
	await key(KEY_ENTER, true)
	await key(KEY_ENTER, false)
	check(game.state == "aim" and game.hole_index == 0, "Enter from menu to opening tee")
	game._process(0.0)
	await capture("01-tee", true)
	# The historical tee camera makes rendering costs comparable when the live
	# camera's composition changes. Drive the normal game update during both runs.
	var aim: Vector3 = game.aim_direction()
	var ball: Vector3 = game.ball_pos
	game.camera.position = ball - aim * 11.0 + Vector3.UP * 3.3
	var target: Vector3 = ball + aim * 3.0
	target.y = game.course.height_at(target.x, target.z) + 0.4
	game.camera.look_at(target, Vector3.UP)
	await capture("01b-matched-tee", true, true)

	game.hud.hide()
	inspect_golfer(Vector3(0, 1.16, -0.18), Vector3(1.85, 1.4, -2.7))
	await capture("02-address")
	inspect_golfer(Vector3(0, 1.92, -0.28), Vector3(0.83, 2.02, -1.85))
	await capture("03-portrait")
	game.hud.show()
	game._update_camera(0.0, true)
	await key(KEY_SPACE, true)
	game._process(1.56)
	await key(KEY_SPACE, false)
	check(game.state == "flight" and game.impact_pending, "Release the club with the space bar")
	for frame in range(33):
		game._physics_process(FRAME_STEP)
		game._process(FRAME_STEP)
	game.hud.hide()
	inspect_golfer(Vector3(0, 1.27, -0.1), Vector3(2.15, 1.75, -3.55))
	await capture("04-backswing")
	game.hud.show()
	game._update_camera(0.0, true)
	for frame in range(55):
		game._physics_process(FRAME_STEP)
		game._process(FRAME_STEP)
	check(not game.impact_pending and game.ball_pos.distance_to(game.shot_origin) > 2, "Ball leaves the tee")
	await capture("05-followthrough")
	for frame in range(90):
		game._physics_process(FRAME_STEP)
		game._process(FRAME_STEP)
	await capture("06-flight")
	for frame in range(2000):
		if game.state != "flight":
			break
		game._physics_process(FRAME_STEP)
	check(game.state == "result", "Opening drive settles")
	await key(KEY_ENTER, true)
	await key(KEY_ENTER, false)
	check(game.state == "aim" and game.players[0].strokes == 1, "Advance to the next lie")
	game._process(0.0)
	await capture("07-second-shot")
	# Walk the inspection camera to the right-hand tree line off the opening tee.
	game.hud.hide()
	var floor_position: Vector3 = game.course.ground_point(34, -22)
	game.camera.position = floor_position + Vector3(0, 2.1, 0)
	game.camera.look_at(floor_position + Vector3(35, 9, -34), Vector3.UP)
	await capture("08-woodland")
	var green: Vector3 = game.course.pin
	game.camera.position = game.course.ground_point(green.x - 25.0, green.z + 4.0, 2.0)
	game.camera.look_at(game.course.ground_point(green.x - 38.0, green.z - 6.0, 1.7), Vector3.UP)
	await capture("08b-azaleas")
	# A second camera load with water, the green surround and the compact putting swing.
	game.hole_index = 12
	game.round_position = 12
	game.start_hole()
	var pin: Vector3 = game.course.pin
	game.players[0].pos = game.course.ground_point(pin.x, pin.z + 6.0, 0.22)
	game.players[0].strokes = 3
	game._prepare_turn()
	game.hud.show()
	game._process(0.0)
	check(game.club == 13 and game.course.lie_at(game.ball_pos) == "GREEN", "Putting from the green")
	await capture("09-putting", true)
	await key(KEY_SPACE, true)
	game._process(0.84)
	await key(KEY_SPACE, false)
	check(game.state == "flight" and not game.in_air, "Putter starts a ground stroke")
	for frame in range(2000):
		if game.state != "flight":
			break
		game._physics_process(FRAME_STEP)
	check(game.state in ["result", "replay"] and game.ball_pos.distance_to(game.shot_origin) > 1.0, "Putt rolls and settles")
	var report := {"renderer": RenderingServer.get_video_adapter_name(),
		"engine": Engine.get_version_info()["string"], "views": samples, "failures": failures}
	var file := FileAccess.open(output.path_join("metrics.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	print("WOODLAND_VISUAL_QA ", "PASS" if failures.is_empty() else "FAIL")
	game.free()
	quit(0 if failures.is_empty() else 1)
