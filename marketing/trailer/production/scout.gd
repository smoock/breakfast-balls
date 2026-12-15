extends SceneTree
# Rerun the featured shots at a fixed 60 Hz using the game's own physics.
# godot --headless --path . --script res://marketing/trailer/production/scout.gd
const Main = preload("res://game/main.gd")
var game: Node3D
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("Unexpected shot outcome: ", message)

func tee(hole: int, golfer: int) -> void:
	game.players[0].golfer = golfer
	game.players[0].breakfast_used = false
	game.hole_index = hole - 1
	game.round_holes[0] = game.hole_index
	game.start_hole()
	print("Hole ",hole," / ",game.Data.GOLFERS[golfer][0]," / wind ",game.wind," / pin ",game.course.pin)

func launch(club: int, power: float, aim_deg := 0.0, style := 0) -> void:
	game.club = club
	game.shot_style = style
	game.aim += deg_to_rad(aim_deg)
	game._update_marker()
	print("  ",game.Data.CLUBS[club][0],"  ",power*100,"%  aim +",aim_deg,"°  from ",game.ball_pos)
	game.shoot(power)
	var frame := 0
	while game.state == "flight" and frame < 2400:
		var previous: Vector3 = game.ball.position
		var velocity: Vector3 = game.velocity
		var airborne: bool = game.in_air
		var landed: bool = game.shot_landed
		var pending: bool = game.impact_pending
		game._physics_process(1.0/60.0)
		frame += 1
		if pending != game.impact_pending or landed != game.shot_landed or airborne != game.in_air or game.state != "flight":
			print("    f",frame,"  previous ball ",previous,"  velocity ",velocity,"  ball ",game.ball.position)
	check(game.state == "result", "shot stopped")
	print("  ",game.result_title,"  ",game.course.lie_at(game.ball_pos),"  %.1f ft"% (game.distance_to_pin()*3.0))

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.qa_mode = true
	game.qa_step = 1
	game.player_count = 1
	game.mode = 0
	game.round_length = 3
	game.tees = 0
	game.start_round()

	# Golden Hour. Treat this as the opening hole of a short round.
	tee(12,0)
	launch(7,0.80,1.55)
	check(game.can_take_breakfast_ball() and game.result_title.begins_with("WATER"),"opening splash")
	game.take_breakfast_ball()
	launch(7,0.86,1.55)
	check(game.course.lie_at(game.ball_pos) == "GREEN" and not game.players[0].done,"second chance")
	game.advance_turn()
	check(game.pressure_reason() == "BIRDIE PUTT","birdie opportunity")
	launch(13,0.59,4.0)
	check(game.result_title == "BIRDIE!","birdie putt")

	# Alternate endings for the same 8-iron.
	tee(12,0)
	launch(7,0.88,1.55)
	check(absf(game.distance_to_pin()*3.0 - 5.0) < 0.2,"five-foot finish")
	tee(12,0)
	launch(7,0.90,1.55)
	check(game.result_title == "HOLE IN ONE!","ace")

	# Pink Sunday. Two consecutive strokes, with no repositioning.
	tee(16,4)
	launch(7,0.99,4.7)
	check(game.course.lie_at(game.ball_pos) == "BUNKER","greenside trap")
	game.advance_turn()
	launch(12,0.515,0.9,1)
	check(game.result_title == "BIRDIE!","sand save")

	# Amen & Eggs. A full-power drive along the creek.
	tee(13,2)
	launch(0,1.0)
	check(game.course.lie_at(game.ball_pos) == "FAIRWAY" and game.shot_distance > 340,"340-yard drive")
	print("Trailer shot checks finished with ",failures," failures.")
	game.free()
	quit(1 if failures else 0)
