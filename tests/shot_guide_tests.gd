extends SceneTree

const Main = preload("res://game/main.gd")
const Guide = preload("res://game/shot_guide.gd")
const TestCourse = preload("res://tests/putt_test_course.gd")
var game: Node3D
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func compare_shot(power: float) -> void:
	var before: Dictionary = game.online.snapshot()
	var guide := Guide.predict(game, power)
	check(before == game.online.snapshot(), "planning does not change shot, player or round state")
	var points: PackedVector3Array = guide.points
	var target: Vector3 = guide.target
	check(points.size() > 1 and points[0] == game.ball_pos and points[-1] == target, "line endpoints")
	check(guide.lie == game.course.lie_at(target), "target lie uses actual terrain")
	var height: float = game.course.height_at(target.x, target.z) + Main.BALL_GROUND_CLEARANCE
	check(absf(target.y - height) < 0.001, "target sits at ball height")
	game.shoot(power)
	check(Guide.predict(game).is_empty(), "no new guide during flight")
	for frame in range(1800):
		if game.state != "flight" or (game.club != 13 and game.shot_landed):
			break
		game._physics_process(1.0 / 60.0)
	if game.club == 13:
		check(game.state == "result" and game.ball_pos.distance_to(target) < 0.08,
			"projected break and speed match rolling physics within 8 cm, got %.3f m" % game.ball_pos.distance_to(target))
	else:
		var diff: Vector3 = target - game.shot_origin
		var carry: float = Vector2(diff.x, diff.z).length() / game.YARD
		check(game.shot_landed and absf(carry - game.shot_carry) < 0.25,
			"predicted %.3f yd, first bounce at %.3f yd" % [carry, game.shot_carry])

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.records_enabled = false
	game.round_length = 18
	game.start_round()
	# A low-power drive or a chip used to touch the terrain on its very
	# first physics tick, even while the ball was rising off the tee.
	for selected in [0,11]:
		game.select_club(selected)
		if selected==11: game.set_shot_style(2)
		var short_power := 0.2 if selected==0 else 0.6
		var landing: Vector3 = Guide.predict(game,short_power).target
		check(landing.distance_to(game.ball_pos) > (40.0 if selected==0 else 10.0), "a partial tee shot launches clear of the peg")
		compare_shot(short_power)
		game.start_hole()
	var still := Guide.predict(game)
	game.players[0].golfer = 2
	var hitter := Guide.predict(game)
	check(hitter.target.distance_to(game.ball_pos) > still.target.distance_to(game.ball_pos) + 15.0, "guide includes the current golfer's power")
	game.wind.x += 10.0
	check(Guide.predict(game).target.x > hitter.target.x + 5.0, "crosswind shifts landing")
	check(Guide.predict(game, 1.5).target.z > hitter.target.z, "overswing reduces carry")
	compare_shot(1.0)
	game.players[0].golfer = 0
	game.hole_index = 11
	game.start_hole()
	game.select_club(8)
	game.spin = 1
	check(Guide.predict(game, 0.85).lie == "WATER", "short 9-iron warns about the creek on 12")
	compare_shot(0.85)
	check(game.players[0].strokes == 2 and game.ball_pos != game.course.tee and game.course.lie_at(game.ball_pos) != "WATER", "shot incurs water penalty and a bankside drop")
	game.start_practice()
	for station in [1, 2]:
		game.set_practice_station(station)
		game.spin = -1
		compare_shot(0.8)
	# On the actual practice green, give the cup a wide berth to measure
	# unobstructed roll. The downhill component should bend the line left.
	game.set_practice_station(0)
	game.aim = 0.0
	var target: Vector3 = Guide.predict(game, 0.59).target
	var right: Vector3 = game.aim_direction().cross(Vector3.UP)
	check((target - game.ball_pos).dot(right) > 0.5, "projected putt breaks right on Chinese Fir")
	compare_shot(0.59)

	var course: Node3D = game.course
	var flat := TestCourse.new()
	game.add_child(flat)
	game.course = flat
	flat.pin = Vector3(0, 0, -100)
	flat.test_lie = "SECOND CUT"
	flat.transition = true
	flat.slope = 0.025
	game.state = "aim"
	game.aim = 0.0
	game.ball_pos = Vector3(0, Main.BALL_GROUND_CLEARANCE, 0)
	compare_shot(0.5)
	flat.transition = false
	flat.test_lie = "BUNKER"
	flat.slope = 0.0
	game.state = "aim"
	game.club = 11
	game.ball_pos = Vector3(0, Main.BALL_GROUND_CLEARANCE, 0)
	var carry: float = game.club_range() * game.YARD * game.lie_factor()
	check(absf(Guide.predict(game).target.z + carry) < 0.1, "sand cuts wedge range")
	compare_shot(1.0)
	game.course = course
	game.free()
	print("SHOT_GUIDE_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
