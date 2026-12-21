extends SceneTree

# Run headless for regression tests. A rendered run with -- --capture-courses
# writes menu/map captures, optionally with --mobile-layout and a phone resolution.
const Main = preload("res://game/main.gd")
const Data = preload("res://game/data.gd")
var game: Node3D
var hud: Control
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func settle() -> void:
	hud.queue_redraw()
	await process_frame
	await process_frame
	await process_frame

func capture(label: String) -> void:
	if "--capture-courses" not in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("res://test-results/course-picker")
	DirAccess.make_dir_recursive_absolute(folder)
	var name := "%dx%d-%s.png" % [hud.size.x,hud.size.y,label]
	check(root.get_texture().get_image().save_png(folder.path_join(name)) == OK, "capture " + name)

func press(action: String) -> void:
	var rect := Rect2()
	if hud.mobile_layout and not hud.home_visible():
		var menu: Control = hud.mobile_menus
		var button: Control = menu.targets.get(action)
		if button:
			if menu.scroll.is_ancestor_of(button): menu.scroll.ensure_control_visible(button)
			await settle()
			rect = button.get_global_rect()
			check(menu.get_global_rect().encloses(rect) and rect.size.y >= 44, "phone target " + action)
			check(menu.visible_targets().has(action), "phone can reach " + action)
	else:
		for button in hud.buttons:
			if button[1] == action: rect = button[0]
	check(rect.has_area(), "button " + action)
	if not rect.has_area(): return
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = rect.get_center()
		root.push_input(event, true)
	await settle()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	await settle()

func run() -> void:
	game = Main.new()
	game.preferences_path = OS.get_cache_dir().path_join("picker-%d.cfg" % OS.get_process_id())
	game.leaderboard_path = OS.get_cache_dir().path_join("picker-%d.json" % OS.get_process_id())
	game.records_enabled = false
	game.sound_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	hud = game.hud
	# Godot's headless display reports a 64px window even with --resolution.
	if hud.mobile_layout and DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(390,760)
	await settle()
	var picker = hud.course_picker
	check(game.course_index == 0 and picker.preview == -1 and Data.COURSES[0].name == "Augusta National",
		"Augusta National is the default")
	await capture("home")
	var home: Dictionary = hud.touch_targets()
	var expected := ["courses", "setup", "golfers", "play", "tour", "practice", "help", "leaderboard", "settings", "feedback", "donate"]
	check(home.size() == expected.size(), "home shows the round summary without individual settings")
	var areas := []
	for action in expected:
		var coords: Array = home.get(action, [0,0,0,0])
		var rect := Rect2(coords[0], coords[1], coords[2], coords[3])
		check(Rect2(Vector2.ZERO, hud.size).encloses(rect) and minf(rect.size.x,rect.size.y) >= 44,
			"visible clubhouse action " + action)
		check(not areas.any(func(other): return other.intersects(rect)), "separate hit area for " + action)
		areas.append(rect)
	await press("golfers")
	check(not hud.touch_targets().has("play") and not hud.donate_button.visible, "roster hides home controls")
	await key(KEY_ESCAPE)
	check(hud.home_visible(), "direct roster editing returns to home")
	if not hud.mobile_layout:
		await key(KEY_UP)
		check(hud.menu_focus == "donate", "reverse navigation includes support")
		await key(KEY_TAB)
		await key(KEY_DOWN)
		await key(KEY_ENTER)
		check(hud.clubhouse.page == "setup" and game.state == "menu", "Enter opens the focused row")
		await key(KEY_ESCAPE)
		await key(KEY_ENTER)
		check(game.state == "name_entry", "Enter starts a round without prior navigation")
		await press("cancelname")
		check(hud.home_visible(), "scorecard Back returns to home")
	await press("courses")
	check(not hud.donate_button.visible, "underlying controls stay hidden")
	for i in Data.COURSES.size():
		await press("course:%d" % i)
		check(picker.preview == i and game.course_index == 0, "independent course preview %d" % i)
		var course: Dictionary = Data.COURSES[i]
		check(picker.image != null and picker.image.get_width() >= 600 and picker.image == Data.map_preview(i),
			"course map preview for " + course.name)
		for tee in 2:
			var yards := 0
			for hole in course.holes.size():
				yards += Data.hole_yards(hole,tee,i)
			var total := "%s yd" % str(yards).insert(1,",")
			check(picker.tee_summary(i,tee) == "%s · %s" % [course.tees[tee],total],
				"named tee and total for %s, tee %d" % [course.name,tee])
		await capture(Data.COURSES[i].id)
	await press("coursetees:1")
	await press("closecourses")
	check(game.course_index == 0 and game.tees == 0 and picker.preview < 0, "cancel preserves course and tees")
	await press("setup")
	await press("golfers")
	await key(KEY_ESCAPE)
	check(hud.clubhouse.page == "setup" and not hud.donate_button.visible, "nested roster returns to setup")
	await press("play")
	await press("cancelname")
	check(game.state == "menu" and hud.clubhouse.page == "setup", "scorecard Back preserves setup")
	await press("courses")
	await press("course:4")
	await press("coursetees:1")
	await press("choosecourse")
	check(game.course_index == 4 and game.tees == 1 and game.state == "menu", "select Sawgrass club tees")
	await press("trio:1")
	await capture("featured-round")
	await press("mode:2")
	await press("courses")
	await press("course:1")
	check(picker.tees == 0, "Pin Challenge shows championship tees")
	await press("choosecourse")
	check(game.course_index == 1 and game.tees == 1, "Pin Challenge preserves normal tee preference")
	check(game.challenge_holes() == [7,10,7], "St Andrews alternate pin route")
	await capture("alternate-pin")
	await press("courses")
	await key(KEY_UP)
	check(picker.preview == 0, "keyboard moves to previous course")
	await key(KEY_ESCAPE)
	check(picker.preview == -1 and game.course_index == 1, "Escape cancels preview")
	await press("courses")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(game.state == "menu" and game.course_index == 2, "Enter selects Pebble Beach without starting a round")
	print("COURSE_PICKER_TESTS: %d checks, %d failures" % [checks, failures])
	game.free()
	quit(1 if failures else 0)
