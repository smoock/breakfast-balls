extends SceneTree
# Run with a display and --fixed-fps 60 --resolution 1280x800
# --script res://tests/course_maps_visual_qa.gd -- --output=/absolute/path
const Main = preload("res://game/main.gd")
var game: Node
var output: String
var failed := false
var measure := false
var all_holes := false
var selected := ""

func _initialize() -> void:
	call_deferred("run")

func capture(label: String) -> void:
	for i in 5: await process_frame
	if measure and label.ends_with("-tee"):
		for frame in 30: await process_frame
		var start := Time.get_ticks_usec()
		for frame in 120: await process_frame
		var seconds := (Time.get_ticks_usec()-start)/1000000.0
		print("COURSE_RENDER_CHECK ",label," fps=%.1f" % (120/seconds))
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if all_holes:
		# Keep an entire 108-hole review small enough to browse locally.
		if label.ends_with("-book"):
			var scale := img.get_width() / 1280.0
			var at := Vector2(406,18) * scale
			var size: Vector2 = game.hud.yardage_book.CARD_SIZE * 2 * scale
			img = img.get_region(Rect2i(Vector2i(at),Vector2i(size)))
		if img.save_webp(output.path_join(label+".webp"),true,0.92) != OK: failed = true
	elif img.save_png(output.path_join(label+".png")) != OK:
		failed = true
	print("COURSE_CAPTURE ", label, " draw calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		if arg=="--measure": measure = true
		if arg.begins_with("--course="): selected = arg.trim_prefix("--course=")
		if arg=="--all-holes": all_holes = true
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
	var views := [[0,12],[0,13],[0,16],[0,18],[4,17],[2,7],[1,18],[3,3],[5,18],[1,1],[1,17],[2,8],[2,18],[3,18],[4,18],[5,4],[1,8]]
	if all_holes:
		views.clear()
		for course in game.Data.COURSES.size():
			for hole in range(1,19): views.append([course,hole])
	if not selected.is_empty():
		views = views.filter(func(v): return game.Data.COURSES[v[0]].id == selected)
		if views.is_empty():
			printerr("No views for ",selected)
			game.free()
			quit(1)
			return
	for view in views:
		game.course_index = view[0]
		game.hole_index = view[1]-1
		game.round_position = game.hole_index
		game.camera.fov = 58
		var start := Time.get_ticks_usec()
		game.start_hole()
		if measure: print("COURSE_SETUP ",game.course.course_id," #",view[1]," %.1f ms"%((Time.get_ticks_usec()-start)/1000.0))
		game.hud.show()
		game._process(0.0)
		game._update_camera(0.0,true)
		var label := "%s-%02d" % [game.course.course_id,view[1]]
		await capture(label+"-tee")
		if all_holes:
			game.hud.reading_book = true
			game.hud.queue_redraw()
			await capture(label+"-book")
			if not game.hud.reading_book:
				printerr("Could not open the yardage book on ",label)
				failed = true
			game.hud.reading_book = false
		game.hud.hide()
		game.marker.hide()
		var pin: Vector3 = game.course.pin
		game.camera.position = pin+Vector3(26,47,64)
		game.camera.look_at(pin + Vector3(0,0,14))
		game.camera.fov = 51
		await capture(label+"-approach")
		if view[1] == 18 or view == [1,8]:
			var z := pin.z+70.0
			game.camera.position = game.course.ground_point(game.course.center_x(z),z,8.0)
			if is_instance_valid(game.course.other_flag):
				game.camera.look_at(pin.lerp(game.course.other_flag.position,0.5))
			else: game.camera.look_at(pin+Vector3.UP*2)
			game.camera.fov = 38
			await capture(label+"-fairway")
	game.free()
	quit(1 if failed else 0)
