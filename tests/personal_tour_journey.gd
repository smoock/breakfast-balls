extends SceneTree

# Relaunch the actual scene controller against the same isolated save. The
# physics suite plays the whole season. Here we interrupt play at boundaries
# where replaying an event could cost a stroke or duplicate an award.
const Main = preload("res://game/main.gd")
const Stops = preload("res://game/personal_tour_stops.gd").STOPS
const Save = preload("res://game/personal_tour_save.gd")
var game: Node3D
var path: String
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func launch() -> void:
	if is_instance_valid(game): game.free()
	game = Main.new()
	game.sound_enabled = false
	game.tour.path = path
	game.preferences_path = path + ".cfg"
	game.leaderboard_path = path + ".records"
	game.drills.path = path + ".drills"
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.qa_mode = true
	game.qa_step = 1
	game.player_count = 3
	game.active_slot = 2
	game.roster = [4, 3, 2, 5]
	game.player_tags = ["BIRD", "EAGLE", "ACE", "PAR"]
	game.mode = 1
	game.course_index = 4
	game.tees = 1
	game.round_length = 9
	game.nine_side = 1
	game.amen_corner = true

func setup() -> Array:
	return [game.roster.duplicate(), game.player_tags.duplicate(), game.player_count,
		game.active_slot, game.mode, game.course_index, game.tees, game.round_length,
		game.nine_side, game.amen_corner, game.records_enabled]

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	game._input(event)

func shoot(power: float) -> void:
	check(game.state == "aim", "start from an addressable lie")
	game.shoot(power)
	game.shoot(power)
	for frame in 2400:
		if game.state != "flight": return
		game._physics_process(1.0 / 60.0)
	check(false, "shot settles in 40 simulated seconds")

func opening_stop() -> void:
	launch()
	var original := setup()
	var records: Dictionary = game.leaderboard.duplicate(true)
	var pending: Array = game.shared_records.pending.duplicate(true)
	game.drills.record(0, 1.0, false, false, false)
	game.hud._action("tour")
	var progress = game.tour.progress
	check(game.state == "tour" and game.tour.index == 0, "fresh profile highlights the opening stop")
	check(not progress.unlocked(Stops[1].id) and progress.best(Stops[0].id) == -1, "fresh season has no awards")
	press(KEY_RIGHT)
	press(KEY_ENTER)
	check(game.state == "tour" and progress.checkpoint.is_empty(), "previewing a locked stop cannot launch it")
	press(KEY_LEFT)
	game.hud._action("tour_play")
	var initial: Dictionary = progress.checkpoint
	game.hud._action("tour_play")
	check(game.state == "aim" and game.players.size() == 1 and progress.checkpoint == initial, "double play starts one solo attempt")
	check(not game.records_enabled and not game.practice_active and not game.online.active, "tour starts with scoring isolated")
	var origin: Vector3 = game.ball_pos
	game.shoot(1.0)
	game._penalty("OUT OF BOUNDS")
	game._penalty("OUT OF BOUNDS")
	check(game.state == "tour_result" and game.players[0].strokes == 2 and progress.best(Stops[0].id) == -1, "a penalty settles once without a personal best")
	game.hud._action("tour_retry")
	game.plan_power(0.30)
	shoot(0.30)
	check(game.state == "tour_result" and game.tour.medal == 0 and not progress.unlocked(Stops[1].id), "missing the target keeps stop two locked")
	check("sand wedge at 95%" in game.tour.feedback, "a large miss recommends the calibrated opening shot")
	press(KEY_R)
	check(game.ball_pos == origin and game.players[0].strokes == 0 and is_equal_approx(game.planned_power, 0.30), "retry restores the station and power mark")
	game.plan_power(0.95)
	shoot(0.95)
	var best: int = game.tour.score
	game._finish_shot()
	check(game.players[0].strokes == 1 and game.tour.medal == 3 and progress.best(Stops[0].id) == best, "one physical swing improves the carry best")
	check(progress.checkpoint.is_empty() and progress.unlocked(Stops[1].id) and not progress.unlocked(Stops[2].id), "settling unlocks just the next stop")
	var samples: int = game.trail.size()
	var saved := FileAccess.get_file_as_string(path)
	game.qa_mode = false
	for viewing in 2:
		game.hud._action("tour_watch")
		check(game.state == "replay", "watch the shot from the highlight camera")
		game._process(0.4)
		press(KEY_ENTER)
		check(game.state == "tour_result" and game.tour.score == best and game.trail.size() == samples, "replay returns to the same result")
	game.qa_mode = true
	check(game.players[0].strokes == 1 and FileAccess.get_file_as_string(path) == saved, "watching twice never records another swing or award")
	game.hud._action("tour_next")
	game.hud._action("tour_next")
	check(game.state == "tour" and game.tour.index == 1, "duplicate next does not skip a stop")
	game.hud._action("tour_stop:0")
	press(KEY_ENTER)
	shoot(0.30)
	check(game.tour.medal == 0 and progress.best(Stops[0].id) == best and progress.medal(Stops[0].id) == 3, "worse replay preserves gold")
	press(KEY_ESCAPE)
	press(KEY_ESCAPE)
	check(game.state == "menu" and not game.tour.active and setup() == original, "restore golfer slots, tags, mode, tees and course")
	check(game.drills.streak == 1 and game.drills.best(0) == "1.0 ft", "practice results remain separate")
	check(game.leaderboard == records and game.shared_records.pending == pending and not FileAccess.file_exists(game.leaderboard_path), "tour did not submit records")
	launch()
	game.tour.open()
	check(game.tour.index == 1 and game.tour.progress.best(Stops[0].id) == best and game.tour.progress.checkpoint.is_empty(), "relaunch suggests the next stop without replaying the previous shot")

