extends "res://tests/woodland_visual_qa.gd"

# Pass --motion after -- to save every simulated swing frame as a 60 fps image sequence.
const SWING_VIEWS = [0, 12, 24, 33, 44, 51, 62, 76, 92, 108]
var save_motion := false

func click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame

func read_book(label: String) -> void:
	var strokes: int = game.players[0].strokes
	await key(KEY_M, true)
	await key(KEY_M, false)
	check(game.hud.reading_book, "M opens the book")
	await capture(label)
	await key(KEY_SPACE, true)
	game._process(0.24)
	check(not game.keyboard_charge, "Reading the book blocks charging")
	await key(KEY_SPACE, false)
	check(game.hud.reading_book and game.state == "aim" and game.players[0].strokes == strokes, "Reading the book blocks a shot")
	await key(KEY_ENTER, true)
	await key(KEY_ENTER, false)
	check(not game.hud.reading_book and game.state == "aim", "Enter closes the book")
	await click(Vector2(1100, 160))
	check(game.hud.reading_book, "Clicking the card opens it")
	await click(Vector2(640, 762))
	check(not game.hud.reading_book and game.state == "aim", "Clicking Close returns to play")
	await key(KEY_M, true)
	await key(KEY_M, false)
	await key(KEY_M, true)
	await key(KEY_M, false)
	check(not game.hud.reading_book and game.state == "aim", "M toggles back to play")

func film_putt() -> void:
	var directory := output.path_join("putt-motion")
	DirAccess.make_dir_recursive_absolute(directory)
	game.hud.hide()
	for tick in range(100):
		if tick > 0:
			game._physics_process(FRAME_STEP)
			game._process(FRAME_STEP)
		inspect_golfer(Vector3(0, 1.03, -0.20), Vector3(1.8, 1.45, -3.1))
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_jpg(directory.path_join("%03d.jpg" % tick), 0.91) == OK, "Save putt frame %d" % tick)
	game.hud.show()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg == "--motion":
			save_motion = true
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output.path_join("motion")) != OK:
		printerr("Provide a writable --output=/absolute/path")
		quit(1)
		return
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	game.leaderboard_path = output.path_join("qa-scores.json")
	root.add_child(game)
	game.music.stop()
	game.set_process(false)
	game.set_physics_process(false)
	game.roster[0] = 0
	game.round_length = 18
	game.player_count = 1
	game.player_tags[0] = "QA"
	for press in range(2):
		await key(KEY_ENTER, true)
		await key(KEY_ENTER, false)
	check(game.state == "aim" and game.hole_index == 0, "Menu and name entry reach the first tee")
	game._process(0)
	await capture("first-tee")

	for hole in [1, 11, 12, 17]:
		game.round_position = hole
		game.hole_index = hole
		game.start_hole()
		game._process(0)
		await capture("hole-%02d-tee" % (hole + 1))
		if hole == 1:
			if "--baseline" not in OS.get_cmdline_user_args():
				await read_book("hole-02-open")
			var tee_club: int = game.club
			await key(KEY_E, true)
			await key(KEY_E, false)
			game._process(0)
			check(game.club == tee_club + 1, "Selecting a different club updates the target")
			await capture("hole-02-club-change")
			await key(KEY_V, true)
			await key(KEY_V, false)
			check(game.overview, "Flyover opens on the dogleg")
			game._update_camera(0, true)
			await capture("hole-02-flyover")
			await key(KEY_V, true)
			await key(KEY_V, false)
			check(not game.overview, "Flyover returns to the playing camera")
		if hole == 12:
			var pin: Vector3 = game.course.pin
			game.players[0].pos = game.course.ground_point(pin.x + 5.0, pin.z + 4.0, 0.22)
			game.players[0].strokes = 3
			game._prepare_turn()
			check(game.club == 13 and game.course.lie_at(game.ball_pos) == "GREEN", "Green detail uses the putting lie")
			game._process(0)
			await capture("hole-13-putt")
			if "--baseline" not in OS.get_cmdline_user_args():
				await read_book("hole-13-open")
			await key(KEY_SPACE, true)
			game._process(0.8)
			await key(KEY_SPACE, false)
			check(game.state == "flight" and not game.in_air, "Putter enters a ground stroke")
			if save_motion:
				await film_putt()
			for tick in range(2000):
				if game.state != "flight": break
				game._physics_process(FRAME_STEP)
			check(game.state in ["replay", "result"] and game.ball_pos.distance_to(game.shot_origin) > 1.0, "Putt rolls and settles")

	game.hole_index = 0
	game.round_position = 0
	game.start_hole()
	await key(KEY_SPACE, true)
	game._process(1.64)
	await key(KEY_SPACE, false)
	check(game.state == "flight" and game.impact_pending, "Space-bar release begins the full swing")
	var origin: Vector3 = game.shot_origin
	var impact_frame := -1
	for tick in range(109):
		if tick > 0:
			game._physics_process(FRAME_STEP)
			game._process(FRAME_STEP)
		if not game.impact_pending and impact_frame == -1:
			impact_frame = tick
			game.hud.show()
			game._update_camera(0, true)
			await capture("strike-live")
		if game.impact_pending:
			check(game.ball_pos.distance_to(origin) < 0.001, "The ball waits for impact at tick %d" % tick)
		game.hud.hide()
		inspect_golfer(Vector3(0, 1.33, -0.08), Vector3(2.45, 1.65, -3.58))
		if save_motion or tick in SWING_VIEWS:
			await process_frame
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			if save_motion:
				check(frame.save_jpg(output.path_join("motion/%03d.jpg" % tick), 0.91) == OK, "Save swing frame %d" % tick)
			if tick in SWING_VIEWS:
				check(frame.save_png(output.path_join("swing-%03d.png" % tick)) == OK, "Save swing pose %d" % tick)
	check(impact_frame > 0 and game.ball_pos.distance_to(origin) > 2.0, "Stroke releases and launches the ball")
	game.hud.show()
	for tick in range(70):
		game._physics_process(FRAME_STEP)
		game._process(FRAME_STEP)
	await capture("shot-flight")
	for tick in range(2000):
		if game.state != "flight": break
		game._physics_process(FRAME_STEP)
	check(game.state == "result", "Drive settles")
	await key(KEY_ENTER, true)
	await key(KEY_ENTER, false)
	check(game.state == "aim" and game.players[0].strokes == 1, "Next lie becomes playable")
	game._process(0)
	await capture("next-lie")
	var report := {"gpu": RenderingServer.get_video_adapter_name(), "engine": Engine.get_version_info()["string"],
		"impact_frame_60hz": impact_frame, "shot_distance_yards": game.shot_distance, "views": samples, "failures": failures}
	var file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	print("YARDAGE_SWING_QA ", "PASS" if failures.is_empty() else "FAIL", " impact frame ", impact_frame)
	game.free()
	quit(0 if failures.is_empty() else 1)
