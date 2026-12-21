extends SceneTree
# godot --fixed-fps 60 --resolution 1280x800 --script res://tests/cup_visual_qa.gd -- --output=/absolute/path
# Add --sequence to capture cup-%04d.png at 30 fps near each pin.
const Main = preload("res://game/main.gd")
const STEP := 1.0 / 60.0
var game: Main
var output: String
var sequence := false
var frame := 0
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		if arg == "--sequence": sequence = true
	if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Provide a display and a writable --output=/absolute/path")
		quit(1)
		return
	game = Main.new()
	game.records_enabled = false
	game.sound_enabled = false
	game.preferences_path = output.path_join("preferences.cfg")
	game.leaderboard_path = output.path_join("records.json")
	root.add_child(game)
	game.music.stop()
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.start_round()
	# Augusta's first green breaks slightly left over the last four metres.
	# The first two offsets compensate for that break at different speeds.
	await putt("drop", 0.035, 4.0, true, [0, 13, 18, 24])
	await putt("bounce", 0.02, 6.7, false, [0, 8, 18, 31])
	await putt("lip-in", 0.20, 4.2, true, [0, 12, 18, 24])
	await putt("lip-out", 0.20, 4.4, false, [0, 15, 30, 48])
	game.start_practice()
	game.set_practice_station(1)
	game.shoot(0.75)
	await capture("chip", true, [0, 5, 10, 15])
	game.free()
	quit(1 if failed else 0)

func putt(label: String, offset: float, roll: float, holed: bool, samples: Array) -> void:
	var grade: Vector2 = game.course.mapped.cup_grade
	var aim := atan2(grade.x, -grade.y)
	var start: Vector3 = game.course.pin + Vector3(offset, 0, 4).rotated(Vector3.UP, -aim)
	var player: Dictionary = game.players[0]
	player.done = false
	player.strokes = 2
	player.pos = game.course.ground_point(start.x, start.z, game.BALL_GROUND_CLEARANCE)
	game._prepare_turn()
	game.aim = aim
	game._update_marker()
	game._update_camera(0, true)
	game.shoot(roll / (game.club_range() * game.YARD))
	await capture(label,holed,samples)

func capture(label: String, holed: bool, samples: Array) -> void:
	var entry := -1
	var first := frame
	for tick in 600:
		game._physics_process(STEP)
		game._process(STEP)
		if game.state != "flight": break
		if entry < 0 and game.cup_motion != null: entry = tick
		if sequence:
			if tick % 2 or game.distance_to_pin() * game.YARD >= 1.1: continue
		elif entry < 0 or tick - entry not in samples: continue
		await process_frame
		await RenderingServer.frame_post_draw
		var name := "cup-%04d" % frame if sequence else "%s-%02d" % [label, tick - entry]
		if root.get_texture().get_image().save_png(output.path_join(name + ".png")) != OK:
			printerr("Could not write ", name)
			failed = true
		frame += 1
	var scored := not game.ball.visible
	print("CUP_CAPTURE ", label, " frames ", first, "–", frame - 1, " holed ", scored,
		" draw calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if game.state != "result" or scored != holed or entry < 0 or (not sequence and frame - first != samples.size()):
		printerr("Unexpected cup interaction for ", label)
		failed = true