func resume_round() -> void:
	# Start with a saved season through stop nine. All strokes below are
	# actual shots, including one that is interrupted after impact.
	var progress = game.tour.progress
	for i in range(1, 9):
		var stop: Dictionary = Stops[i]
		var attempt: int = progress.begin(stop.id, {"scores":[], "strokes":0, "pos":[]})
		var score: int = 1 if stop.kind == "strokes" else stop.goals[2]
		check(progress.finish(attempt, score), "stage existing medal for " + stop.id)
	launch()
	game.tour.open()
	game.tour.play()
	check(game.tour.index == 9 and game.round_holes == Stops[9].holes, "first short round follows the saved route")
	shoot(0.91)
	var lie: Vector3 = game.ball_pos
	var settled: Dictionary = game.tour.progress.checkpoint
	check(game.state == "result" and settled.step == 1 and settled.state.strokes == 1 and not game.breakfast_offer, "first lie saved before Continue without a free mulligan")
	game.advance_turn()
	game.advance_turn()
	game.shoot(0.6)
	for frame in 65: game._physics_process(1.0 / 60.0)
	check(game.state == "flight" and game.ball_pos != lie and game.tour.progress.checkpoint == settled, "ball in flight has no new checkpoint")
	launch()
	game.tour.open()
	game.tour.play()
	check(game.state == "aim" and game.ball_pos.is_equal_approx(lie) and game.players[0].strokes == 1, "after relaunch only the settled shot counts")
	var loaded: Dictionary = game.tour.progress.checkpoint
	check(loaded.id == settled.id and loaded.attempt == settled.attempt and loaded.step == settled.step and game.round_position == 0, "relaunch keeps the same attempt, hole and shot number")
	# Leave a short third stroke to exercise the hole-out checkpoint.
	shoot(0.55)
	game.advance_turn()
	shoot(0.08)
	var next_tee: Dictionary = game.tour.progress.checkpoint
	check(game.players[0].done and game.state == "result" and next_tee.state.scores == [3], "hole-out banks the completed hole before Continue")
	game._sink()
	check(game.tour.progress.checkpoint == next_tee, "duplicate cup event leaves one completed hole")
	launch()
	game.tour.open()
	game.tour.play()
	check(game.state == "aim" and game.round_position == 1 and game.hole_index == Stops[9].holes[1], "resume on the right tee after exiting at hole-out")
	check(game.ball_pos == game.course.tee and game.players[0].scores == [3] and game.players[0].strokes == 0, "checkpoint preserves the card and resets the new hole")
	game.pause_play()
	game.return_to_menu()
	game.tour.open()
	game.tour.play()
	check(game.state == "aim" and game.players[0].scores == [3] and game.tour.progress.checkpoint == next_tee, "leave from pause and resume without appending the last score twice")
	game.shoot(1.0)
	game._penalty("OUT OF BOUNDS")
	game._penalty("OUT OF BOUNDS")
	var penalty: Dictionary = game.tour.progress.checkpoint
	check(penalty.step == next_tee.step + 1 and penalty.state.strokes == 2, "one settled swing includes the penalty stroke")
	launch()
	game.tour.open()
	game.tour.play()
	check(game.ball_pos.is_equal_approx(game.course.tee) and game.players[0].strokes == 2 and game.players[0].scores == [3], "relaunch preserves the relief lie, penalty and completed hole")

func other_modes() -> void:
	var settled: Dictionary = game.tour.progress.checkpoint
	game.online.receive(JSON.stringify({"type":"start","seat":0,
		"seats":[{"name":"ALFA","golfer":3},{"name":"BETA","golfer":2}],
		"config":{"mode":0,"holes":3,"tees":0}}))
	check(game.online.active and not game.tour.active and game.players.size() == 2, "room takeover leaves the tour")
	var room: Dictionary = game.online.snapshot()
	game.tour.open()
	check(game.online.snapshot() == room and not game.tour.active, "tour cannot replace a live room")
	game.online.leave()
	check(game.state == "menu" and game.course_index == 4 and game.mode == 1 and game.roster[0] == 4 and game.tees == 1 and game.records_enabled, "leaving the room restores the pre-tour setup")
	game.start_practice()
	game.tour.open()
	check(game.practice_active and not game.tour.active and game.state == "aim", "practice remains playable and separate")
	game.return_to_menu()
	game.start_round()
	check(game.players.size() == 3 and game.round_tees == 1 and game.round_holes[0] == 9, "normal skins round uses the selected back nine")
	shoot(0.35)
	check(game.can_take_breakfast_ball(), "regular opening swing offers a Breakfast Ball")
	game.return_to_menu()
	check(Save.new(Stops, path).checkpoint == settled, "room, practice and regular play preserve the settled tour lie")

func recap_target() -> void:
	var bests := {}
	for stop in Stops: bests[stop.id] = stop.goals[1]
	bests[Stops[5].id] = Stops[5].goals[0]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":Save.VERSION, "bests":bests, "serial":12, "checkpoint":{}}))
	file.close()
	launch()
	game.tour.open()
	check(game.tour.index == 5, "completed season recommends a bronze ahead of earlier silver medals")
	game.tour.select(11)
	game.hud._action("tour_recap")
	check(game.state == "tour_recap" and Stops[5].title in game.hud.tour_ui._recap_line(), "recap names the next improvement")
	game.hud._action("tour")
	check(game.state == "tour" and game.tour.index == 5, "Replay a stop selects the recommended target")

func run() -> void:
	path = OS.get_cache_dir().path_join("breakfast-tour-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	opening_stop()
	resume_round()
	other_modes()
	recap_target()
	game.free()
	for suffix in ["", ".tmp", ".records", ".cfg", ".drills"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("PERSONAL_TOUR_JOURNEY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
