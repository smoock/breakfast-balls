extends SceneTree

# Send putts along parallel lines on level turf to isolate aim and entry pace.
const Main = preload("res://game/main.gd")
const FlatGreen = preload("res://tests/putt_test_course.gd")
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

func settle() -> void:
	for tick in 900:
		if game.state == "replay": game.end_replay()
		if game.state != "flight": break
		game._physics_process(1.0/60.0)
	check(game.state == "result", "putt settles")

func putt(offset: float, roll: float, expected: bool) -> void:
	game.players[0].done = false
	game.players[0].strokes = 2
	game.players[0].pos = Vector3(offset, Main.BALL_GROUND_CLEARANCE, 4.0)
	game._prepare_turn()
	game.aim = 0.0
	game.shoot(roll/(game.club_range()*Main.YARD))
	settle()
	check(game.players[0].done == expected and game.ball.visible != expected,
		"offset %.2f m, roll %.2f m, expected hole-out %s" % [offset,roll,expected])

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.start_round()
	var cup: MeshInstance3D = game.course.get_node("Cup")
	check(is_equal_approx(cup.mesh.top_radius-game.ball.mesh.radius, Main.PUTT_CAPTURE_RADIUS),
		"capture margin matches the rendered ball and cup")
	var flat := FlatGreen.new()
	flat.pin = Vector3.ZERO
	flat.tee = Vector3(0,0,100)
	game.add_child(flat)
	game.course = flat
	putt(0.0,4.0,true)
	putt(0.0,3.7,false)
	putt(0.0,6.7,false)
	for side in [-1.0,1.0]:
		putt(side*0.14,4.2,true)
		putt(side*0.14,5.2,false)
		putt(side*0.44,4.0,false)
		putt(side*0.17,4.0,false)
		var miss: Vector3 = game.ball_pos
		game.advance_turn()
		check(game.ball_pos == miss and game.players[0].strokes == 3, "near miss keeps its lie and stroke")
		game.plan_at(Vector2.ZERO)
		game.shoot(game.preview_power())
		settle()
		check(game.players[0].done and game.players[0].strokes == 4, "short follow-up drops for par")
	game.free()
	print("PUTTING_PRECISION_TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
