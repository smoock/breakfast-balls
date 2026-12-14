extends SceneTree

# One deterministic golfer plays the whole card with square contact, default
# wind and the recommended clubs. No editing the lie, round scores or ball path.
const Main = preload("res://game/main.gd")
var game: Node3D
var failures := 0
var strokes := 0

func _initialize() -> void:
	call_deferred("run")

func play_shot() -> void:
	var pin: Vector3 = game.course.pin
	var full: float = game.club_range()*game.lie_factor()
	if game.club==13 or game.distance_to_pin() <= full*1.05:
		game.plan_at(Vector2(pin.x,pin.z))
	var lie: String = game.course.lie_at(game.ball_pos)
	var club: int = game.club
	var power: float = game.preview_power()
	game.shoot(power)
	strokes+=1
	for frame in 2100:
		if game.state!="flight": break
		game._physics_process(1.0/60.0)
	if game.state=="replay": game.end_replay()
	print("  %s  %s  %d%%  %s  %.1f yd left" % [lie,game.Data.CLUBS[club][1],roundi(power*100),game.result_title,game.distance_to_pin()])
	if game.state!="result" or not game.ball_pos.is_finite():
		printerr("FAIL: the shot did not settle on hole ",game.hole_index+1)
		failures+=1
		return
	game.advance_turn()

func run() -> void:
	game=Main.new()
	game.sound_enabled=false
	game.records_enabled=false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length=18
	game.player_count=1
	game.start_round()
	for hole in 18:
		print("%02d %s" % [hole+1, game.Data.HOLES[hole][0]])
		for attempt in 11:
			if game.state!="aim": break
			play_shot()
		if game.state!="scorecard" or game.players[0].scores.size()!=hole+1 or game.hole_index!=hole:
			printerr("FAIL: missing scorecard for hole ",hole+1)
			failures+=1
			break
		game.next_hole()
		await process_frame
	if game.state!="finished":
		printerr("FAIL: did not reach the final results")
		failures+=1
	print("MAGNOLIA_ROUND_TESTS: %d shots, scores %s, %d failures" % [strokes,str(game.players[0].scores),failures])
	game.free()
	quit(1 if failures else 0)
