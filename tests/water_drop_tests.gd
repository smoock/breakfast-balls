extends SceneTree

const Main = preload("res://game/main.gd")
var failures := 0
var game: Node3D

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func simulate() -> void:
	for frame in range(2400):
		if game.state != "flight": return
		game._physics_process(1.0 / 60.0)
	check(false, "shot settles")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	# Keep the synthetic hazards on the same terrain instead of shuffling the opening hole.
	game.round_length = 18
	for scenario in ["rolling pond", "airborne pond", "rolling creek"]:
		var airborne: bool = scenario == "airborne pond"
		game.player_count = 1
		game.start_round()
		game.wind = Vector2.ZERO
		game.course.trees.clear()
		# Put a 40 m wide water strip 25 m ahead on the same mask as the real lakes.
		var map = game.course.mapped
		var near_corner := Vector2i(Vector2(-20,-25) - map.ORIGIN) * Vector2i(1,-1)
		var metres := Vector2i(40, 9 if scenario == "rolling creek" else 20)
		map.mask.fill_rect(Rect2i(near_corner * map.SCALE, metres * map.SCALE), map.WATER)
		var origin: Vector3 = game.course.ground_point(0, 0, 0.22)
		game.players[0].pos = origin
		game._prepare_turn()
		game.club = 13
		game.aim = 0
		game.shoot(1.0)
		# Deterministic launch fixture; use the real flight, penalty and turn flow.
		game.impact_pending = false
		game.velocity = Vector3(0, 0, -35)
		if airborne: game.ball_pos.y += 4.0
		game.flight_gravity = 9.81
		game.in_air = airborne
		simulate()
		var drop: Vector3 = game.ball_pos
		check(game.state == "result", "water produces result")
		check(game.players[0].strokes == 2, "swing plus exactly one penalty")
		check(game.result_title.contains("WATER"), "shot actually reaches water")
		check(drop.distance_to(origin) > 15, "drop does not return to shot origin")
		check(drop.z < -22 and drop.z > -25, "drop is on approach bank near hazard")
		check(game.course.lie_at(drop) not in ["WATER", "OUT OF BOUNDS"], "drop is playable")
		check(is_equal_approx(drop.y, game.course.height_at(drop.x, drop.z) + 0.22), "drop rests on terrain")
		game.advance_turn()
		check(game.state == "aim" and game.ball_pos == drop, "next turn retains drop")
		game.aim = PI
		game.club = 13
		game.shoot(0.2)
		check(game.shot_origin == drop, "next swing starts from drop")
		simulate()
		check(game.players[0].strokes == 3, "next shot playable without another penalty")
	game.free()
	print("WATER_DROP_FAILURES ", failures)
	quit(1 if failures else 0)
