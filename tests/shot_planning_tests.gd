extends SceneTree

# Real input, launch, terrain, cup and retry rules. No renderer or room server.
const Main = preload("res://game/main.gd")
const STEP := 1.0 / 60.0
var game: Node3D
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func key(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	game._input(event)

func settle() -> int:
	for frame in range(2400):
		if game.state != "flight":
			check(game.state == "result", "shot settles at a result")
			return frame
		game._physics_process(STEP)
	check(false, "shot settles within 40 seconds")
	return 2400

func test_plan() -> void:
	var ball := Vector2(game.ball_pos.x, game.ball_pos.z)
	var target: Vector3 = game.marker.position
	check(game.planned_power == 0 and game.preview_power() == 1, "full preview starts in free swing")
	game.plan_at(ball + Vector2(0.3, -0.4) * game.club_range() * game.YARD)
	check(is_equal_approx(game.aim, atan2(3.0, 4.0)) and is_equal_approx(game.planned_power, 0.5),
		"map point sets heading and distance in world units")
	check(game.marker.position == game.preview.target and target != game.marker.position, "map move updates the clean-shot marker")
	game.plan_at(ball)
	check(is_equal_approx(game.planned_power, 0.5), "touching the ball keeps the plan")
	game.plan_at(ball + Vector2(0, -1000))
	check(game.planned_power == 1 and game.aim == 0, "beyond reach caps the plan at full power")
	game.plan_power(0.01)
	check(is_equal_approx(game.planned_power, 0.04), "minimum stroke")
	game.plan_power(0.483)
	key(KEY_UP)
	check(is_equal_approx(game.planned_power, 0.49), "snap and nudge up by one percent")
	key(KEY_DOWN)
	check(is_equal_approx(game.planned_power, 0.48), "nudge down by one percent")
	key(KEY_C)
	check(game.planned_power == 0 and game.marker.position == target, "clear restores the free-swing preview")

func test_timing() -> void:
	game.plan_power(0.55)
	key(KEY_SPACE)
	game._process(0.8)
	check(is_equal_approx(game.swing_power(), 0.44) and not game.power_ready(), "charge is continuous before target")
	game.plan_power(0.3)
	game.plan_at(Vector2(42, -100))
	key(KEY_C)
	check(is_equal_approx(game.planned_power, 0.55) and game.aim == 0, "charging locks the plan")
	game._process(0.2)
	check(game.power_ready(), "55 percent reached at one second")
	var face: float = game.face_meter()
	game._process(0.899)
	check(game.power_ready() and absf(face - game.face_meter()) > 0.1, "power holds through contact while the face keeps moving")
	game._process(0.101)
	check(not game.power_ready() and is_equal_approx(game.swing_power(), 0.605), "charge resumes after 0.9 seconds")
	game._process(1.0)
	key(KEY_SPACE, false)
	check(game.state == "flight" and game.last_shot.begins_with("OVERSWING"), "waiting too long still incurs overswing")
	key(KEY_R)
	check(game.drills.best(0) == "—" and game.drills.streak == 0, "aborting a shot awards nothing")
	key(KEY_C)
	key(KEY_SPACE)
	game._process(1.2)
	var expected_face: float = game.evaluated_face_meter() * game.contact_error_scale()
	key(KEY_SPACE, false)
	check(game.last_shot.begins_with("66%") and is_equal_approx(game.shot_face, expected_face), "free release keeps original charge and face timing")
	key(KEY_R)

func test_green() -> void:
	var original: float = game.aim
	game.hud.mobile_play._activate("aim:1")
	check(is_equal_approx(game.aim - original, deg_to_rad(0.25)), "phone arrow makes a fine putter adjustment")
	game.hud.mobile_play._activate("aim:-1")
	game.plan_power(0.59)
	var width: float = game.meter_half_width()
	for offset in [0.025, 0.080]:
		if offset > 0.05: game.plan_power(0.4) # Deliberately leave the second putt short.
		key(KEY_SPACE)
		game._process(2*PI/5.6 + offset)
		check(game.power_ready() and game.meter_half_width() > width, "power pause widens the center band")
		var centered: bool = absf(game.face_meter()) < game.meter_half_width()
		key(KEY_SPACE, false)
		check(centered == game.last_shot.ends_with("PURE"), "contact feedback follows the visible band")
		if offset < 0.05:
			check(centered and game.shot_face == 0, "small timing deviation inside the band gives a square face")
			for tick in 240:
				game._physics_process(STEP)
				game._update_camera(STEP)
				if game.shot_time > 1.55: break
			check(game.state == "flight" and game.camera.position.distance_to(game.ball_pos) < 8.0,
				"putting camera stays close to the rolling ball")
			check(game.camera.is_position_in_frustum(game.ball_pos) and game.camera.is_position_in_frustum(game.course.pin),
				"putt and cup remain visible")
			settle()
			check(game.ball.visible and game.drills.last_medal == "SILVER" and game.distance_to_pin()*3.0 > 1.0,
				"a straight putt that breaks over a foot right misses and cannot earn gold")
		else:
			check(not centered and game.shot_face > 0.2, "late release still pushes the putt")
			settle()
			check(game.result_title.contains("ft away") and game.result_detail.contains("Roll"),
				"practice result describes the miss and its actual roll")
		key(KEY_R)

func read_practice_break() -> void:
	# The 24-foot station breaks right. Aim 6 degrees uphill via the
	# same quarter-degree steps available on a phone.
	for tap in 24: game.hud.mobile_play._activate("aim:-1")

func test_drills() -> void:
	var records: Dictionary = game.leaderboard.duplicate(true)
	for station in 3:
		key(KEY_1 + station)
		check(game.planned_power == 0 and game.practice_station == station, "station switch clears previous power")
		# Land the chip short to allow rollout. A pitch needs more carry.
		if station == 0: read_practice_break()
		var power: float = [0.59, 0.58, 0.76][station]
		game.plan_power(power)
		key(KEY_SPACE)
		game._process((3.0 if station == 2 else 2.0) * PI / 5.6)
		check(game.power_ready(), "contact window is reachable at station %d" % station)
		key(KEY_SPACE, false)
		check(game.state == "flight" and absf(game.shot_face) < 0.001, "square release uses the moving meter")
		settle()
		check(game.drills.last_medal == "GOLD" and game.drills.streak == station + 1, "gold from a physical shot at station %d" % station)
		check(game.drills.improved and game.players[0].scores.is_empty(), "medal does not add a round score")
		key(KEY_ENTER)
		check(game.ball_pos == game.practice_origin and game.ball.visible and is_equal_approx(game.planned_power, power), "retry preserves target power")
	game.select_club(11)
	check(game.planned_power == 0, "changing club clears power")
	game.plan_power(0.5)
	game.set_shot_style(2)
	check(game.planned_power == 0, "changing shot type clears power")
	game.change_spin()
	game.plan_at(Vector2(game.ball_pos.x + 4, game.ball_pos.z - 8))
	var setup: Array = [game.club, game.shot_style, game.spin, game.aim, game.planned_power, game.marker.position]
	game.shoot(0.05)
	settle()
	check(game.drills.streak == 0 and game.drills.best_streak == 3, "miss resets streak and keeps the record")
	key(KEY_R)
	check(setup == [game.club, game.shot_style, game.spin, game.aim, game.planned_power, game.marker.position], "retry restores the entire shot setup")
	check(game.leaderboard == records and not FileAccess.file_exists(game.leaderboard_path), "practice leaves the golf record book alone")
	key(KEY_ESCAPE)
	game.hud._action("menu")
	check(game.state == "menu" and not game.practice_active and game.player_count == 2 and game.mode == 1 and game.round_length == 9,
		"exiting practice restores multiplayer setup")
	game.start_practice()
	check(game.drills.streak == 0 and game.drills.best_streak == 3 and game.drills.medal(2) == "GOLD", "new practice session restores bests only")

func test_speed() -> void:
	# Repeat the putt in practice and use the opening Breakfast Ball for the drive.
	for club in [13, 0]:
		if club == 0:
			game.return_to_menu()
			game.start_round()
		if club == 13: read_practice_break()
		var normal: Array
		var normal_ticks := 0
		for fast in [false, true]:
			game.select_club(club)
			game.shoot(0.59 if club == 13 else 0.86)
			check(not game.fast_flight, "new shots always start at normal speed")
			if fast: key(KEY_F)
			for i in 45: game._physics_process(STEP)
			check(game.impact_pending and is_equal_approx(game.swing_elapsed, 0.75), "speed does not skip the swing")
			var ticks := settle()
			if club == 13: check(not game.ball.visible, "putt fell into the cup")
			else: check(game.bounced and game.shot_roll > 0.0, "drive bounced and rolled on the course")
			var outcome: Array = [game.ball_pos, game.ball.visible, game.shot_time, game.shot_carry,
				game.shot_roll, game.players[0].strokes, game.trail.duplicate()]
			if fast:
				check(ticks < normal_ticks / 2.0, "fast flight takes fewer physics frames")
				check(outcome == normal, "fast flight preserves exact outcome and sampled path for club %d" % club)
			else:
				normal = outcome
				normal_ticks = ticks
				key(KEY_R if club == 13 else KEY_B)
	game.return_to_menu()

func test_online() -> void:
	# Use the room's actual seat and revision checks without a network service.
	game.online.receive(JSON.stringify({"type": "start", "seat": 0, "seats": [
		{"name": "ALPHA", "golfer": 0}, {"name": "BRAVO", "golfer": 1}], "config": {"holes": 9}}))
	var initial: Dictionary = game.online.snapshot()
	game.plan_power(0.4)
	check(game.online.pending and game.planned_power == 0, "pending room state prevents planning")
	game.online.receive(JSON.stringify({"type": "ack", "revision": 1, "canAct": true}))
	game.plan_power(0.4)
	check(is_equal_approx(game.planned_power, 0.4) and game.online.snapshot() == initial, "actor's preview stays local")
	game.online.receive(JSON.stringify({"type": "apply", "snapshot": initial, "seat": 1, "revision": 2, "canAct": false}))
	var aim: float = game.aim
	game.plan_power(0.6)
	game.plan_at(Vector2(75, -175))
	key(KEY_SPACE)
	check(game.planned_power == 0 and game.aim == aim and not game.keyboard_charge, "spectator cannot inherit, modify or swing a plan")
	game.online.receive(JSON.stringify({"type": "apply", "snapshot": initial, "seat": 0, "revision": 3, "canAct": true}))
	game.shoot(0.8)
	game.online.receive(JSON.stringify({"type": "ack", "revision": 4, "canAct": true}))
	key(KEY_F)
	check(game.state == "flight" and game.can_control_turn() and not game.fast_flight, "room actor cannot speed up shared flight")
	game.online.leave()

func test_tee_direction() -> void:
	game.round_length = 18
	game.mode = 0
	game.player_count = 1
	game.start_round()
	for hole in [1, 9, 12, 17]:
		game.hole_index = hole
		game.start_hole()
		var target: Vector3 = game.preview.target
		var center: float = game.course.center_x(target.z)
		check(game.preview.lie == "FAIRWAY", "driver guide starts on the fairway on hole %d" % (hole + 1))
		check(absf(target.x - center) < game.course.fairway_width(target.z) * 0.5, "drive has room on each side of the dogleg")
		check(game.marker.position == target and absf(game.golfer.global_basis.x.normalized().dot(game.aim_direction())) > 0.999, "stance and guide agree at address")
		check(game.camera.is_position_in_frustum(target), "drive target starts in frame")
		game.shoot(1.0)
		key(KEY_F)
		settle()
		check(game.course.lie_at(game.ball_pos) == "FAIRWAY", "square drive rolls safely on hole %d" % (hole + 1))
		game.advance_turn()
		var pin: Vector3 = game.course.pin - game.ball_pos
		check(is_equal_approx(game.aim, atan2(pin.x, -pin.z)), "next approach aims at the cup")
	game.round_tees = 1
	# End on the Old Course's drivable ninth. No Augusta Member par
	# four is short enough for this golfer to reach with the driver.
	for entry in [[0, 5], [1, 8]]:
		game.course_index = entry[0]
		game.hole_index = entry[1]
		game.start_hole()
		var pin: Vector3 = game.course.pin - game.ball_pos
		check(is_equal_approx(game.aim, atan2(pin.x, -pin.z)), "reachable par 4 and par 3 still aim at the cup")
	game.return_to_menu()

func run() -> void:
	var path := OS.get_cache_dir().path_join("breakfast-planning-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	game = Main.new()
	game.drills.path = path + "-drills.json"
	game.leaderboard_path = path + "-records.json"
	game.preferences_path = path + "-controls.cfg"
	game.sound_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.qa_mode = true
	game.qa_step = 1
	game.player_count = 2
	game.round_length = 9
	game.mode = 1
	game.start_practice()
	test_plan()
	test_timing()
	test_green()
	test_drills()
	game.records_enabled = false
	test_speed()
	test_online()
	test_tee_direction()
	for file in [game.drills.path, game.leaderboard_path, game.preferences_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	game.free()
	print("SHOT_PLANNING_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
